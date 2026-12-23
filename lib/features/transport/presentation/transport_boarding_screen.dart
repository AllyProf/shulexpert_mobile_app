import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/transport_api.dart';
import 'transport_widgets.dart';

/// Boarding Screen with:
/// 1. **On Bus Now** (`GET /api/v1/transport/boarding/on-bus`) — students
///    currently on board grouped by vehicle.
/// 2. **Records** (`GET /api/v1/transport/boarding`) — full boarding &
///    alighting log records with date, vehicle, route, event_type, and search.
class TransportBoardingScreen extends StatefulWidget {
  const TransportBoardingScreen({super.key});

  @override
  State<TransportBoardingScreen> createState() =>
      _TransportBoardingScreenState();
}

class _TransportBoardingScreenState extends State<TransportBoardingScreen> {
  /// 0 = On Bus Now, 1 = Records
  int _tab = 0;
  bool _loading = true;
  String? _error;

  String _date = transportTodayIso();
  /// '' = All, 'board', 'alight' (Records tab)
  String _eventType = '';
  int? _vehicleId;
  String? _vehicleName;
  int? _routeId;
  String? _routeName;
  bool _showSearch = false;
  final _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _vehicles = const [];
  List<Map<String, dynamic>> _routes = const [];
  List<Map<String, dynamic>> _onBusGroups = const [];
  int _onBusStudentCount = 0;
  List<Map<String, dynamic>> _logs = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static String _studentNameOf(Map<String, dynamic> row) {
    final nested = asMap(row['student']);
    final direct = s(
      nested['name'] ??
          nested['full_name'] ??
          row['student_name'] ??
          row['student_full_name'] ??
          row['full_name'] ??
          row['name'],
    );
    if (direct.isNotEmpty) return direct;
    final parts = [
      s(nested['first_name'] ?? row['first_name']),
      s(nested['middle_name'] ?? row['middle_name']),
      s(nested['last_name'] ?? row['last_name']),
    ].where((p) => p.isNotEmpty).toList();
    return parts.join(' ');
  }

  static String _admissionOf(Map<String, dynamic> row) {
    final nested = asMap(row['student']);
    return s(nested['admission_number'] ?? row['admission_number']);
  }

  static String _routeOf(Map<String, dynamic> row, [String fallback = '']) {
    final r = s(row['route_name'] ?? asMap(row['route'])['name']);
    return r.isNotEmpty ? r : fallback;
  }

  static String _vehicleOf(Map<String, dynamic> row, [String fallback = '']) {
    final v = asMap(row['vehicle']);
    final label = s(
      row['vehicle_label'] ??
          v['label'] ??
          row['vehicle_name'] ??
          v['name'] ??
          row['plate_number'] ??
          v['plate_number'],
    );
    return label.isNotEmpty ? label : fallback;
  }

