import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/transport_api.dart';
import '../data/transport_tracker_service.dart';
import 'transport_widgets.dart';

class _PickupStop {
  final String name;
  final String routeName;
  final LatLng point;

  const _PickupStop({
    required this.name,
    required this.routeName,
    required this.point,
  });
}

/// Real-time 3D interactive school bus tracking map (`GET /transport/tracking/live`)
/// backed by always-on continuous GPS broadcasting (`TransportTrackerService`).
///
/// Shows `assets/images/school_bus.png` directly on the map, clearly indicates
/// whether each bus is MOVING or STOPPED (and at which pickup point / duration),
/// and constantly broadcasts GPS to school management with NO stop button.
class TransportTrackingScreen extends StatefulWidget {
  const TransportTrackingScreen({super.key});

  @override
  State<TransportTrackingScreen> createState() =>
      _TransportTrackingScreenState();
}

class _TransportTrackingScreenState extends State<TransportTrackingScreen>
    with SingleTickerProviderStateMixin {
  final _mapCtrl = MapController();
  late final AnimationController _animCtrl;

  List<Map<String, dynamic>> _locations = const [];
  List<Map<String, dynamic>> _activeTrips = const [];
  List<_PickupStop> _stops = const [];
  bool _loading = true;
  bool _endingTrip = false;
  bool _is3d = true;
  bool _satellite = false;
  bool _followBus = true;
  bool _hasCentered = false;

  Timer? _pollTimer;
  Timer? _clockTimer;
  LatLng? _lastFollowedPoint;

  static const _defaultCenter = LatLng(-6.7924, 39.2083);

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final tracker = context.read<TransportTrackerService>();
      await tracker.ensureStarted();
      await _load();
      await _loadStops();
    });
    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _load(soft: true),
    );
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  (double, double)? _extractCoords(Map<String, dynamic> v) {
    final sources = [
      v,
      asMap(v['latest_location']),
      asMap(v['last_location']),
      asMap(v['location']),
      asMap(v['gps']),
      asMap(v['coordinates']),
    ];
    for (final src in sources) {
      if (src.isEmpty) continue;
      final lat = transportDouble(src['latitude'] ?? src['lat']);
      final lng = transportDouble(src['longitude'] ?? src['lng']);
      if (lat != null && lng != null && (lat != 0 || lng != 0)) {
        return (lat, lng);
      }
    }
    return null;
  }

  Future<void> _loadStops() async {
    try {
      final res = await context.read<TransportApi>().dashboard();
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final routes = asMaps(data['routes']);
      final stops = <_PickupStop>[];
      for (final r in routes) {
        final rName = routeLabel(r);
        for (final pp in asMaps(r['pickup_points'])) {
          final lat = transportDouble(pp['latitude'] ?? pp['lat']);
          final lng = transportDouble(pp['longitude'] ?? pp['lng']);
          final name = s(pp['name'] ?? pp['pickup_point_name']);
          if (lat != null &&
              lng != null &&
              (lat != 0 || lng != 0) &&
              name.isNotEmpty) {
            stops.add(
              _PickupStop(
                name: name,
                routeName: rName,
                point: LatLng(lat, lng),
              ),
            );
          }
        }
      }
      if (stops.isNotEmpty && mounted) {
        setState(() => _stops = stops);
      }
    } catch (_) {}
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft) setState(() => _loading = true);
    try {
      final api = context.read<TransportApi>();
      final tracker = context.read<TransportTrackerService>();
      final results = await Future.wait([
        api.liveTracking(),
        api
            .trips(date: transportTodayIso())
            .catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final res = results[0];
      final tripsRes = results[1];
      final d = asMap(res['data'] ?? res);
      final locs = asMaps(
        d['vehicles'] ?? d['locations'] ?? d['items'] ?? res['data'],
      );
      final td = asMap(tripsRes['data'] ?? tripsRes);
      final allTrips = asMaps(td['trips'] ?? td['items'] ?? tripsRes['data']);
      final activeTrips = allTrips.where((t) {
        final st = s(t['status']).toLowerCase();
        return st.contains('board') ||
            st.contains('open') ||
            st.contains('active') ||
            st.contains('progress');
      }).toList();

      tracker.setHasActiveTrip(activeTrips.isNotEmpty);
      setState(() {
        _locations = locs;
        _activeTrips = activeTrips;
        _loading = false;
      });
      if (!_hasCentered) {
        _hasCentered = true;
        _centerOnActiveBus(tracker);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Map<String, dynamic>? _activeTripFor(TransportTrackerService tracker) {
    if (_activeTrips.isEmpty) return null;
    final vid = tracker.activeVehicleId;
    if (vid != null) {
      for (final t in _activeTrips) {
        final tVid = transportInt(
          t['vehicle_id'] ??
              t['transport_vehicle_id'] ??
              asMap(t['vehicle'])['id'],
        );
        if (tVid == vid) return t;
      }
    }
    return _activeTrips.first;
  }

  Future<void> _endActiveTrip(Map<String, dynamic> trip) async {
    if (!await confirmAction(
      context,
      sw: 'Maliza safari hii?',
      en: 'End this trip?',
    )) {
      return;
    }
    if (!mounted) return;
    if (_endingTrip) return;
    final tripId = transportInt(
      trip['id'] ?? trip['trip_id'] ?? trip['tripID'],
    );
    if (tripId == null) return;
    final l = context.read<LocaleProvider>();
    final routeName = s(
      trip['route_name'] ?? asMap(trip['route'])['name'] ?? trip['title'],
    );
    final confirmed = await showTransportConfirmDialog(
      context,
      title: l.t('Maliza Safari?', 'End Trip?'),
      message: l.t(
        'Una uhakika unataka kumaliza safari${routeName.isNotEmpty ? ' ($routeName)' : ''}?',
        'Are you sure you want to complete this trip${routeName.isNotEmpty ? ' ($routeName)' : ''}?',
      ),
      confirmLabel: l.t('Maliza Safari', 'End Trip'),
    );
    if (!confirmed || !mounted) return;

    setState(() => _endingTrip = true);
    try {
      final api = context.read<TransportApi>();
      final res = await api.completeTrip(tripId);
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
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'students_still_on_bus' || e.statusCode == 422) {
        final forceComplete = await showTransportConfirmDialog(
          context,
          title: l.t('Wanafunzi Bado Wamo Basini', 'Students Still on Bus'),
          message: e.message,
          cancelLabel: l.t('Rudi', 'Go Back'),
          confirmLabel: l.t('Maliza Hivyo', 'Force Complete'),
        );
        if (forceComplete && mounted) {
          try {
            final res2 = await context.read<TransportApi>().completeTrip(
              tripId,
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
          } catch (e2) {
            if (!mounted) return;
            showAppToast(context, friendlyError(e2), error: true);
          }
        }
      } else {
        showAppToast(context, friendlyError(e), error: true);
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _endingTrip = false);
    }
  }

  /// Finds the nearest pickup stop to [point] and returns `(stop, distanceMeters)`.
  (_PickupStop, double)? _nearestStop(LatLng? point) {
    if (point == null || _stops.isEmpty) return null;
    const dist = Distance();
    _PickupStop? best;
    double bestMeters = double.infinity;
    for (final st in _stops) {
      final d = dist.as(LengthUnit.Meter, point, st.point);
      if (d < bestMeters) {
        bestMeters = d;
        best = st;
      }
    }
    return best == null ? null : (best, bestMeters);
  }

  String _stopDuration(DateTime? since) {
    if (since == null) return '';
    final secs = DateTime.now().difference(since).inSeconds;
    if (secs < 60) return '${secs}s';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    if (mins < 60) return '${mins}m ${rem}s';
    return '${mins ~/ 60}h ${mins % 60}m';
  }

  String _placeSummary(LatLng? pt, bool isMoving, LocaleProvider l) {
    final nearest = _nearestStop(pt);
    if (nearest != null) {
      final stop = nearest.$1;
      final meters = nearest.$2;
      if (meters <= 180) {
        return isMoving
            ? '${l.t('Inapita', 'Passing')} ${stop.name}'
            : '${l.t('Imesimama', 'Stopped at')} ${stop.name}';
      }
      if (meters <= 1500) {
        final distLabel = meters >= 1000
            ? '${(meters / 1000).toStringAsFixed(1)}km'
            : '${meters.round()}m';
        return isMoving
            ? '${l.t('Karibu na', 'Near')} ${stop.name} ($distLabel)'
            : '${l.t('Imesimama karibu na', 'Stopped near')} ${stop.name} ($distLabel)';
      }
    }
    if (pt != null) {
      return isMoving
          ? l.t('Iko safarini', 'On route')
          : l.t('Imesimama', 'Parked / waiting');
    }
    return isMoving
        ? l.t('Iko safarini', 'Moving')
        : l.t('Imesimama', 'Stopped');
  }

  void _centerOnActiveBus(TransportTrackerService tracker) {
    final pt = tracker.currentPoint;
    if (pt != null) {
      try {
        _mapCtrl.move(pt, 16.5);
      } catch (_) {}
      return;
    }
    for (final v in _locations) {
      final vid = transportInt(
        v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id'],
      );
      final coords = _extractCoords(v);
      if (coords != null &&
          (tracker.activeVehicleId == null || vid == tracker.activeVehicleId)) {
        try {
          _mapCtrl.move(LatLng(coords.$1, coords.$2), 16.0);
        } catch (_) {}
        return;
      }
    }
    for (final v in _locations) {
      final coords = _extractCoords(v);
      if (coords != null) {
        try {
          _mapCtrl.move(LatLng(coords.$1, coords.$2), 15.5);
        } catch (_) {}
        return;
      }
    }
  }

  Future<void> _pickVehicle() async {
    final l = context.read<LocaleProvider>();
    final tracker = context.read<TransportTrackerService>();
    final list = tracker.vehicles.isNotEmpty ? tracker.vehicles : _locations;
    if (list.isEmpty) return;

    final p = await showAppPickerSheet(
      context: context,
      title: l.t('Chagua Basi la Kufuatilia', 'Select Active Bus'),
      options: [
        for (final v in list)
          AppPickerOption(
            id: '${transportInt(v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id']) ?? ''}',
            label: vehicleLabel(v),
            subtitle: s(v['route_name'] ?? v['driver_name']),
            icon: Icons.directions_bus_rounded,
          ),
      ],
    );
    if (p == null || !mounted) return;
    final id = int.tryParse(p.id);
    if (id == null) return;
    await tracker.selectVehicle(id, p.label);
    _centerOnActiveBus(tracker);
  }

  String _agoLabel(DateTime? t, LocaleProvider l) {
    if (t == null) return l.t('Inaunganisha…', 'Connecting…');
    final secs = DateTime.now().difference(t).inSeconds;
    if (secs < 3) return l.t('sasa hivi', 'just now');
    if (secs < 60) return '${secs}s ${l.t('iliyopita', 'ago')}';
    return '${secs ~/ 60}m ${l.t('iliyopita', 'ago')}';
  }

  String _compassFromHeading(double? heading) {
    if (heading == null || heading < 0) return '—';
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return dirs[((heading + 22.5) % 360) ~/ 45];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final tracker = context.watch<TransportTrackerService>();

    if (_followBus &&
        tracker.currentPoint != null &&
        tracker.currentPoint != _lastFollowedPoint) {
      _lastFollowedPoint = tracker.currentPoint;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapCtrl.move(
            tracker.currentPoint!,
            math.max(_mapCtrl.camera.zoom, 16.5),
          );
        } catch (_) {}
      });
    }

    final activeMoving = tracker.isMoving;
    final activePlace = _placeSummary(tracker.currentPoint, activeMoving, l);
    final activeStopDur = activeMoving
        ? ''
        : _stopDuration(tracker.stoppedSince);

    // Pickup stop pins on the map
    final stopMarkers = <Marker>[
      for (final st in _stops)
        Marker(
          point: st.point,
          width: 110,
          height: 50,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: transportBlue.withValues(alpha: 0.4),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  st.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: transportBlue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ],
          ),
        ),
    ];

    final otherBusMarkers = <Marker>[];
    Marker? activeBusMarker;

    for (final v in _locations) {
      final coords = _extractCoords(v);
      final vid = transportInt(
        v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id'],
      );
      final isActive =
          tracker.activeVehicleId != null && vid == tracker.activeVehicleId;

      LatLng? point;
      if (isActive && tracker.currentPoint != null) {
        point = tracker.currentPoint;
      } else if (coords != null) {
        point = LatLng(coords.$1, coords.$2);
      }
      if (point == null) continue;

      // Avoid stacking inactive buses directly on top of the active bus
      if (!isActive && tracker.currentPoint != null) {
        final d = const Distance().as(
          LengthUnit.Meter,
          tracker.currentPoint!,
          point,
        );
        if (d < 12) continue;
      }

      final label = vehicleLabel(v);
      final speed = isActive
          ? tracker.speedKmh
          : (transportDouble(
                  v['speed_kmh'] ?? asMap(v['latest_location'])['speed_kmh'],
                ) ??
                0.0);
      final heading = isActive
          ? tracker.heading
          : transportDouble(
              v['heading'] ?? asMap(v['latest_location'])['heading'],
            );
      final isMoving = isActive ? tracker.isMoving : speed >= 1.2;
      final placeText = _placeSummary(point, isMoving, l);
      final updated = isActive
          ? _agoLabel(tracker.lastSentAt, l)
          : s(
              v['recorded_at'] ??
                  v['updated_at'] ??
                  asMap(v['latest_location'])['recorded_at'],
            );

      final facingRight = heading != null && heading > 0 && heading < 180;

      final marker = Marker(
        point: point,
        width: isActive ? 150 : 120,
        height: isActive ? 116 : 86,
        child: _SchoolBusMapMarker(
          label: label,
          isMoving: isMoving,
          isActive: isActive,
          facingRight: facingRight,
          headingDeg: heading,
          animation: _animCtrl,
          onTap: () => showTransportDetailSheet(
            context,
            sheetTitle: l.t('Hali ya Basi', 'Live School Bus'),
            heading: label,
            rows: [
              (
                l.t('Hali ya Mwendo', 'Motion'),
                isMoving
                    ? '${l.t('Inaenda', 'Moving')} (${speed.toStringAsFixed(1)} km/h)'
                    : l.t('Imesimama', 'Stopped'),
                isMoving ? transportGreen : transportOrange,
              ),
              (l.t('Mahali', 'Location'), placeText, null),
              if (!isMoving && isActive && activeStopDur.isNotEmpty)
                (
                  l.t('Muda wa Kusimama', 'Stopped for'),
                  activeStopDur,
                  transportOrange,
                ),
              (l.t('Mwelekeo', 'Heading'), _compassFromHeading(heading), null),
              (l.t('Imesasishwa', 'Updated'), updated, null),
            ],
          ),
        ),
      );

      if (isActive) {
        activeBusMarker = marker;
      } else {
        otherBusMarkers.add(marker);
      }
    }

    if (activeBusMarker == null && tracker.currentPoint != null) {
      final pt = tracker.currentPoint!;
      final facingRight =
          tracker.heading != null &&
          tracker.heading! > 0 &&
          tracker.heading! < 180;
      activeBusMarker = Marker(
        point: pt,
        width: 150,
        height: 116,
        child: _SchoolBusMapMarker(
          label:
              tracker.activeVehicleName ?? l.t('Basi la Shule', 'School Bus'),
          isMoving: activeMoving,
          isActive: true,
          facingRight: facingRight,
          headingDeg: tracker.heading,
          animation: _animCtrl,
          onTap: () {},
        ),
      );
    }

    // Active bus is ALWAYS rendered last so it stays cleanly on top
    final busMarkers = <Marker>[...otherBusMarkers, ?activeBusMarker];

    final polylines = <Polyline>[
      if (tracker.trail.length >= 2) ...[
        Polyline(
          points: tracker.trail,
          strokeWidth: 9,
          color: transportBlue.withValues(alpha: 0.25),
        ),
        Polyline(points: tracker.trail, strokeWidth: 4.5, color: transportBlue),
      ],
    ];

    final mapWidget = FlutterMap(
      mapController: _mapCtrl,
      options: MapOptions(
        initialCenter: tracker.currentPoint ?? _defaultCenter,
        initialZoom: 16.5,
        onPositionChanged: (_, hasGesture) {
          if (hasGesture && _followBus) {
            setState(() => _followBus = false);
          }
        },
      ),
      children: [
        if (_satellite)
          TileLayer(
            urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.shulexpert.mobile',
          )
        else
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.shulexpert.mobile',
          ),
        if (_satellite)
          TileLayer(
            urlTemplate: 'https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.shulexpert.mobile',
          ),
        if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
        if (stopMarkers.isNotEmpty) MarkerLayer(markers: stopMarkers),
        MarkerLayer(markers: busMarkers),
      ],
    );

    final hasGpsError =
        (tracker.error != null && !tracker.isStarted) ||
        tracker.reducedAccuracy;
    final gpsWarningText = tracker.reducedAccuracy
        ? l.t(
            'Washa "Precise Location" ili basi litembee live',
            'Enable "Precise Location" for real-time bus movement',
          )
        : (tracker.error ?? '');
    final tripStarted = tracker.hasActiveTrip;
    final motionColor = hasGpsError
        ? transportRed
        : (!tripStarted
              ? transportBlue
              : (activeMoving ? transportGreen : transportOrange));

    return AppScreenScaffold(
      title: l.t('Ufuatiliaji wa Basi', 'Live Vehicle Tracking'),
      subtitle: tracker.activeVehicleName,
      actions: [
        IconButton(
          tooltip: tracker.stopAlarmMuted
              ? l.t('Washa Kengele', 'Unmute Stop Alarm')
              : l.t('Zima Kengele kwa Muda', 'Mute Stop Alarm'),
          onPressed: tracker.toggleStopAlarmMute,
          icon: Icon(
            tracker.stopAlarmMuted
                ? Icons.notifications_off_rounded
                : (tracker.stopAlarmRinging
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded),
            color: tracker.stopAlarmRinging
                ? const Color(0xFFFDE047)
                : Colors.white,
          ),
        ),
        IconButton(
          tooltip: l.t('Badilisha Basi', 'Switch Bus'),
          onPressed: _pickVehicle,
          icon: const Icon(Icons.directions_bus_rounded, color: Colors.white),
        ),
        IconButton(
          tooltip: l.t('Onyesha upya', 'Refresh'),
          onPressed: () {
            _load();
            tracker.pushNow();
          },
          icon: const Icon(Icons.refresh_rounded, color: Colors.white),
        ),
      ],
      body: Stack(
        children: [
          Positioned.fill(
            child: ClipRect(
              child: TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                tween: Tween<double>(end: _is3d ? 1.0 : 0.0),
                builder: (_, t, child) {
                  final matrix = Matrix4.identity()
                    ..setEntry(3, 2, 0.0011 * t)
                    ..rotateX(-0.40 * t);
                  return Transform.scale(
                    scale: 1.0 + (0.20 * t),
                    alignment: Alignment.center,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: matrix,
                      child: child,
                    ),
                  );
                },
                child: mapWidget,
              ),
            ),
          ),

          if (_is3d)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 52,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.22),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

          if (_loading)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                color: AppColors.primary,
                minHeight: 3,
              ),
            ),

          // Top Always-On Management Broadcast + Motion HUD
          Positioned(
            top: 12,
            left: 14,
            right: 70,
            child: _ManagementLiveHud(
              tracker: tracker,
              isMoving: activeMoving,
              placeText: activePlace,
              stopDuration: activeStopDur,
              animation: _animCtrl,
              ago: _agoLabel(tracker.lastSentAt, l),
              compass: _compassFromHeading(tracker.heading),
              l: l,
            ),
          ),

          // Right floating interactive map controls
          Positioned(
            top: 12,
            right: 12,
            child: Column(
              children: [
                _MapControlBtn(
                  label: _is3d ? '3D' : '2D',
                  active: _is3d,
                  onTap: () => setState(() => _is3d = !_is3d),
                ),
                const SizedBox(height: 8),
                _MapControlBtn(
                  icon: _satellite
                      ? Icons.map_rounded
                      : Icons.satellite_alt_rounded,
                  active: _satellite,
                  onTap: () => setState(() => _satellite = !_satellite),
                ),
                const SizedBox(height: 8),
                _MapControlBtn(
                  icon: _followBus
                      ? Icons.gps_fixed_rounded
                      : Icons.gps_not_fixed_rounded,
                  active: _followBus,
                  onTap: () {
                    setState(() => _followBus = !_followBus);
                    if (_followBus) _centerOnActiveBus(tracker);
                  },
                ),
              ],
            ),
          ),

          // Bottom Always-On Live Telemetry Card (NO Stop button!)
          Positioned(
            left: 14,
            right: 14,
            bottom: 14 + MediaQuery.paddingOf(context).bottom,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: palette.border, width: 0.8),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2A000000),
                    blurRadius: 14,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _BusAvatarPulse(
                        active: !hasGpsError,
                        color: motionColor,
                        animation: _animCtrl,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tracker.activeVehicleName ??
                                        l.t('Basi la Shule', 'School Bus'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: palette.text,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: motionColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    hasGpsError
                                        ? l.t('GPS ZIMA', 'GPS OFF')
                                        : !tripStarted
                                        ? l.t('INASUBIRI', 'TRIP AWAITING')
                                        : activeMoving
                                        ? l.t('INAENDA', 'MOVING')
                                        : l.t('IMESIMAMA', 'STOPPED'),
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: motionColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasGpsError
                                  ? gpsWarningText
                                  : (!tripStarted
                                        ? l.t(
                                            'Safari bado haijaanza',
                                            'Trip not started yet',
                                          )
                                        : (activeStopDur.isNotEmpty
                                              ? '$activePlace · $activeStopDur'
                                              : activePlace)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 11.8,
                                fontWeight: FontWeight.w700,
                                color: hasGpsError
                                    ? transportRed
                                    : palette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.chip,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        _TelemetryCell(
                          label: l.t('Kasi', 'Speed'),
                          value: '${tracker.speedKmh.toStringAsFixed(0)} km/h',
                          color: activeMoving
                              ? transportGreen
                              : transportOrange,
                        ),
                        _TelemetryDivider(color: palette.border),
                        _TelemetryCell(
                          label: l.t('Zilizotumwa', 'Broadcasts'),
                          value: '#${tracker.sentCount}',
                          color: transportBlue,
                        ),
                        _TelemetryDivider(color: palette.border),
                        _TelemetryCell(
                          label: l.t('Magari', 'Buses'),
                          value: '${busMarkers.length}',
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            onPressed: _pickVehicle,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(
                                color: AppColors.primary,
                                width: 1.2,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 0,
                              ),
                              minimumSize: const Size(0, 44),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.swap_horiz_rounded, size: 18),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    l.t('Badili Basi', 'Switch Bus'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: FilledButton(
                            onPressed: () async {
                              if (tracker.reducedAccuracy) {
                                await Geolocator.openAppSettings();
                              } else if (hasGpsError) {
                                await Geolocator.openLocationSettings();
                                if (mounted) await tracker.ensureStarted();
                              } else {
                                setState(() => _followBus = true);
                                await tracker.pushNow();
                                _centerOnActiveBus(tracker);
                              }
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: hasGpsError
                                  ? transportOrange
                                  : transportGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 0,
                              ),
                              minimumSize: const Size(0, 44),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (tracker.pushing)
                                  const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                else
                                  Icon(
                                    hasGpsError
                                        ? Icons.location_on_rounded
                                        : Icons.sensors_rounded,
                                    size: 18,
                                  ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    hasGpsError
                                        ? l.t('Washa GPS', 'Enable GPS')
                                        : tracker.pushing
                                        ? l.t('Inatuma…', 'Syncing…')
                                        : l.t('Tuma Sasa', 'Sync Now'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_activeTripFor(tracker) case final activeTrip?) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: FilledButton.icon(
                        onPressed: _endingTrip
                            ? null
                            : () => _endActiveTrip(activeTrip),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: _endingTrip
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.flag_rounded, size: 18),
                        label: Text(
                          () {
                            final rName = s(
                              activeTrip['route_name'] ??
                                  asMap(activeTrip['route'])['name'],
                            );
                            return rName.isNotEmpty
                                ? '${l.t('Maliza Safari', 'End Trip')} · $rName'
                                : l.t('Maliza Safari', 'End Trip');
                          }(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean, prominent animated school bus marker using `assets/images/school_bus.png`:
/// - Large, crisp yellow school bus right on the map
/// - Minimal single-line bus name tag (no cluttered "STOPPED" or coordinates)
/// - Lively driving bounce + green sonar when moving; steady parked bus when stopped
class _SchoolBusMapMarker extends StatelessWidget {
  final String label;
  final bool isMoving;
  final bool isActive;
  final bool facingRight;
  final double? headingDeg;
  final Animation<double> animation;
  final VoidCallback onTap;

  const _SchoolBusMapMarker({
    required this.label,
    required this.isMoving,
    required this.isActive,
    required this.facingRight,
    this.headingDeg,
    required this.animation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = isMoving ? transportGreen : transportOrange;

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isActive)
            AnimatedBuilder(
              animation: animation,
              builder: (_, _) {
                final v1 = animation.value;
                final v2 = (v1 + 0.5) % 1.0;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    _SonarRing(progress: v1, color: statusColor),
                    _SonarRing(progress: v2, color: statusColor),
                  ],
                );
              },
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Clean compact bus label pill (no coordinates or "STOPPED" clutter)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xE6111827),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: isMoving
                            ? const Color(0xFF4ADE80)
                            : const Color(0xFFFBBF24),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(
                  facingRight ? -1.0 : 1.0,
                  1.0,
                  1.0,
                ),
                child: Image.asset(
                  'assets/images/school_bus.png',
                  width: isActive ? 92 : 68,
                  height: isActive ? 58 : 44,
                  fit: BoxFit.contain,
                ),
              ),
              Container(
                width: isActive ? 58 : 42,
                height: 6,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SonarRing extends StatelessWidget {
  final double progress;
  final Color color;

  const _SonarRing({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    final size = 48 + (progress * 88);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: opacity * 0.22),
        border: Border.all(
          color: color.withValues(alpha: opacity * 0.78),
          width: 2,
        ),
      ),
    );
  }
}

class _BusAvatarPulse extends StatelessWidget {
  final bool active;
  final Color color;
  final Animation<double> animation;

  const _BusAvatarPulse({
    required this.active,
    required this.color,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 50,
      height: 50,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (active)
            AnimatedBuilder(
              animation: animation,
              builder: (_, _) {
                final s = 34 + (animation.value * 16);
                final a = (1.0 - animation.value) * 0.4;
                return Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: a),
                  ),
                );
              },
            ),
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Image.asset(
              'assets/images/school_bus.png',
              fit: BoxFit.contain,
            ),
          ),
        ],
      ),
    );
  }
}

