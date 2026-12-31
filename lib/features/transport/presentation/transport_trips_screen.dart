import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/transport_api.dart';
import '../data/transport_tracker_service.dart';
import 'transport_widgets.dart';

/// Trips tab implementing the full Daily Recurring Morning & Evening workflow:
/// - `GET /api/v1/transport/trips?date=YYYY-MM-DD` (uses `allowed_actions`)
/// - `POST /api/v1/transport/trips` (header `+` button only)
/// - `POST /api/v1/transport/trips/{id}/open` (Start Journey + confirm)
/// - `POST /api/v1/transport/boarding` & `/boarding/scan` (Accept Students + confirm)
/// - `POST /api/v1/transport/trips/{id}/land` (One-by-One Mark Landed + confirm)
/// - `POST /api/v1/transport/trips/{id}/complete` (Complete Trip + Evening 422 guard)
/// - `GET /api/v1/transport/trips/{id}` (View Details Bottom Sheet)
class TransportTripsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onChanged;

  const TransportTripsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.onChanged,
  });

  @override
  State<TransportTripsScreen> createState() => TransportTripsScreenState();
}

class _TripActions {
  final bool canStart;
  final bool canAccept;
  final bool canLand;
  final bool canComplete;
  final bool requiresLandBeforeComplete;

  const _TripActions({
    required this.canStart,
    required this.canAccept,
    required this.canLand,
    required this.canComplete,
    required this.requiresLandBeforeComplete,
  });

  factory _TripActions.fromTrip(Map<String, dynamic> t) {
    final raw = asMap(t['allowed_actions']);
    if (raw.isNotEmpty) {
      return _TripActions(
        canStart: raw['can_start'] == true,
        canAccept: raw['can_accept'] == true,
        canLand: raw['can_land'] == true,
        canComplete: raw['can_complete'] == true,
        requiresLandBeforeComplete:
            raw['requires_land_before_complete'] == true,
      );
    }
    // Safe fallback if an older backend omits allowed_actions.
    final status = s(t['status']).toLowerCase();
    final dir = s(t['direction']).toLowerCase();
    final isCompleted = status.contains('complet') || status.contains('closed');
    final isBoarding =
        status.contains('board') ||
        status.contains('open') ||
        status.contains('active') ||
        status.contains('progress');
    final isEvening = dir == 'evening';
    if (isCompleted) {
      return const _TripActions(
        canStart: false,
        canAccept: false,
        canLand: false,
        canComplete: false,
        requiresLandBeforeComplete: false,
      );
    }
    if (isEvening) {
      final accepted = transportInt(t['accepted_count']) ?? 0;
      return _TripActions(
        canStart: !isBoarding && accepted > 0,
        canAccept: !isBoarding,
        canLand: isBoarding,
        canComplete: isBoarding,
        requiresLandBeforeComplete: isBoarding,
      );
    }
    return _TripActions(
      canStart: !isBoarding,
      canAccept: isBoarding,
      canLand: false,
      canComplete: isBoarding,
      requiresLandBeforeComplete: false,
    );
  }
}

Future<bool> _showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  Color confirmColor = AppColors.primary,
}) => showTransportConfirmDialog(
  context,
  title: title,
  message: message,
  confirmLabel: confirmLabel,
  confirmColor: confirmColor,
);

String _acceptedStudentName(Map<String, dynamic> st) {
  final nested = asMap(st['student']);
  final direct = s(
    nested['name'] ??
        nested['full_name'] ??
        st['student_name'] ??
        st['full_name'] ??
        st['name'],
  );
  if (direct.isNotEmpty) return direct;
  return [
    s(nested['first_name'] ?? st['first_name']),
    s(nested['middle_name'] ?? st['middle_name']),
    s(nested['last_name'] ?? st['last_name']),
  ].where((p) => p.isNotEmpty).join(' ');
}

class TransportTripsScreenState extends State<TransportTripsScreen> {
  List<Map<String, dynamic>> _trips = const [];
  List<Map<String, dynamic>> _vehicles = const [];
  List<Map<String, dynamic>> _routes = const [];
  bool _loading = true;
  String? _error;
  String _date = transportTodayIso();
  int? _busyTripId;
  DateTime _loadedAt = DateTime.now();
  Timer? _countdownTimer;
  bool _hadPendingCountdown = false;