  static String _timeOf(Map<String, dynamic> row) {
    return s(
      row['logged_at_display'] ??
          row['boarded_at_display'] ??
          row['boarded_at'] ??
          row['logged_at'] ??
          row['created_at'] ??
          row['time'],
    );
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft) setState(() => _loading = true);
    try {
      final api = context.read<TransportApi>();
      final eventParam = _eventType.isEmpty ? null : _eventType;
      final qParam = _searchCtrl.text.trim().isEmpty
          ? null
          : _searchCtrl.text.trim();

      final results = await Future.wait([
        api.onBus(
          date: _date,
          vehicleId: _vehicleId,
          routeId: _routeId,
        ),
        api.boardingLogs(
          date: _date,
          eventType: eventParam,
          vehicleId: _vehicleId,
          routeId: _routeId,
          q: qParam,
        ),
        if (_vehicles.isEmpty) api.vehicles(),
        if (_routes.isEmpty) api.dashboard(),
      ]);
      if (!mounted) return;

      final onBusData = asMap(results[0]['data'] ?? results[0]);
      final logsData = asMap(results[1]['data'] ?? results[1]);

      var vehicles = _vehicles;
      var routes = _routes;
      var idx = 2;
      if (_vehicles.isEmpty && results.length > idx) {
        final vd = asMap(results[idx]['data'] ?? results[idx]);
        vehicles = asMaps(vd['vehicles'] ?? vd['items'] ?? results[idx]['data']);
        idx += 1;
      }
      if (_routes.isEmpty && results.length > idx) {
        final dd = asMap(results[idx]['data'] ?? results[idx]);
        routes = asMaps(dd['routes']);
      }

      final rawOnBus = asMaps(
        onBusData['on_bus'] ??
            onBusData['students'] ??
            onBusData['items'] ??
            results[0]['data'],
      );
      final summaryOnBus = transportInt(asMap(onBusData['summary'])['on_bus']);
      var counted = 0;
      for (final g in rawOnBus) {
        final kids = asMaps(g['students']);
        if (kids.isNotEmpty) {
          counted += kids.length;
        } else {
          counted += transportInt(g['count']) ?? 1;
        }
      }

      setState(() {
        _onBusGroups = rawOnBus;
        _onBusStudentCount = summaryOnBus ?? counted;
        _logs = asMaps(
          logsData['logs'] ??
              logsData['records'] ??
              logsData['boardings'] ??
              logsData['items'] ??
              results[1]['data'],
        );
        _vehicles = vehicles;
        _routes = routes;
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

  Future<void> _pickVehicle() async {
    final l = context.read<LocaleProvider>();
    if (_vehicles.isEmpty) return;
    final p = await showAppPickerSheet(
      context: context,
      title: l.t('Chuja kwa Gari', 'Filter by Vehicle'),
      options: [
        AppPickerOption(id: '', label: l.t('Magari Yote', 'All Vehicles')),
        for (final v in _vehicles)
          AppPickerOption(
            id: '${transportInt(v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id']) ?? ''}',
            label: vehicleLabel(v),
            icon: Icons.directions_bus_rounded,
          ),
      ],
    );
    if (p == null || !mounted) return;
    setState(() {
      _vehicleId = p.id.isEmpty ? null : int.tryParse(p.id);
      _vehicleName = p.id.isEmpty ? null : p.label;
    });
    await _load(soft: true);
  }

  Future<void> _pickRoute() async {
    final l = context.read<LocaleProvider>();
    if (_routes.isEmpty) return;
    final p = await showAppPickerSheet(
      context: context,
      title: l.t('Chuja kwa Njia', 'Filter by Route'),
      options: [
        AppPickerOption(id: '', label: l.t('Njia Zote', 'All Routes')),
        for (final r in _routes)
          AppPickerOption(
            id: '${transportInt(r['routeID'] ?? r['id']) ?? ''}',
            label: routeLabel(r),
            icon: Icons.alt_route_rounded,
          ),
      ],
    );
    if (p == null || !mounted) return;
    setState(() {
      _routeId = p.id.isEmpty ? null : int.tryParse(p.id);
      _routeName = p.id.isEmpty ? null : p.label;
    });
    await _load(soft: true);
  }

  void _openLogDetail(
    Map<String, dynamic> row, {
    String fallbackVehicle = '',
    String fallbackRoute = '',
  }) {
    final l = context.read<LocaleProvider>();
    final name = _studentNameOf(row);
    final adm = _admissionOf(row);
    final event = s(
      row['event_type'] ?? row['status'] ?? (_tab == 0 ? 'On Bus' : ''),
    );
    final direction = s(row['direction']);
    final vehicle = _vehicleOf(row, fallbackVehicle);
    final route = _routeOf(row, fallbackRoute);
    final passCode = s(row['pass_code']);
    final passStatus = s(row['pass_status']);
    final paymentStatus = s(row['payment_status']);
    final source = s(row['source']);
    final notes = s(row['notes']);
    final time = _timeOf(row);

    showTransportDetailSheet(
      context,
      sheetTitle: l.t('Maelezo ya Kupanda', 'Boarding Details'),
      heading: name.isEmpty ? '—' : name,
      rows: [
        (l.t('Namba ya Usajili', 'Admission No'), adm, null),
        (l.t('Kitendo', 'Event'), event, transportStatusColor(event)),
        (l.t('Mwelekeo', 'Direction'), direction.replaceAll('_', ' '), null),
        (l.t('Gari', 'Vehicle'), vehicle, null),
        (l.t('Njia', 'Route'), route, null),
        (l.t('Msimbo wa Pass', 'Pass Code'), passCode, transportBlue),
        (
          l.t('Hali ya Pass', 'Pass Status'),
          passStatus,
          transportStatusColor(passStatus),
        ),
        (
          l.t('Malipo', 'Payment'),
          paymentStatus,
          transportStatusColor(paymentStatus),
        ),
        (l.t('Chanzo', 'Source'), source.toUpperCase(), null),
        (l.t('Muda', 'Time'), time, null),
        (l.t('Maelezo', 'Notes'), notes, null),
      ],
    );
  }