class _ManagementLiveHud extends StatelessWidget {
  final TransportTrackerService tracker;
  final bool isMoving;
  final String placeText;
  final String stopDuration;
  final Animation<double> animation;
  final String ago;
  final String compass;
  final LocaleProvider l;

  const _ManagementLiveHud({
    required this.tracker,
    required this.isMoving,
    required this.placeText,
    required this.stopDuration,
    required this.animation,
    required this.ago,
    required this.compass,
    required this.l,
  });

  @override
  Widget build(BuildContext context) {
    final tripStarted = tracker.hasActiveTrip;
    final accent = !tripStarted
        ? const Color(0xFF38BDF8)
        : tracker.pushing
        ? const Color(0xFF38BDF8)
        : (isMoving ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24));

    final headline = !tripStarted
        ? l.t('SAFARI INASUBIRI', 'TRIP AWAITING')
        : isMoving
        ? '${l.t('BASI LINAENDA', 'BUS MOVING')} · ${tracker.speedKmh.toStringAsFixed(0)} km/h${compass != '—' ? ' · $compass' : ''}'
        : '${l.t('BASI LIMESIMAMA', 'BUS STOPPED')}${stopDuration.isNotEmpty ? ' · $stopDuration' : ''}';

    final sub = [placeText, 'LIVE', ago].where((e) => e.isNotEmpty).join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xEB111827),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: animation,
            builder: (_, _) {
              final glow =
                  0.45 + 0.55 * math.sin(animation.value * math.pi * 2).abs();
              return Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: glow),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: glow * 0.8),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 10.2,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemetryCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _TelemetryCell({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemetryDivider extends StatelessWidget {
  final Color color;
  const _TelemetryDivider({required this.color});

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 26, color: color);
}

class _MapControlBtn extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  const _MapControlBtn({
    this.label,
    this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active ? AppColors.primary : palette.card,
      elevation: 4,
      shadowColor: const Color(0x33000000),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: label != null
                ? Text(
                    label!,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: active ? Colors.white : palette.text,
                    ),
                  )
                : Icon(
                    icon,
                    size: 20,
                    color: active ? Colors.white : palette.text,
                  ),
          ),
        ),
      ),
    );
  }
}