  Future<void> reload() => _load(soft: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasPendingCountdown = _trips.any((t) {
        final st = s(t['status']).toLowerCase();
        if (st.contains('complet') ||
            st.contains('board') ||
            st.contains('open')) {
          return false;
        }
        return _secondsUntilStart(t) > 0;
      });
      if (hasPendingCountdown) {
        _hadPendingCountdown = true;
        setState(() {});
      } else if (_hadPendingCountdown) {
        _hadPendingCountdown = false;
        setState(() {});
        _load(soft: true);
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  int _secondsUntilStart(Map<String, dynamic> t) {
    if (t['start_reached'] == true) return 0;
    final rawSecs = transportInt(t['seconds_to_start']);
    if (rawSecs != null) {
      if (rawSecs <= 0) return 0;
      final elapsed = DateTime.now().difference(_loadedAt).inSeconds;
      final rem = rawSecs - elapsed;
      return rem > 0 ? rem : 0;
    }
    final startAtRaw = s(t['start_at']);
    if (startAtRaw.isNotEmpty) {
      final parsed = DateTime.tryParse(startAtRaw.replaceFirst(' ', 'T'));
      if (parsed != null) {
        final diff = parsed.difference(DateTime.now()).inSeconds;
        return diff > 0 ? diff : 0;
      }
    }
    return 0;
  }

  static String _formatCountdown(int seconds) {
    final sTotal = seconds < 0 ? 0 : seconds;
    final h = sTotal ~/ 3600;
    final m = (sTotal % 3600) ~/ 60;
    final sec = sTotal % 60;
    if (h > 0) {
      return '${h}h ${m.toString().padLeft(2, '0')}m ${sec.toString().padLeft(2, '0')}s';
    }
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _trips.isEmpty) setState(() => _loading = true);
    try {
      final api = context.read<TransportApi>();
      final res = await api.trips(date: _date);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final trips = asMaps(data['trips'] ?? data['items'] ?? res['data']);
      var vehicles = _vehicles;
      var routes = _routes;
      if (vehicles.isEmpty || routes.isEmpty) {
        try {
          final results = await Future.wait([
            api.dashboard().catchError((_) => <String, dynamic>{}),
            api.vehicles().catchError((_) => <String, dynamic>{}),
          ]);
          final dd = asMap(results[0]['data'] ?? results[0]);
          final vd = asMap(results[1]['data'] ?? results[1]);
          final apiVehs = asMaps(
            vd['vehicles'] ?? vd['items'] ?? results[1]['data'],
          );
          if (vehicles.isEmpty) {
            vehicles = apiVehs.isNotEmpty ? apiVehs : asMaps(dd['vehicles']);
          }
          if (routes.isEmpty) routes = asMaps(dd['routes']);
        } catch (_) {}
      }
      var sourceTrips = trips;
      if (sourceTrips.isEmpty) {
        try {
          final todayRes = await api.trips(date: transportTodayIso());
          final td = asMap(todayRes['data'] ?? todayRes);
          sourceTrips = asMaps(td['trips'] ?? td['items'] ?? todayRes['data']);
        } catch (_) {}
      }
      // Enrich vehicles with driver_name, driver_phone, capacity, route_id from trips.
      final tripVehById = <int, Map<String, dynamic>>{};
      for (final t in sourceTrips) {
        final tv = asMap(t['vehicle']);
        final tr = asMap(t['route']);
        final vid = transportInt(
          tv['id'] ?? t['vehicle_id'] ?? t['transport_vehicle_id'],
        );
        final rid = transportInt(
          tr['id'] ?? t['route_id'] ?? t['transport_route_id'],
        );
        final dName = s(
          tv['driver_name'] ??
              asMap(tv['driver'])['name'] ??
              t['driver_name'] ??
              asMap(t['driver'])['name'],
        );
        final dPhone = s(
          tv['driver_phone'] ??
              asMap(tv['driver'])['phone'] ??
              t['driver_phone'] ??
              asMap(t['driver'])['phone'],
        );
        final cap = tv['capacity'] ?? t['capacity'];
        if (vid != null) {
          tripVehById[vid] = {
            if (dName.isNotEmpty) 'driver_name': dName,
            if (dPhone.isNotEmpty) 'driver_phone': dPhone,
            'capacity': ?cap,
            'route_id': ?rid,
          };
        }
      }
      if (tripVehById.isNotEmpty) {
        vehicles = [
          for (final v in vehicles)
            () {
              final vid = transportInt(
                v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id'],
              );
              final extra = vid != null ? tripVehById[vid] : null;
              if (extra == null) return v;
              return {
                ...extra,
                ...v,
                if (s(v['driver_name']).isEmpty && extra['driver_name'] != null)
                  'driver_name': extra['driver_name'],
                if (s(v['driver_phone']).isEmpty &&
                    extra['driver_phone'] != null)
                  'driver_phone': extra['driver_phone'],
                if (v['capacity'] == null && extra['capacity'] != null)
                  'capacity': extra['capacity'],
                if (v['route_id'] == null &&
                    asMap(v['route'])['id'] == null &&
                    extra['route_id'] != null)
                  'route_id': extra['route_id'],
              };
            }(),
        ];
      }
      if (!mounted) return;
      if (_date == transportTodayIso()) {
        final hasActive = trips.any((t) {
          final st = s(t['status']).toLowerCase();
          return st.contains('board') ||
              st.contains('open') ||
              st.contains('active') ||
              st.contains('progress');
        });
        context.read<TransportTrackerService>().setHasActiveTrip(hasActive);
      }
      setState(() {
        _trips = trips;
        _vehicles = vehicles;
        _routes = routes;
        _loadedAt = DateTime.now();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _pickDate() async {
    final d = await pickTransportDate(context, _date);
    if (d == null || !mounted) return;
    setState(() => _date = d);
    await _load(soft: true);
  }

  Future<void> _createTrip() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TransportApi>();
    Map<String, dynamic>? routeById(int? id) {
      if (id == null) return null;
      for (final r in _routes) {
        final rid = transportInt(r['routeID'] ?? r['id']);
        if (rid == id) return r;
      }
      return null;
    }

    Map<String, dynamic>? vehicleById(int? id) {
      if (id == null) return null;
      for (final v in _vehicles) {
        final vid = transportInt(
          v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id'],
        );
        if (vid == id) return v;
      }
      return null;
    }

    Map<String, dynamic>? vehicleForRoute(int? rid) {
      if (rid == null) return null;
      final r = routeById(rid);
      final directVid = transportInt(
        r?['vehicle_id'] ??
            r?['transport_vehicle_id'] ??
            asMap(r?['vehicle'])['id'],
      );
      if (directVid != null) {
        final found = vehicleById(directVid);
        if (found != null) return found;
      }
      for (final v in _vehicles) {
        final vRid = transportInt(
          asMap(v['route'])['id'] ?? v['route_id'] ?? v['transport_route_id'],
        );
        if (vRid == rid) return v;
      }
      for (final t in _trips) {
        final tRid = transportInt(
          asMap(t['route'])['id'] ?? t['route_id'] ?? t['transport_route_id'],
        );
        if (tRid == rid) {
          final tv = asMap(t['vehicle']);
          final vid = transportInt(
            tv['id'] ?? t['vehicle_id'] ?? t['transport_vehicle_id'],
          );
          final found = vehicleById(vid);
          if (found != null) return found;
          if (tv.isNotEmpty) return tv;
        }
      }
      return null;
    }

    String driverNameFor(int? rid, Map<String, dynamic>? veh) {
      final fromVeh = s(
        veh?['driver_name'] ?? asMap(veh?['driver'])['name'] ?? veh?['driver'],
      );
      if (fromVeh.isNotEmpty) return fromVeh;
      final r = routeById(rid);
      final fromRoute = s(
        r?['driver_name'] ??
            asMap(r?['driver'])['name'] ??
            asMap(r?['vehicle'])['driver_name'],
      );
      if (fromRoute.isNotEmpty) return fromRoute;
      for (final t in _trips) {
        final tRid = transportInt(
          asMap(t['route'])['id'] ?? t['route_id'] ?? t['transport_route_id'],
        );
        if (tRid == rid) {
          final dn = s(
            t['driver_name'] ??
                asMap(t['vehicle'])['driver_name'] ??
                asMap(t['driver'])['name'],
          );
          if (dn.isNotEmpty) return dn;
        }
      }
      return '';
    }

    String driverPhoneFor(int? rid, Map<String, dynamic>? veh) {
      final fromVeh = s(
        veh?['driver_phone'] ?? asMap(veh?['driver'])['phone'] ?? veh?['phone'],
      );
      if (fromVeh.isNotEmpty) return fromVeh;
      final r = routeById(rid);
      final fromRoute = s(
        r?['driver_phone'] ??
            asMap(r?['driver'])['phone'] ??
            asMap(r?['vehicle'])['driver_phone'],
      );
      if (fromRoute.isNotEmpty) return fromRoute;
      for (final t in _trips) {
        final tRid = transportInt(
          asMap(t['route'])['id'] ?? t['route_id'] ?? t['transport_route_id'],
        );
        if (tRid == rid) {
          final dp = s(
            t['driver_phone'] ??
                asMap(t['vehicle'])['driver_phone'] ??
                asMap(t['driver'])['phone'],
          );
          if (dp.isNotEmpty) return dp;
        }
      }
      return '';
    }

    String capacityFor(int? rid, Map<String, dynamic>? veh) {
      final fromVeh = s(veh?['capacity']);
      if (fromVeh.isNotEmpty) return fromVeh;
      final r = routeById(rid);
      final fromRoute = s(r?['capacity'] ?? asMap(r?['vehicle'])['capacity']);
      if (fromRoute.isNotEmpty) return fromRoute;
      for (final t in _trips) {
        final tRid = transportInt(
          asMap(t['route'])['id'] ?? t['route_id'] ?? t['transport_route_id'],
        );
        if (tRid == rid) {
          final cap = s(t['capacity'] ?? asMap(t['vehicle'])['capacity']);
          if (cap.isNotEmpty) return cap;
        }
      }
      return '';
    }

    int? routeId;
    String? routeName;
    int? vehicleId;
    String? vehicleName;
    String driverName = '';
    String driverPhone = '';
    String vehicleCapacity = '';

    var direction = DateTime.now().hour < 12 ? 'morning' : 'evening';
    var tripDate = _date;
    final now = TimeOfDay.now();
    var startTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final msg = await showFormSheet(
      context: context,
      title: l.t('Safari Mpya', 'Create Trip'),
      submitLabel: l.t('Unda Safari', 'Create Trip'),
      fields: (ctx, set) {
        final palette = ctx.palette;
        Widget segChoice(String label, bool on, VoidCallback onTap) {
          return Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: on ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : palette.muted,
                  ),
                ),
              ),
            ),
          );
        }

        Widget readOnlyInfoRow(IconData icon, String label, String value) {
          return Row(
            children: [
              Icon(icon, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.muted,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value.isEmpty ? '—' : value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                  ),
                ),
              ),
            ],
          );
        }

