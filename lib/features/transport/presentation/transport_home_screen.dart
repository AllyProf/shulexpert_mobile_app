import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/capabilities/open_assigned_module.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../profile/presentation/account_screen.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/transport_api.dart';
import '../data/transport_tracker_service.dart';
import 'transport_trips_screen.dart';
import 'transport_widgets.dart';

List<(IconData, Color, String, VoidCallback)> transportServiceItems(
  BuildContext context, {
  required bool asModule,
  required VoidCallback onOpenTrips,
}) {
  final l = context.read<LocaleProvider>();
  final auth = context.read<AuthProvider>();
  return [
    if (!asModule)
      (
        Icons.fingerprint_rounded,
        AppColors.primary,
        l.t('Ingia kazini', 'Sign in'),
        () => context.push('/staff/system-attendance'),
      ),
    (
      Icons.qr_code_scanner_rounded,
      transportGreen,
      l.t('Kupanda', 'Boarding'),
      () => context.push('/transport/boarding'),
    ),
    (
      Icons.badge_rounded,
      AppColors.primary,
      l.t('Wanafunzi', 'Students'),
      () => context.push('/transport/students'),
    ),
    (
      Icons.route_rounded,
      transportBlue,
      l.t('Safari', 'Trips'),
      onOpenTrips,
    ),
    (
      Icons.map_rounded,
      transportTeal,
      l.t('Ramani Live', 'Live Map'),
      () => context.push('/transport/tracking'),
    ),
    (
      Icons.bar_chart_rounded,
      transportOrange,
      l.t('Ripoti', 'Reports'),
      () => context.push('/transport/reports'),
    ),
    if (!asModule)
      (
        Icons.calculate_rounded,
        AppColors.primary,
        l.t('Zana za Hisabati', 'Mathematics Toolkit'),
        () => context.push('/math-toolkit'),
      ),
    if (!asModule)
      (
        Icons.edit_note_rounded,
        const Color(0xFF00897B),
        l.t('Daftari langu', 'My Notebook'),
        () => context.push('/notebook'),
      ),
    if (!asModule)
      (
        Icons.view_in_ar_rounded,
        const Color(0xFF5E35B1),
        l.t('Kujifunza kwa 3D', 'Interactive Learning'),
        () => context.push('/learning'),
      ),
    for (final mod in auth.assignedModules)
      if (!mod.isTransport && !asModule && !mod.matches('announcements'))
        (
          mod.icon,
          mod.color,
          mod.label,
          () => openAssignedModule(context, mod),
        ),
    if (!asModule) ...[
      (
        Icons.inventory_2_rounded,
        transportTeal,
        l.t('Ombi la Stoo', 'Requisitions'),
        () => context.push('/staff/requisitions'),
      ),
      (
        Icons.lightbulb_rounded,
        transportOrange,
        l.t('Mapendekezo', 'Suggestions'),
        () => context.push('/staff/feedback?tab=0'),
      ),
      (
        Icons.report_problem_rounded,
        transportRed,
        l.t('Matukio', 'Incidents'),
        () => context.push('/staff/feedback?tab=1'),
      ),
      (
        Icons.checklist_rounded,
        transportBlue,
        l.t('Kazi (SGPM)', 'SGPM Tasks'),
        () => context.push('/staff/sgpm'),
      ),
      (
        Icons.insights_rounded,
        transportGreen,
        l.t('Utendaji', 'Scorecard'),
        () => context.push('/staff/scorecard'),
      ),
      (
        Icons.campaign_rounded,
        transportOrange,
        l.t('Matangazo', 'Announcements'),
        () => context.push('/staff/announcements'),
      ),
    ],
  ];
}

/// Transport Officer shell — 5-slot nav matching Teacher:
/// Home · Services · Scan/Board (center) · Trips · Profile.
///
/// [asModule] opens the same dashboard as a page inside staff/teacher home
/// (back to assigned tiles, no second bottom nav).
class TransportHomeScreen extends StatefulWidget {
  final bool asModule;
  final int initialTab;
  const TransportHomeScreen({
    super.key,
    this.asModule = false,
    this.initialTab = 0,
  });

