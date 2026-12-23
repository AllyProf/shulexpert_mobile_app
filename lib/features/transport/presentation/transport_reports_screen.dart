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

/// Transport Reports — `GET /transport/reports?date_from=&date_to=&route_id=`.
class TransportReportsScreen extends StatefulWidget {
  const TransportReportsScreen({super.key});

  @override
  State<TransportReportsScreen> createState() => _TransportReportsScreenState();
}

class _TransportReportsScreenState extends State<TransportReportsScreen> {
  String _dateFrom = _weekAgoIso();
  String _dateTo = transportTodayIso();
  int? _routeId;
  String? _routeName;

  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _routeBreakdown = const [];
  List<Map<String, dynamic>> _logs = const [];
  List<Map<String, dynamic>> _routes = const [];
  bool _loading = true;
  String? _error;

  static String _weekAgoIso() {
    final d = DateTime.now().subtract(const Duration(days: 6));
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft) setState(() => _loading = true);
    try {
      final api = context.read<TransportApi>();
      final res = await api.reports(
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        routeId: _routeId,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      var routes = asMaps(data['routes']);
      if (routes.isEmpty && _routes.isEmpty) {
        try {
          final dash = await api.dashboard();
          routes = asMaps(asMap(dash['data'] ?? dash)['routes']);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _summary = asMap(data['summary'] ?? data['stats']);
        _routeBreakdown = asMaps(
          data['route_breakdown'] ?? data['by_route'] ?? data['routes_summary'],
        );
        _logs = asMaps(data['logs'] ?? data['boardings'] ?? data['items']);
        if (routes.isNotEmpty) _routes = routes;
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

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    return AppScreenScaffold(
      title: l.t('Ripoti za Usafiri', 'Transport Reports'),
      subtitle: _routeName,
      actions: [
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
              child: Row(
                children: [
                  Expanded(
                    child: _DateChip(
                      label: l.t('Kuanzia', 'From'),
                      value: _dateFrom,
                      onTap: () async {
                        final d = await pickTransportDate(context, _dateFrom);
                        if (d != null && mounted) {
                          setState(() => _dateFrom = d);
                          _load(soft: true);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateChip(
                      label: l.t('Hadi', 'To'),
                      value: _dateTo,
                      onTap: () async {
                        final d = await pickTransportDate(context, _dateTo);
                        if (d != null && mounted) {
                          setState(() => _dateTo = d);
                          _load(soft: true);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading && _routeBreakdown.isEmpty && _logs.isEmpty
                  ? const SkeletonList()
                  : _error != null && _routeBreakdown.isEmpty && _logs.isEmpty
                  ? AppEmptyState(
                      title: _error!,
                      actionLabel: l.t('Jaribu tena', 'Try again'),
                      onAction: _load,
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                        children: [
                          if (_summary.isNotEmpty) ...[
                            _PastelReportStatsGrid(summary: _summary),
                            const SizedBox(height: 18),
                          ],
                          if (_routeBreakdown.isNotEmpty) ...[
                            Text(
                              l.t('Muhtasari kwa Njia', 'Route Breakdown'),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: palette.text,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final r in _routeBreakdown)
                              TransportListCard(
                                leadingIcon: Icons.alt_route_rounded,
                                leadingColor: transportBlue,
                                title: routeLabel(r),
                                subtitle: [
                                  if (r['students'] != null ||
                                      r['students_count'] != null)
                                    '${r['students'] ?? r['students_count']} ${l.t('wanafunzi', 'students')}',
                                  if (r['active_passes'] != null)
                                    '${r['active_passes']} ${l.t('kadi hai', 'active passes')}',
                                  if (r['boardings_count'] != null)
                                    '${r['boardings_count']} ${l.t('kupanda', 'boardings')}',
                                  if (r['trips_count'] != null)
                                    '${r['trips_count']} ${l.t('safari', 'trips')}',
                                ].join(' · '),
                                statusText: s(
                                  r['total_boardings'] ??
                                      r['boardings_count'] ??
                                      r['status'],
                                ),
                                statusColor: transportGreen,
                                statusIcon: Icons.bar_chart_rounded,
                                onTap: () => showTransportDetailSheet(
                                  context,
                                  sheetTitle: l.t('Ripoti ya Njia', 'Route Report'),
                                  heading: routeLabel(r),
                                  rows: [
                                    for (final e in r.entries)
                                      if ((e.value is num ||
                                              e.value is String) &&
                                          !e.key
                                              .toLowerCase()
                                              .contains('expected_fee'))
                                        (
                                          e.key.replaceAll('_', ' '),
                                          '${e.value}',
                                          null,
                                        ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 12),
                          ],
                          Text(
                            '${l.t('Kumbukumbu', 'Boarding Logs')} (${_logs.length})',
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_logs.isEmpty)
                            AppEmptyState(
                              title: l.t(
                                'Hakuna kumbukumbu katika kipindi hiki',
                                'No logs in this period',
                              ),
                            )
                          else
                            for (final log in _logs)
                              TransportListCard(
                                leadingIcon: Icons.directions_bus_outlined,
                                leadingColor: AppColors.primary,
                                title: s(
                                  log['student_name'] ??
                                      log['full_name'] ??
                                      log['name'],
                                ),
                                subtitle: [
                                  s(log['route_name']),
                                  s(
                                    log['boarded_at'] ??
                                        log['logged_at'] ??
                                        log['created_at'],
                                  ),
                                ].where((e) => e.isNotEmpty).join(' · '),
                                statusText: s(
                                  log['event_type'] ?? log['status'],
                                ),
                                statusColor: transportStatusColor(
                                  s(log['event_type'] ?? log['status']),
                                ),
                                statusIcon: transportStatusIcon(
                                  s(log['event_type'] ?? log['status']),
                                ),
                                onTap: () => showTransportDetailSheet(
                                  context,
                                  sheetTitle: l.t('Kumbukumbu', 'Log Entry'),
                                  heading: s(
                                    log['student_name'] ??
                                        log['full_name'] ??
                                        log['name'],
                                  ),
                                  rows: [
                                    (
                                      l.t('Kitendo', 'Event'),
                                      s(log['event_type'] ?? log['status']),
                                      transportStatusColor(
                                        s(log['event_type'] ?? log['status']),
                                      ),
                                    ),
                                    (
                                      l.t('Njia', 'Route'),
                                      s(log['route_name']),
                                      null,
                                    ),
                                    (
                                      l.t('Gari', 'Vehicle'),
                                      s(
                                        log['vehicle_name'] ??
                                            log['plate_number'],
                                      ),
                                      null,
                                    ),
                                    (
                                      l.t('Muda', 'Time'),
                                      s(
                                        log['boarded_at'] ??
                                            log['logged_at'] ??
                                            log['created_at'],
                                      ),
                                      null,
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateChip({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.border, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              const Icon(
                Icons.calendar_today_rounded,
                size: 15,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: palette.muted,
                      ),
                    ),
                    Text(
                      value,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PastelReportStatsGrid extends StatelessWidget {
  final Map<String, dynamic> summary;

  const _PastelReportStatsGrid({required this.summary});

  static String _prettyKey(String raw) {
    return raw
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.palette.isDark;
    final entries = [
      for (final e in summary.entries)
        if ((e.value is num || e.value is String) &&
            !e.key.toLowerCase().contains('expected_fee'))
          (_prettyKey(e.key), '${e.value}'),
    ];
    if (entries.isEmpty) return const SizedBox.shrink();

    // Exact 2x2 pastel palette matching the reference design:
    // Soft Blue, Soft Yellow, Soft Green, Soft Pink.
    final lightBgs = const [
      Color(0xFFE8F0FE),
      Color(0xFFFFF8E1),
      Color(0xFFE6F9EC),
      Color(0xFFFCE8EE),
    ];
    final darkBgs = const [
      Color(0xFF1A2538),
      Color(0xFF2E2818),
      Color(0xFF162C1E),
      Color(0xFF301B23),
    ];

    final rows = <Widget>[];
    for (var i = 0; i < entries.length; i += 2) {
      final left = entries[i];
      final right = (i + 1 < entries.length) ? entries[i + 1] : null;
      final bgL = (isDark ? darkBgs : lightBgs)[i % 4];
      final bgR = (isDark ? darkBgs : lightBgs)[(i + 1) % 4];

      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(
        Row(
          children: [
            Expanded(
              child: _PastelStatTile(
                label: left.$1,
                value: left.$2,
                background: bgL,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: right != null
                  ? _PastelStatTile(
                      label: right.$1,
                      value: right.$2,
                      background: bgR,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }

    return Column(children: rows);
  }
}

class _PastelStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color background;

  const _PastelStatTile({
    required this.label,
    required this.value,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.isDark
                  ? palette.text.withValues(alpha: 0.85)
                  : const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: palette.isDark ? palette.text : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