        return [
          AppSheetField(
            label: '${l.t('Njia', 'Route')} *',
            value: routeName,
            placeholder: l.t('Chagua njia', 'Select route'),
            icon: Icons.alt_route_rounded,
            onTap: () async {
              if (_routes.isEmpty) return;
              final p = await showAppPickerSheet(
                context: ctx,
                title: l.t('Chagua Njia', 'Select Route'),
                options: [
                  for (final r in _routes)
                    AppPickerOption(
                      id: '${transportInt(r['routeID'] ?? r['id']) ?? ''}',
                      label: routeLabel(r),
                      icon: Icons.alt_route_rounded,
                    ),
                ],
              );
              if (p == null) return;
              final pickedRid = int.tryParse(p.id);
              final matchedVeh =
                  vehicleForRoute(pickedRid) ??
                  (_vehicles.isNotEmpty ? _vehicles.first : null);
              set(() {
                routeId = pickedRid;
                routeName = p.label;
                if (matchedVeh != null) {
                  vehicleId = transportInt(
                    matchedVeh['vehicleID'] ??
                        matchedVeh['transport_vehicle_id'] ??
                        matchedVeh['id'],
                  );
                  vehicleName = vehicleLabel(matchedVeh);
                } else {
                  vehicleId = null;
                  vehicleName = null;
                }
                driverName = driverNameFor(pickedRid, matchedVeh);
                driverPhone = driverPhoneFor(pickedRid, matchedVeh);
                vehicleCapacity = capacityFor(pickedRid, matchedVeh);
              });
            },
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l.t('Mwelekeo', 'Direction')} *',
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: palette.chip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    segChoice(
                      l.t('Asubuhi', 'Morning'),
                      direction == 'morning',
                      () => set(() => direction = 'morning'),
                    ),
                    segChoice(
                      l.t('Jioni', 'Evening'),
                      direction == 'evening',
                      () => set(() => direction = 'evening'),
                    ),
                    segChoice(
                      l.t('Nyingine', 'Other'),
                      direction == 'other',
                      () => set(() => direction = 'other'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: AppSheetField(
                  label: '${l.t('Tarehe', 'Date')} *',
                  value: tripDate,
                  placeholder: l.t('Chagua tarehe', 'Select date'),
                  icon: Icons.calendar_today_rounded,
                  onTap: () async {
                    final d = await pickTransportDate(ctx, tripDate);
                    if (d != null) set(() => tripDate = d);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppSheetField(
                  label: '${l.t('Muda', 'Time')} *',
                  value: startTime,
                  placeholder: l.t('Chagua muda', 'Select time'),
                  icon: Icons.access_time_rounded,
                  onTap: () async {
                    final parts = startTime.split(':');
                    final init = TimeOfDay(
                      hour: int.tryParse(parts.first) ?? TimeOfDay.now().hour,
                      minute: parts.length > 1
                          ? (int.tryParse(parts[1]) ?? TimeOfDay.now().minute)
                          : TimeOfDay.now().minute,
                    );
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: init,
                    );
                    if (picked != null) {
                      set(() {
                        startTime =
                            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                      });
                    }
                  },
                ),
              ),
            ],
          ),
          if (routeId != null) ...[
            AppSheetField(
              label: '${l.t('Gari', 'Vehicle')} *',
              value: vehicleName,
              placeholder: l.t('Chagua gari', 'Select vehicle'),
              icon: Icons.directions_bus_rounded,
              onTap: () async {
                if (_vehicles.isEmpty) return;
                final p = await showAppPickerSheet(
                  context: ctx,
                  title: l.t('Chagua Gari', 'Select Vehicle'),
                  options: [
                    for (final v in _vehicles)
                      AppPickerOption(
                        id: '${transportInt(v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id']) ?? ''}',
                        label: vehicleLabel(v),
                        subtitle: [
                          if (s(v['driver_name']).isNotEmpty)
                            '${l.t('Dereva', 'Driver')}: ${s(v['driver_name'])}',
                          if (s(v['driver_phone']).isNotEmpty)
                            s(v['driver_phone']),
                          if (s(v['capacity']).isNotEmpty)
                            '${l.t('Uwezo', 'Capacity')}: ${s(v['capacity'])}',
                        ].join(' · '),
                        icon: Icons.directions_bus_rounded,
                      ),
                  ],
                );
                if (p == null) return;
                final pickedId = int.tryParse(p.id);
                final pickedVeh = vehicleById(pickedId);
                set(() {
                  vehicleId = pickedId;
                  vehicleName = p.label;
                  driverName = driverNameFor(routeId, pickedVeh);
                  driverPhone = driverPhoneFor(routeId, pickedVeh);
                  vehicleCapacity = capacityFor(routeId, pickedVeh);
                });
              },
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: palette.chip,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border, width: 0.8),
              ),
              child: Column(
                children: [
                  readOnlyInfoRow(
                    Icons.person_outline_rounded,
                    l.t('Dereva', 'Driver'),
                    driverName,
                  ),
                  Divider(height: 16, color: palette.border),
                  readOnlyInfoRow(
                    Icons.phone_outlined,
                    l.t('Simu', 'Phone'),
                    driverPhone,
                  ),
                  Divider(height: 16, color: palette.border),
                  readOnlyInfoRow(
                    Icons.event_seat_outlined,
                    l.t('Uwezo', 'Capacity'),
                    vehicleCapacity,
                  ),
                ],
              ),
            ),
          ],
        ];
      },
      onSubmit: () async {
        if (routeId == null) {
          throw FormError(l.t('Chagua njia', 'Please select a route'));
        }
        if (vehicleId == null) {
          throw FormError(l.t('Chagua gari', 'Please select a vehicle'));
        }
        final res = await api.createTrip({
          'transport_route_id': routeId,
          'transport_vehicle_id': vehicleId,
          'direction': direction,
          'start_at': '$tripDate $startTime',
        });
        if (res['success'] == false) {
          throw FormError(
            s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Safari imeundwa', 'Trip scheduled.')
            : s(res['message']);
      },
    );

    if (msg != null && mounted) {
      showAppToast(context, msg);
      await _load(soft: true);
      widget.onChanged?.call();
    }
  }

  Future<void> _startTrip(Map<String, dynamic> trip) async {
    if (!await confirmAction(
      context,
      sw: 'Anza safari hii?',
      en: 'Start this trip?',
    )) {
      return;
    }
    if (!mounted) return;
    final id = transportInt(trip['id'] ?? trip['trip_id'] ?? trip['tripID']);
    if (id == null || _busyTripId != null) return;
    final l = context.read<LocaleProvider>();
    final route = s(
      trip['route_name'] ?? asMap(trip['route'])['name'] ?? trip['title'],
    );
    final dir = s(trip['direction']);

    final ok = await _showConfirmDialog(
      context,
      title: l.t('Anza Safari?', 'Start Journey?'),
      message: l.t(
        'Thibitisha kuanza safari${route.isNotEmpty ? ' ya $route' : ''}${dir.isNotEmpty ? ' ($dir)' : ''}?',
        'Confirm starting the ${dir.isNotEmpty ? '$dir ' : ''}journey${route.isNotEmpty ? ' for $route' : ''}?',
      ),
      confirmLabel: l.t('Ndiyo, Anza', 'Start Journey'),
      confirmColor: transportGreen,
    );
    if (!ok || !mounted) return;

    setState(() => _busyTripId = id);
    try {
      final res = await context.read<TransportApi>().openTrip(id);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Safari imeanza', 'Journey started')
            : s(res['message']),
      );
      await _load(soft: true);
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busyTripId = null);
    }
  }

  Future<void> _acceptStudent(Map<String, dynamic> trip) async {
    final l = context.read<LocaleProvider>();
    final id = transportInt(trip['id'] ?? trip['trip_id'] ?? trip['tripID']);
    if (id == null) return;
    final vid = transportInt(
      trip['vehicle_id'] ??
          trip['transport_vehicle_id'] ??
          asMap(trip['vehicle'])['id'],
    );
    final dir = s(trip['direction']).toLowerCase();
    final msg = await showTransportBoardSheet(
      context,
      vehicles: _vehicles,
      initialVehicleId: vid,
      tripId: id,
      initialDirection: dir.isEmpty ? null : dir,
      title: l.t('Pokea Mwanafunzi', 'Accept Student'),
      submitLabel: l.t('Pokea Kwenye Basi', 'Accept onto Bus'),
      simpleMode: true,
      confirmBeforeSubmit: true,
    );
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    await _load(soft: true);
    widget.onChanged?.call();
  }

  Future<void> _openMarkLanded(Map<String, dynamic> trip) async {
    final id = transportInt(trip['id'] ?? trip['trip_id'] ?? trip['tripID']);
    if (id == null) return;
    final completed = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MarkStudentsLandedSheet(
        tripId: id,
        initialTrip: trip,
        onCompleteRequested: () async {
          Navigator.of(context).pop(true);
        },
      ),
    );
    if (!mounted) return;
    await _load(soft: true);
    widget.onChanged?.call();
    if (completed == true && mounted) {
      await _completeTrip(trip);
    }
  }

  Future<void> _completeTrip(Map<String, dynamic> trip) async {
    if (!await confirmAction(
      context,
      sw: 'Kamilisha safari hii?',
      en: 'Complete this trip?',
    )) {
      return;
    }
    if (!mounted) return;
    final id = transportInt(trip['id'] ?? trip['trip_id'] ?? trip['tripID']);
    if (id == null || _busyTripId != null) return;
    final l = context.read<LocaleProvider>();
    final route = s(
      trip['route_name'] ?? asMap(trip['route'])['name'] ?? trip['title'],
    );
    final ok = await _showConfirmDialog(
      context,
      title: l.t('Maliza Safari?', 'Complete Trip?'),
      message: l.t(
        'Una uhakika unataka kumaliza safari${route.isNotEmpty ? ' ya $route' : ''}?',
        'Are you sure you want to complete this trip${route.isNotEmpty ? ' ($route)' : ''}?',
      ),
      confirmLabel: l.t('Maliza Safari', 'Complete Trip'),
    );
    if (!ok || !mounted) return;

    setState(() => _busyTripId = id);
    try {
      final res = await context.read<TransportApi>().completeTrip(id);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Safari imekamilika', 'Trip completed')
            : s(res['message']),
      );
      await _load(soft: true);
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'students_still_on_bus' || e.statusCode == 422) {
        setState(() => _busyTripId = null);
        final cleanMsg = e.message
            .replaceAll(
              RegExp(r'\s*\(or pass force=1\)', caseSensitive: false),
              '',
            )
            .trim();
        final forceComplete = await showTransportConfirmDialog(
          context,
          title: l.t('Wanafunzi Bado Wamo Basini', 'Students Still on Bus'),
          message: cleanMsg.isNotEmpty ? cleanMsg : e.message,
          cancelLabel: l.t('Ameshuka', 'Mark Landed'),
          confirmLabel: l.t('Maliza', 'Force End'),
          confirmColor: transportRed,
        );
        if (!mounted) return;
        if (!forceComplete) {
          await _openMarkLanded(trip);
        } else {
          setState(() => _busyTripId = id);
          try {
            final res2 = await context.read<TransportApi>().completeTrip(
              id,
              force: true,
            );
            if (!mounted) return;
            showAppToast(
              context,
              s(res2['message']).isEmpty
                  ? l.t('Safari imekamilika', 'Trip completed')
                  : s(res2['message']),
            );
            await _load(soft: true);
            widget.onChanged?.call();
          } catch (e2) {
            if (!mounted) return;
            showAppToast(context, friendlyError(e2), error: true);
          } finally {
            if (mounted) setState(() => _busyTripId = null);
          }
        }
        return;
      }
      showAppToast(context, friendlyError(e), error: true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busyTripId = null);
    }
  }

  Future<void> _openTripDetails(Map<String, dynamic> trip) async {
    final id = transportInt(trip['id'] ?? trip['trip_id'] ?? trip['tripID']);
    if (id == null) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TripDetailBottomSheet(tripId: id, initialTrip: trip),
    );
    if (!mounted) return;
    await _load(soft: true);
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    return AppScreenScaffold(
      title: l.t('Safari za Basi', 'Trips'),
      subtitle: _date,
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: l.t('Tarehe', 'Date'),
          onPressed: _pickDate,
          icon: const Icon(
            Icons.calendar_today_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        IconButton(
          tooltip: l.t('Safari Mpya', 'Create Trip'),
          onPressed: _createTrip,
          icon: const Icon(
            Icons.add_circle_outline_rounded,
            color: Colors.white,
            size: 23,
          ),
        ),
      ],
      body: ColoredBox(
        color: palette.page,
        child: _loading && _trips.isEmpty
            ? const SkeletonList()
            : _error != null && _trips.isEmpty
            ? AppEmptyState(
                title: _error!,
                actionLabel: l.t('Jaribu tena', 'Try again'),
                onAction: _load,
              )
            : _trips.isEmpty
            ? RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () => _load(soft: true),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 120),
                  children: [
                    AppEmptyState(
                      title: l.t(
                        'Hakuna safari kwa tarehe hii',
                        'No trips for this date',
                      ),
                      actionLabel: l.t('Unda Safari', 'Create Trip'),
                      onAction: _createTrip,
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () => _load(soft: true),
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    14,
                    16,
                    widget.embedded ? 115 : 28,
                  ),
                  itemCount: _trips.length,
                  itemBuilder: (_, i) {
                    final t = _trips[i];
                    final tripId = transportInt(
                      t['id'] ?? t['trip_id'] ?? t['tripID'],
                    );
                    final route = s(
                      t['route_name'] ??
                          asMap(t['route'])['name'] ??
                          t['title'],
                    );
                    final vehicleObj = asMap(t['vehicle']);
                    final vehicle = s(
                      vehicleObj['label'] ??
                          t['vehicle_name'] ??
                          t['plate_number'] ??
                          vehicleObj['plate_number'],
                    );
                    final startTime = s(
                      t['start_time'] ?? t['start_at_display'],
                    );
                    final dir = s(t['direction']).toLowerCase();
                    final acceptedCount = transportInt(t['accepted_count']);
                    final landedCount = transportInt(t['landed_count']);
                    final remainingOnBus = transportInt(t['remaining_on_bus']);
                    final capacity = transportInt(
                      t['capacity'] ?? vehicleObj['capacity'],
                    );
                    final rawStatus = s(t['status']);
                    final statusLower = rawStatus.toLowerCase();
                    final isScheduled =
                        statusLower.isEmpty ||
                        statusLower.contains('sched') ||
                        statusLower.contains('pend') ||
                        statusLower.contains('ready');
                    final tone = transportStatusColor(rawStatus);
                    final actions = _TripActions.fromTrip(t);
                    final secsLeft = isScheduled ? _secondsUntilStart(t) : 0;
                    final countdownLabel = secsLeft > 0
                        ? _formatCountdown(secsLeft)
                        : null;

                    final sub = [
                      if (vehicle.isNotEmpty) vehicle,
                      if (startTime.isNotEmpty) startTime,
                      if (dir.isNotEmpty)
                        '${dir[0].toUpperCase()}${dir.substring(1)}',
                      if (acceptedCount != null && capacity != null)
                        '$acceptedCount/$capacity',
                      if (landedCount != null && actions.canLand)
                        '${l.t('Wameshuka', 'Landed')}: $landedCount',
                    ].join(' · ');

                    final waitingNextDay = t['waiting_for_next_day'] == true;
                    final nextScheduledDisplay = waitingNextDay
                        ? s(
                            t['next_scheduled_display'] ??
                                t['next_scheduled_at'],
                          )
                        : '';

                    return _TripListCard(
                      title: route.isEmpty ? l.t('Safari', 'Trip') : route,
                      subtitle: sub,
                      direction: dir,
                      statusText: rawStatus.isEmpty ? 'Scheduled' : rawStatus,
                      statusColor: tone,
                      statusIcon: transportStatusIcon(rawStatus),
                      nextScheduledDisplay: nextScheduledDisplay.isEmpty
                          ? null
                          : nextScheduledDisplay,
                      actions: actions,
                      isScheduled: isScheduled,
                      acceptedCount: acceptedCount ?? 0,
                      secondsToStart: secsLeft,
                      countdownLabel: countdownLabel,
                      remainingOnBus: remainingOnBus,
                      busy: tripId != null && _busyTripId == tripId,
                      onViewDetails: () => _openTripDetails(t),
                      onStart: () => _startTrip(t),
                      onAcceptStudent: () => _acceptStudent(t),
                      onMarkLanded: () => _openMarkLanded(t),
                      onComplete: () => _completeTrip(t),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _TripListCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String direction;
  final String statusText;
  final Color statusColor;
  final IconData statusIcon;
  final String? nextScheduledDisplay;
  final _TripActions actions;
  final bool isScheduled;
  final int acceptedCount;
  final int secondsToStart;
  final String? countdownLabel;
  final int? remainingOnBus;
  final bool busy;
  final VoidCallback onViewDetails;
  final VoidCallback onStart;
  final VoidCallback onAcceptStudent;
  final VoidCallback onMarkLanded;
  final VoidCallback onComplete;

  const _TripListCard({
    required this.title,
    required this.subtitle,
    required this.direction,
    required this.statusText,
    required this.statusColor,
    required this.statusIcon,
    this.nextScheduledDisplay,
    required this.actions,
    required this.isScheduled,
    required this.acceptedCount,
    required this.secondsToStart,
    required this.countdownLabel,
    required this.remainingOnBus,
    required this.busy,
    required this.onViewDetails,
    required this.onStart,
    required this.onAcceptStudent,
    required this.onMarkLanded,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    final waitingForStart = isScheduled && secondsToStart > 0;
    final eveningNeedsStudent =
        isScheduled && direction == 'evening' && acceptedCount == 0;
    final showStartButton =
        actions.canStart || waitingForStart || eveningNeedsStudent;
    final startEnabled =
        !waitingForStart && !eveningNeedsStudent && actions.canStart && !busy;

    // Build action buttons strictly driven by server `allowed_actions` + countdown.
    final buttons = <Widget>[
      _TripActionButton(
        label: l.t('Maelezo', 'View Details'),
        icon: Icons.info_outline_rounded,
        tinted: true,
        color: AppColors.primary,
        onTap: onViewDetails,
      ),
      if (actions.canAccept)
        _TripActionButton(
          label: l.t('Pokea Mwanafunzi', 'Accept Students'),
          icon: Icons.qr_code_scanner_rounded,
          color: AppColors.primary,
          onTap: onAcceptStudent,
        ),
      if (showStartButton)
        _TripActionButton(
          label: waitingForStart && countdownLabel != null
              ? '${l.t('Inaanza', 'Starts')} $countdownLabel'
              : l.t('Anza Safari', 'Start Journey'),
          icon: waitingForStart
              ? Icons.timer_outlined
              : Icons.play_arrow_rounded,
          color: transportGreen,
          loading: busy,
          onTap: startEnabled ? onStart : null,
        ),
      if (actions.canLand)
        _TripActionButton(
          label: remainingOnBus != null && remainingOnBus! > 0
              ? '${l.t('Shusha', 'Mark Landed')} ($remainingOnBus)'
              : l.t('Shusha Wanafunzi', 'Mark Landed'),
          icon: Icons.how_to_reg_rounded,
          color: transportOrange,
          onTap: onMarkLanded,
        ),
      if (actions.canComplete)
        _TripActionButton(
          label: l.t('Maliza Safari', 'Complete Trip'),
          icon: Icons.flag_rounded,
          color: const Color(0xFF1E293B),
          loading: busy,
          onTap: busy ? null : onComplete,
        ),
    ];

    // Layout buttons neatly in rows of 2 so nothing overflows on small phones.
    final rows = <Widget>[];
    for (var i = 0; i < buttons.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      final left = buttons[i];
      final right = (i + 1 < buttons.length) ? buttons[i + 1] : null;
      rows.add(
        Row(
          children: [
            Expanded(child: left),
            if (right != null) ...[
              const SizedBox(width: 8),
              Expanded(child: right),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onViewDetails,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.route_rounded,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: palette.text,
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.muted,
                              ),
                            ),
                          ],
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Icon(statusIcon, size: 13, color: statusColor),
                              const SizedBox(width: 5),
                              Text(
                                statusText,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                          if (nextScheduledDisplay != null &&
                              nextScheduledDisplay!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.event_repeat_rounded,
                                  size: 13,
                                  color: transportBlue,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    '${l.t('Safari ijayo', 'Next trip')}: $nextScheduledDisplay',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: transportBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...rows,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TripActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool tinted;
  final bool loading;
  final VoidCallback? onTap;

  const _TripActionButton({
    required this.label,
    required this.icon,
    required this.color,
    this.tinted = false,
    this.loading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (tinted) {
      return SizedBox(
        height: 40,
        child: TextButton.icon(
          onPressed: onTap,
          style: TextButton.styleFrom(
            backgroundColor: color.withValues(alpha: 0.08),
            foregroundColor: color,
            side: BorderSide(color: color.withValues(alpha: 0.28), width: 1),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
          icon: Icon(icon, size: 16),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: 40,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        icon: loading
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(icon, size: 16),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

/// Dedicated **Mark Students Landed** bottom sheet for evening drop-offs.
/// No QR scanner / Accept UI — lists accepted students one by one with a
/// **Mark Landed** button (`POST /api/v1/transport/trips/{id}/land`) and
/// green **Landed · HH:MM** badge once dropped off.
class _MarkStudentsLandedSheet extends StatefulWidget {
  final int tripId;
  final Map<String, dynamic> initialTrip;
  final Future<void> Function() onCompleteRequested;

  const _MarkStudentsLandedSheet({
    required this.tripId,
    required this.initialTrip,
    required this.onCompleteRequested,
  });

  @override
  State<_MarkStudentsLandedSheet> createState() =>
      _MarkStudentsLandedSheetState();
}

class _MarkStudentsLandedSheetState extends State<_MarkStudentsLandedSheet> {
  Map<String, dynamic> _trip = const {};
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _accepted = const [];
  bool _loading = true;
  int? _landingKey;
  String? _error;

  @override
  void initState() {
    super.initState();
    _trip = widget.initialTrip;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft) setState(() => _loading = true);
    try {
      final res = await context.read<TransportApi>().tripDetail(widget.tripId);
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final trip = asMap(data['trip']).isNotEmpty ? asMap(data['trip']) : data;
      final summary = asMap(data['summary']);
      final accepted = asMaps(
        data['accepted'] ?? data['students'] ?? trip['accepted'],
      );
      setState(() {
        _trip = trip;
        _summary = summary;
        _accepted = accepted;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  String _acceptedLandedPoint(Map<String, dynamic> st) {
    final nestedStudent = asMap(st['student']);
    final pointObj = asMap(st['pickup_point']);
    return s(
      st['landed_point'] ??
          pointObj['name'] ??
          (st['pickup_point'] is String ? st['pickup_point'] : null) ??
          st['pickup_point_name'] ??
          st['drop_off_point'] ??
          st['landing_point'] ??
          st['stop_name'] ??
          nestedStudent['pickup_point'] ??
          nestedStudent['pickup_point_name'],
    );
  }

  Future<void> _markLanded(Map<String, dynamic> st, int index) async {
    if (!await confirmAction(
      context,
      sw: 'Thibitisha mwanafunzi ameshuka?',
      en: 'Mark this student as dropped off?',
    )) {
      return;
    }
    if (!mounted) return;
    if (_landingKey != null) return;
    final l = context.read<LocaleProvider>();
    final studentObj = asMap(st['student']);
    final studentId = transportInt(
      studentObj['id'] ?? st['studentID'] ?? st['student_id'],
    );
    final regId = transportInt(st['registration_id']);
    if (studentId == null && regId == null) return;

    setState(() => _landingKey = index);
    try {
      final res = await context.read<TransportApi>().landStudent(
        widget.tripId,
        studentId: studentId,
        registrationId: regId,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Amerekodiwa ameshuka', 'Marked as landed')
            : s(res['message']),
      );
      await _load(soft: true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _landingKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    final route = s(
      _trip['route_name'] ?? asMap(_trip['route'])['name'] ?? _trip['title'],
    );
    final boardedCount =
        transportInt(_summary['boarded_count'] ?? _trip['accepted_count']) ??
        _accepted.length;
    final landedCount =
        transportInt(_summary['landed_count'] ?? _trip['landed_count']) ??
        _accepted.where((e) => e['is_landed'] == true).length;
    final remaining =
        transportInt(
          _summary['remaining_on_bus'] ?? _trip['remaining_on_bus'],
        ) ??
        (boardedCount - landedCount).clamp(0, boardedCount);

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: palette.page,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: palette.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.t('Shusha Wanafunzi', 'Mark Students Landed'),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: palette.text,
                        ),
                      ),
                      Text(
                        [
                          if (route.isNotEmpty) route,
                          '${l.t('Wameshuka', 'Landed')}: $landedCount / $boardedCount',
                          '${l.t('Wamebaki', 'On bus')}: $remaining',
                        ].join(' · '),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.muted),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),
          Flexible(
            child: _loading && _accepted.isEmpty
                ? const SkeletonList()
                : _error != null && _accepted.isEmpty
                ? AppEmptyState(
                    title: _error!,
                    actionLabel: l.t('Jaribu tena', 'Try again'),
                    onAction: _load,
                  )
                : _accepted.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: AppEmptyState(
                      title: l.t(
                        'Hakuna mwanafunzi kwenye safari hii',
                        'No students on this trip',
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    itemCount: _accepted.length,
                    itemBuilder: (_, i) {
                      final st = _accepted[i];
                      final name = _acceptedStudentName(st);
                      final landedPoint = _acceptedLandedPoint(st);
                      final isLanded = st['is_landed'] == true;
                      final landedDisplay = s(
                        st['landed_at_display'] ?? st['landed_at'],
                      );
                      final busy = _landingKey == i;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: palette.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isLanded
                                  ? transportGreen.withValues(alpha: 0.35)
                                  : palette.border,
                              width: 0.9,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color:
                                      (isLanded
                                              ? transportGreen
                                              : AppColors.primary)
                                          .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  isLanded
                                      ? Icons.check_circle_rounded
                                      : Icons.person_outline_rounded,
                                  color: isLanded
                                      ? transportGreen
                                      : AppColors.primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name.isEmpty ? '—' : name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: palette.text,
                                      ),
                                    ),
                                    if (landedPoint.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.location_on_outlined,
                                            size: 13.5,
                                            color: palette.muted,
                                          ),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              landedPoint,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Century Gothic',
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: palette.muted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (isLanded)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: transportGreen.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    landedDisplay.isNotEmpty
                                        ? '${l.t('Ameshuka', 'Landed')} · $landedDisplay'
                                        : l.t('Ameshuka', 'Landed'),
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: transportGreen,
                                    ),
                                  ),
                                )
                              else
                                SizedBox(
                                  height: 36,
                                  child: FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => _markLanded(st, i),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: busy
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            l.t('Ameshuka', 'Mark Landed'),
                                            style: const TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (remaining == 0 && _accepted.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: widget.onCompleteRequested,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.flag_rounded, size: 18),
                    label: Text(
                      l.t(
                        'Wote Wameshuka — Maliza Safari',
                        'All Landed — Complete Trip',
                      ),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Clean scrollable **Trip Details** Bottom Sheet (without DraggableScrollableSheet
/// so closing/nested dialogs never trigger `_dependents.isEmpty`).
class _TripDetailBottomSheet extends StatefulWidget {
  final int tripId;
  final Map<String, dynamic> initialTrip;

  const _TripDetailBottomSheet({
    required this.tripId,
    required this.initialTrip,
  });

  @override
  State<_TripDetailBottomSheet> createState() => _TripDetailBottomSheetState();
}

class _TripDetailBottomSheetState extends State<_TripDetailBottomSheet> {
  Map<String, dynamic> _trip = const {};
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _accepted = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _trip = widget.initialTrip;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft) setState(() => _loading = true);
    try {
      final res = await context.read<TransportApi>().tripDetail(widget.tripId);
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final trip = asMap(data['trip']).isNotEmpty ? asMap(data['trip']) : data;
      final summary = asMap(data['summary']);
      final accepted = asMaps(
        data['accepted'] ??
            data['manifest'] ??
            data['students'] ??
            trip['accepted'] ??
            trip['manifest'] ??
            trip['students'],
      );
      setState(() {
        _trip = trip;
        _summary = summary;
        _accepted = accepted;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final maxH = MediaQuery.sizeOf(context).height * 0.86;

    final route = s(
      _trip['route_name'] ?? asMap(_trip['route'])['name'] ?? _trip['title'],
    );
    final vehObj = asMap(_trip['vehicle']);
    final vehicleLabelText = s(vehObj['label']);
    final vehicleName = s(_trip['vehicle_name'] ?? vehObj['name']);
    final plate = s(_trip['plate_number'] ?? vehObj['plate_number']);
    final vehicle = vehicleLabelText.isNotEmpty
        ? vehicleLabelText
        : [
            if (vehicleName.isNotEmpty) vehicleName,
            if (plate.isNotEmpty && plate != vehicleName) plate,
          ].join(' · ');
    final direction = s(_trip['direction']);
    final tripDate = s(_trip['trip_date']);
    final startDisplay = s(_trip['start_at_display'] ?? _trip['start_time']);
    final driverName = s(_trip['driver_name'] ?? vehObj['driver_name']);
    final driverPhone = s(_trip['driver_phone'] ?? vehObj['driver_phone']);
    final capacity = s(_trip['capacity'] ?? vehObj['capacity']);
    final notes = s(_trip['notes']);
    final rawStatus = s(_trip['status']);
    final statusColor = transportStatusColor(rawStatus);

    final boardedCount =
        transportInt(_summary['boarded_count'] ?? _trip['accepted_count']) ??
        _accepted.length;
    final landedCount =
        transportInt(_summary['landed_count'] ?? _trip['landed_count']) ??
        _accepted.where((e) => e['is_landed'] == true).length;
    final remainingCount =
        transportInt(
          _summary['remaining_on_bus'] ?? _trip['remaining_on_bus'],
        ) ??
        (boardedCount - landedCount).clamp(0, boardedCount);

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: palette.page,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: palette.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        route.isEmpty
                            ? l.t('Maelezo ya Safari', 'Trip Details')
                            : route,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: palette.text,
                        ),
                      ),
                      if (vehicle.isNotEmpty)
                        Text(
                          vehicle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    rawStatus.isEmpty ? 'SCHEDULED' : rawStatus.toUpperCase(),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: statusColor,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.muted),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),
          Flexible(
            child: _loading && _accepted.isEmpty
                ? const SkeletonList()
                : _error != null && _accepted.isEmpty
                ? AppEmptyState(
                    title: _error!,
                    actionLabel: l.t('Jaribu tena', 'Try again'),
                    onAction: _load,
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      // Summary pills (Boarded / Landed / On Bus)
                      Row(
                        children: [
                          Expanded(
                            child: _MiniTripStat(
                              label: l.t('Waliopanda', 'Boarded'),
                              value: '$boardedCount',
                              bg: palette.isDark
                                  ? const Color(0xFF1A2538)
                                  : const Color(0xFFE8F0FE),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MiniTripStat(
                              label: l.t('Wameshuka', 'Landed'),
                              value: '$landedCount',
                              bg: palette.isDark
                                  ? const Color(0xFF162C1E)
                                  : const Color(0xFFE6F9EC),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MiniTripStat(
                              label: l.t('Basini', 'On Bus'),
                              value: '$remainingCount',
                              bg: palette.isDark
                                  ? const Color(0xFF2E2818)
                                  : const Color(0xFFFFF8E1),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: palette.border, width: 0.8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final info in [
                              (
                                l.t('Tarehe / Muda', 'Date / Time'),
                                startDisplay.isNotEmpty
                                    ? startDisplay
                                    : tripDate,
                              ),
                              (
                                l.t('Mwelekeo', 'Direction'),
                                direction.isEmpty
                                    ? ''
                                    : '${direction[0].toUpperCase()}${direction.substring(1)}',
                              ),
                              (l.t('Gari', 'Vehicle'), vehicle),
                              (
                                l.t('Dereva', 'Driver'),
                                [
                                  if (driverName.isNotEmpty) driverName,
                                  if (driverPhone.isNotEmpty) driverPhone,
                                ].join(' · '),
                              ),
                              (
                                l.t('Uwezo', 'Capacity'),
                                capacity.isEmpty
                                    ? ''
                                    : '$boardedCount / $capacity',
                              ),
                              if (_trip['waiting_for_next_day'] == true)
                                (
                                  l.t('Safari Ijayo', 'Next Scheduled'),
                                  s(
                                    _trip['next_scheduled_display'] ??
                                        _trip['next_scheduled_at'],
                                  ),
                                ),
                              (l.t('Maelezo', 'Notes'), notes),
                            ])
                              if (info.$2.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 96,
                                        child: Text(
                                          info.$1,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: palette.muted,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          info.$2,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: palette.text,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${l.t('Wanafunzi Waliopanda', 'Boarded / Accepted Students')} (${_accepted.length})',
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_accepted.isEmpty)
                        AppEmptyState(
                          title: l.t(
                            'Hakuna mwanafunzi aliyepanda bado',
                            'No boarded students yet',
                          ),
                        )
                      else
                        for (final st in _accepted)
                          () {
                            final name = _acceptedStudentName(st);
                            final adm = s(
                              asMap(st['student'])['admission_number'] ??
                                  st['admission_number'],
                            );
                            final time = s(
                              st['logged_at_display'] ??
                                  st['logged_at'] ??
                                  st['boarded_at'],
                            );
                            final pass = s(st['pass_code']);
                            final landedPoint = s(
                              st['landed_point'] ??
                                  asMap(st['pickup_point'])['name'] ??
                                  st['pickup_point_name'],
                            );
                            final src = s(st['source']);
                            final isLanded = st['is_landed'] == true;
                            final landedDisplay = s(
                              st['landed_at_display'] ?? st['landed_at'],
                            );
                            final statusText = isLanded
                                ? (landedDisplay.isNotEmpty
                                      ? '${l.t('Ameshuka', 'Landed')} · $landedDisplay'
                                      : l.t('Ameshuka', 'Landed'))
                                : s(
                                    st['event_type'] ??
                                        st['boarding_status'] ??
                                        st['status'] ??
                                        'Boarded',
                                  );
                            final statusCol = isLanded
                                ? transportGreen
                                : transportStatusColor(statusText);

                            return TransportListCard(
                              leadingIcon: isLanded
                                  ? Icons.check_circle_rounded
                                  : (src.toLowerCase() == 'qr'
                                        ? Icons.qr_code_2_rounded
                                        : Icons.person_outline_rounded),
                              leadingColor: isLanded
                                  ? transportGreen
                                  : AppColors.primary,
                              title: name.isEmpty
                                  ? (pass.isNotEmpty ? pass : '—')
                                  : name,
                              subtitle: [
                                if (landedPoint.isNotEmpty) landedPoint,
                                if (adm.isNotEmpty) adm,
                                if (time.isNotEmpty) time,
                              ].join(' · '),
                              statusText: statusText,
                              statusColor: statusCol,
                              statusIcon: isLanded
                                  ? Icons.check_circle_outline_rounded
                                  : transportStatusIcon(statusText),
                              onTap: () => showTransportDetailSheet(
                                context,
                                sheetTitle: l.t(
                                  'Mwanafunzi',
                                  'Boarded Student',
                                ),
                                heading: name.isEmpty ? '—' : name,
                                rows: [
                                  (l.t('Usajili', 'Admission No'), adm, null),
                                  (
                                    l.t('Hali', 'Status'),
                                    statusText,
                                    statusCol,
                                  ),
                                  (
                                    l.t('Msimbo wa Pass', 'Pass Code'),
                                    pass,
                                    transportBlue,
                                  ),
                                  (
                                    l.t('Chanzo', 'Source'),
                                    src.toUpperCase(),
                                    null,
                                  ),
                                  (l.t('Alipanda', 'Boarded At'), time, null),
                                  if (landedDisplay.isNotEmpty)
                                    (
                                      l.t('Ameshuka', 'Landed At'),
                                      landedDisplay,
                                      transportGreen,
                                    ),
                                  (
                                    l.t('Maelezo', 'Notes'),
                                    s(st['notes']),
                                    null,
                                  ),
                                ],
                              ),
                            );
                          }(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _MiniTripStat extends StatelessWidget {
  final String label;
  final String value;
  final Color bg;

  const _MiniTripStat({
    required this.label,
    required this.value,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: palette.isDark
                  ? palette.text.withValues(alpha: 0.85)
                  : const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: palette.isDark ? palette.text : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