  @override
  State<TransportHomeScreen> createState() => _TransportHomeScreenState();
}

class _TransportHomeScreenState extends State<TransportHomeScreen> {
  late int _tab;
  final _homeKey = GlobalKey<_TransportHomeTabState>();
  final _tripsKey = GlobalKey<TransportTripsScreenState>();

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 4);
    if (_tab == 2) _tab = 3;
  }

  @override
  void didUpdateWidget(covariant TransportHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tab = widget.initialTab.clamp(0, 4);
      if (_tab == 2) _tab = 3;
    }
  }

  void _openQuickBoard() {
    setState(() => _tab = 3);
    _tripsKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.asModule) {
      return _TransportHomeTab(
        key: _homeKey,
        asModule: true,
        onGoTab: (i) {
          if (i == 1) context.push('/transport/services');
          if (i == 3) context.push('/transport/trips');
        },
        onQuickBoard: () => context.push('/transport/boarding'),
      );
    }

    final l = context.watch<LocaleProvider>();
    final navItems = [
      NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
      NavSpec(Icons.apps_rounded, l.t('Huduma', 'Services')),
      NavSpec(
        Icons.qr_code_scanner_rounded,
        l.t('Skani', 'Board'),
        center: true,
      ),
      NavSpec(Icons.route_rounded, l.t('Safari', 'Trips')),
      NavSpec(Icons.person_rounded, l.t('Wasifu', 'Profile')),
    ];

    return Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: _tab,
        children: [
          _TransportHomeTab(
            key: _homeKey,
            onGoTab: (i) => setState(() => _tab = i),
            onQuickBoard: _openQuickBoard,
          ),
          TransportServicesScreen(
            embedded: true,
            onBack: () => setState(() => _tab = 0),
            onOpenTrips: () => setState(() => _tab = 3),
            onChanged: () => _homeKey.currentState?.refresh(),
          ),
          const SizedBox.shrink(), // center action triggers scan/board sheet
          TransportTripsScreen(
            key: _tripsKey,
            embedded: true,
            onBack: () => setState(() => _tab = 0),
            onChanged: () => _homeKey.currentState?.refresh(),
          ),
          const AccountScreen(),
        ],
      ),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
              items: navItems,
              index: _tab,
              onTap: (i) {
                if (i == 2) {
                  _openQuickBoard();
                  return;
                }
                setState(() => _tab = i);
                if (i == 0) _homeKey.currentState?.refresh();
                if (i == 3) _tripsKey.currentState?.reload();
              },
            ),
    );
  }
}

class _TransportHomeTab extends StatefulWidget {
  final ValueChanged<int> onGoTab;
  final VoidCallback onQuickBoard;
  final bool asModule;

  const _TransportHomeTab({
    super.key,
    required this.onGoTab,
    required this.onQuickBoard,
    this.asModule = false,
  });

  @override
  State<_TransportHomeTab> createState() => _TransportHomeTabState();
}

class _TransportHomeTabState extends State<_TransportHomeTab> {
  Map<String, dynamic> _data = const {};
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> get vehicles => asMaps(_data['vehicles']);