  Widget _buildOnBusBody(LocaleProvider l, AppPalette palette) {
    if (_onBusGroups.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _load(soft: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
          children: [
            AppEmptyState(
              title: l.t(
                'Hakuna mwanafunzi ndani ya basi',
                'No students on bus right now',
              ),
            ),
          ],
        ),
      );
    }

    // Handle both grouped-by-vehicle responses and flat student rows.
    final isGrouped = _onBusGroups.any((g) => g['students'] is List);
    if (!isGrouped) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _load(soft: true),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          itemCount: _onBusGroups.length,
          itemBuilder: (_, i) => _buildStudentCard(_onBusGroups[i], l),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => _load(soft: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          for (final group in _onBusGroups) ...[
            _VehicleGroupHeader(
              vehicle: s(group['vehicle_label'] ?? group['vehicle_name']),
              route: s(group['route_name']),
              count: transportInt(group['count']) ?? asMaps(group['students']).length,
              capacity: transportInt(group['capacity']),
              journeyLabel: s(group['journey_label']),
            ),
            const SizedBox(height: 8),
            for (final st in asMaps(group['students']))
              _buildStudentCard(
                st,
                l,
                fallbackVehicle: s(group['vehicle_label'] ?? group['vehicle_name']),
                fallbackRoute: s(group['route_name']),
              ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildStudentCard(
    Map<String, dynamic> r,
    LocaleProvider l, {
    String fallbackVehicle = '',
    String fallbackRoute = '',
  }) {
    final name = _studentNameOf(r);
    final adm = _admissionOf(r);
    final event = s(
      r['event_type'] ?? r['status'] ?? (_tab == 0 ? 'On Bus' : ''),
    );
    final route = _routeOf(r, fallbackRoute);
    final vehicle = _vehicleOf(r, fallbackVehicle);
    final pass = s(r['pass_code']);
    final time = _timeOf(r);
    final tone = transportStatusColor(event);
    final sub = [
      if (adm.isNotEmpty) adm,
      if (route.isNotEmpty) route,
      if (vehicle.isNotEmpty && _tab == 1) vehicle,
      if (pass.isNotEmpty) pass,
      if (time.isNotEmpty) time,
    ].join(' · ');

    return TransportListCard(
      leadingIcon: _tab == 0
          ? Icons.directions_bus_rounded
          : Icons.qr_code_scanner_rounded,
      leadingColor: AppColors.primary,
      title: name.isEmpty ? (pass.isNotEmpty ? pass : '—') : name,
      subtitle: sub,
      statusText: event.isEmpty ? l.t('Amerekodiwa', 'Recorded') : event,
      statusColor: tone,
      statusIcon: transportStatusIcon(event),
      onTap: () => _openLogDetail(
        r,
        fallbackVehicle: fallbackVehicle,
        fallbackRoute: fallbackRoute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    final tabs = [
      (0, '${l.t('Ndani ya Basi', 'On Bus Now')} ($_onBusStudentCount)'),
      (1, '${l.t('Kumbukumbu', 'Records')} (${_logs.length})'),
    ];
    final isEmptyCurrent = _tab == 0 ? _onBusGroups.isEmpty : _logs.isEmpty;

    return AppScreenScaffold(
      title: l.t('Kupanda Basi', 'Boarding'),
      subtitle: [
        _date,
        if (_vehicleName != null && _vehicleName!.isNotEmpty) _vehicleName!,
        if (_routeName != null && _routeName!.isNotEmpty) _routeName!,
      ].join(' · '),
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: () {
            setState(() {
              _showSearch = !_showSearch;
              if (!_showSearch) {
                _searchCtrl.clear();
                _load(soft: true);
              }
            });
          },
          icon: Icon(
            _showSearch ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        IconButton(
          tooltip: l.t('Tarehe', 'Date'),
          onPressed: _pickDate,
          icon: const Icon(
            Icons.calendar_today_rounded,
            color: Colors.white,
            size: 19,
          ),
        ),
        if (_vehicles.isNotEmpty)
          IconButton(
            tooltip: l.t('Gari', 'Vehicle'),
            onPressed: _pickVehicle,
            icon: const Icon(Icons.directions_bus_rounded, color: Colors.white),
          ),
        if (_routes.isNotEmpty)
          IconButton(
            tooltip: l.t('Njia', 'Route'),
            onPressed: _pickRoute,
            icon: const Icon(Icons.alt_route_rounded, color: Colors.white),
          ),
      ],
      body: ColoredBox(
        color: palette.page,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: palette.chip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    for (final t in tabs)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _tab = t.$1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _tab == t.$1
                                  ? palette.card
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _tab == t.$1
                                  ? const [
                                      BoxShadow(
                                        color: Color(0x14000000),
                                        blurRadius: 3,
                                        offset: Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              t.$2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: _tab == t.$1
                                    ? AppColors.primary
                                    : palette.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_tab == 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    _FilterPill(
                      label: l.t('Waliopanda', 'Board'),
                      selected: _eventType == 'board',
                      onTap: () {
                        setState(
                          () => _eventType =
                              _eventType == 'board' ? '' : 'board',
                        );
                        _load(soft: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: l.t('Walioshuka', 'Alight'),
                      selected: _eventType == 'alight',
                      onTap: () {
                        setState(
                          () => _eventType =
                              _eventType == 'alight' ? '' : 'alight',
                        );
                        _load(soft: true);
                      },
                    ),
                  ],
                ),
              ),
            if (_showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(soft: true),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 14,
                    color: palette.text,
                  ),
                  decoration: InputDecoration(
                    hintText: l.t(
                      'Tafuta jina, usajili au pass…',
                      'Search name, admission or pass…',
                    ),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: IconButton(
                      onPressed: () => _load(soft: true),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                    ),
                    filled: true,
                    fillColor: palette.card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: _loading && isEmptyCurrent
                  ? const SkeletonList()
                  : _error != null && isEmptyCurrent
                  ? AppEmptyState(
                      title: _error!,
                      actionLabel: l.t('Jaribu tena', 'Try again'),
                      onAction: _load,
                    )
                  : _tab == 0
                  ? _buildOnBusBody(l, palette)
                  : _logs.isEmpty
                  ? RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
                        children: [
                          AppEmptyState(
                            title: l.t(
                              'Hakuna kumbukumbu bado',
                              'No boarding records',
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: _logs.length,
                        itemBuilder: (_, i) => _buildStudentCard(_logs[i], l),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleGroupHeader extends StatelessWidget {
  final String vehicle;
  final String route;
  final int count;
  final int? capacity;
  final String journeyLabel;

  const _VehicleGroupHeader({
    required this.vehicle,
    required this.route,
    required this.count,
    this.capacity,
    required this.journeyLabel,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final capText = capacity != null ? '$count / $capacity' : '$count';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.2),
          width: 0.9,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.directions_bus_rounded,
            size: 19,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle.isEmpty ? 'Bus' : vehicle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                  ),
                ),
                if (route.isNotEmpty || journeyLabel.isNotEmpty)
                  Text(
                    [
                      if (route.isNotEmpty) route,
                      if (journeyLabel.isNotEmpty) journeyLabel,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: palette.muted,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              capText,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: selected ? AppColors.primary : palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: selected ? AppColors.primary : palette.border,
          width: 0.9,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : palette.text,
            ),
          ),
        ),
      ),
    );
  }
}