  Future<void> refresh() => _load(soft: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft && _data.isEmpty) setState(() => _loading = true);
    try {
      final res = await context.read<TransportApi>().dashboard();
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
      // Always-on GPS tracking starts automatically for school management.
      if (mounted) {
        context.read<TransportTrackerService>().ensureStarted(
          vehicles: asMaps(_data['vehicles']),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final palette = context.palette;

    final stats = asMap(_data['stats'] ?? _data['kpis'] ?? _data);
    final activeStudents =
        transportInt(stats['active_students'] ?? _data['active_students']) ?? 0;
    final activePasses =
        transportInt(stats['active_passes'] ?? _data['active_passes']) ?? 0;
    final routesCount =
        transportInt(stats['routes_count'] ?? _data['routes_count']) ??
        asMaps(_data['routes']).length;
    final vehiclesCount =
        transportInt(stats['vehicles_count'] ?? _data['vehicles_count']) ??
        asMaps(_data['vehicles']).length;
    final todayBoardings =
        transportInt(stats['today_boardings'] ?? _data['today_boardings']) ?? 0;
    final recentLogs = asMaps(
      _data['recent_boardings'] ??
          _data['recent_logs'] ??
          _data['boarding_logs'],
    );

    final metrics = [
      (
        '$todayBoardings',
        l.t('Leo', 'Today'),
        Icons.qr_code_scanner_rounded,
        transportGreen,
        () => context.push('/transport/boarding'),
      ),
      (
        '$activeStudents',
        l.t('Wanafunzi', 'Students'),
        Icons.groups_rounded,
        AppColors.primary,
        () => context.push('/transport/students'),
      ),
      (
        '$activePasses',
        l.t('Pass Hai', 'Passes'),
        Icons.badge_rounded,
        transportBlue,
        () => context.push('/transport/students'),
      ),
      (
        '$routesCount',
        l.t('Njia', 'Routes'),
        Icons.alt_route_rounded,
        transportOrange,
        () => widget.onGoTab(3),
      ),
      (
        '$vehiclesCount',
        l.t('Magari', 'Vehicles'),
        Icons.directions_bus_rounded,
        transportTeal,
        () => context.push('/transport/tracking'),
      ),
    ];

    final services = transportServiceItems(
      context,
      asModule: widget.asModule,
      onOpenTrips: () => widget.onGoTab(3),
    );

    final dashBody = _error != null && _data.isEmpty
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
                          padding: EdgeInsets.fromLTRB(
                            16,
                            16,
                            16,
                            110,
                          ),
                          children: [
                            const SystemAlertsStrip(),
                            HomeQuickCard(
                              items: [
                                (
                                  Icons.qr_code_scanner_rounded,
                                  l.t('Skani Pass', 'Scan / Board'),
                                  widget.onQuickBoard,
                                ),
                                (
                                  Icons.my_location_rounded,
                                  l.t('Ramani Live', 'Live Map'),
                                  () => context.push('/transport/tracking'),
                                ),
                                (
                                  Icons.bar_chart_rounded,
                                  l.t('Ripoti', 'Reports'),
                                  () => context.push('/transport/reports'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _TransportBanner(
                              title: l.t(
                                'Usafiri Leo: $todayBoardings wamepanda',
                                'Today: $todayBoardings boardings logged',
                              ),
                              subtitle: l.t(
                                '$vehiclesCount magari · $routesCount njia · $activePasses pass hai',
                                '$vehiclesCount vehicles · $routesCount routes · $activePasses active passes',
                              ),
                              actionLabel: l.t('Skani', 'Scan'),
                              onTap: widget.onQuickBoard,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              l.t('Muhtasari', 'Overview'),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: palette.text,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 108,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: metrics.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 16),
                                itemBuilder: (_, i) {
                                  final m = metrics[i];
                                  return InkWell(
                                    onTap: m.$5,
                                    borderRadius: BorderRadius.circular(14),
                                    child: SizedBox(
                                      width: 72,
                                      child: Column(
                                        children: [
                                          Container(
                                            width: 54,
                                            height: 54,
                                            decoration: BoxDecoration(
                                              color: m.$4.withValues(
                                                alpha: 0.12,
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              m.$3,
                                              color: m.$4,
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            _loading && _data.isEmpty
                                                ? '—'
                                                : m.$1,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 14,
                                              fontWeight: FontWeight.w900,
                                              color: palette.text,
                                            ),
                                          ),
                                          Text(
                                            m.$2,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: palette.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l.t('Huduma', 'Services'),
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: palette.text,
                                    ),
                                  ),
                                ),
                                TextButton(
                                    onPressed: () => widget.onGoTab(1),
                                    style: TextButton.styleFrom(
                                      foregroundColor: palette.text,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: Text(
                                      l.t('Angalia zote', 'See all'),
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            HomeServicesActionGrid(
                              items: services.take(8).toList(),
                            ),
                            if (recentLogs.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l.t(
                                        'Kupanda kwa Karibuni',
                                        'Recent Boardings',
                                      ),
                                      style: TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: palette.text,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        context.push('/transport/boarding'),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: Text(
                                      l.t('Zote', 'See all'),
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              for (final r in recentLogs.take(5))
                                TransportListCard(
                                  leadingIcon: Icons.directions_bus_outlined,
                                  leadingColor: AppColors.primary,
                                  title: s(
                                    r['student_name'] ??
                                        r['full_name'] ??
                                        r['name'],
                                  ),
                                  subtitle: [
                                    if (s(
                                      r['vehicle_name'] ??
                                          r['plate_number'] ??
                                          asMap(r['vehicle'])['plate_number'],
                                    ).isNotEmpty)
                                      s(
                                        r['vehicle_name'] ??
                                            r['plate_number'] ??
                                            asMap(r['vehicle'])['plate_number'],
                                      ),
                                    if (s(
                                      r['boarded_at'] ??
                                          r['logged_at'] ??
                                          r['created_at'],
                                    ).isNotEmpty)
                                      s(
                                        r['boarded_at'] ??
                                            r['logged_at'] ??
                                            r['created_at'],
                                      ),
                                  ].join(' · '),
                                  statusText:
                                      s(r['event_type'] ?? r['status']).isEmpty
                                      ? 'Boarded'
                                      : s(r['event_type'] ?? r['status']),
                                  statusColor: transportStatusColor(
                                    s(r['event_type'] ?? r['status']),
                                  ),
                                  statusIcon: transportStatusIcon(
                                    s(r['event_type'] ?? r['status']),
                                  ),
                                  onTap: () =>
                                      context.push('/transport/boarding'),
                                ),
                            ],
                          ],
                        ),
                      );

    if (widget.asModule) {
      return AppScreenScaffold(
        title: l.t('Usafiri', 'Transport'),
        subtitle: l.t('Kazi iliyokabidhiwa', 'Assigned function'),
        body: dashBody,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: HomeProfileBar(
                subtitle: auth.schoolName.isNotEmpty
                    ? auth.schoolName
                    : l.t('Usimamizi wa Usafiri', 'School Transport'),
                photoUrl: auth.photo,
                onBellTap: () => _load(soft: true),
                onContextTap: () => widget.onGoTab(4),
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: palette.page,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: dashBody,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransportBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  const _TransportBanner({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: transportBlue,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.directions_bus_rounded,
                color: Colors.white,
                size: 24,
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
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.88),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: transportBlue,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TransportServicesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onOpenTrips;
  final VoidCallback? onChanged;

  const TransportServicesScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.onOpenTrips,
    this.onChanged,
  });

  @override
  State<TransportServicesScreen> createState() =>
      _TransportServicesScreenState();
}

class _TransportServicesScreenState extends State<TransportServicesScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    context.watch<AuthProvider>();
    final q = _query.trim().toLowerCase();
    final items = transportServiceItems(
      context,
      asModule: false,
      onOpenTrips:
          widget.onOpenTrips ?? () => context.push('/transport/trips'),
    ).where((e) => q.isEmpty || e.$3.toLowerCase().contains(q)).toList();

    return AppScreenScaffold(
      title: l.t('Huduma za usafiri', 'Transport services'),
      subtitle: l.t('Kazi na akaunti', 'Work and account'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: l.t('Tafuta…', 'Search…'),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: context.palette.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
              children: [HomeServicesActionGrid(items: items)],
            ),
          ),
        ],
      ),
    );
  }
}
