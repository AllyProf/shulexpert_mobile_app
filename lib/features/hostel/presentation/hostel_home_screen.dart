import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../profile/presentation/account_screen.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../../teacher/presentation/teacher_feedback_screen.dart';
import '../../teacher/presentation/teacher_goals_screens.dart';
import '../../announcements/presentation/announcements_screen.dart';
import '../../teacher/presentation/teacher_store_requisitions_screen.dart';
import '../../teacher/presentation/teacher_system_attendance_screen.dart';
import '../data/hostel_api.dart';
import 'hostel_report_screen.dart';
import 'hostel_rollcall_screen.dart';
import 'hostel_sick_screen.dart';
import 'hostel_widgets.dart';

/// Matron / Patron shell — same 5-slot nav as Watchman & Teacher:
/// Home | Roll Call | Report Sick (center) | Sick Bay | Profile
class HostelHomeScreen extends StatefulWidget {
  final int initialTab;
  const HostelHomeScreen({super.key, this.initialTab = 0});

  @override
  State<HostelHomeScreen> createState() => _HostelHomeScreenState();
}

class _HostelHomeScreenState extends State<HostelHomeScreen> {
  late int _index = widget.initialTab == 2 ? 0 : widget.initialTab.clamp(0, 4);
  final _homeKey = GlobalKey<_HostelHomeTabState>();
  final _rollCallKey = GlobalKey<HostelRollCallScreenState>();
  final _sickKey = GlobalKey<HostelSickScreenState>();

  @override
  void initState() {
    super.initState();
    if (widget.initialTab == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openReportSick();
      });
    }
  }

  void _goHome() => setState(() => _index = 0);

  void _refreshAll() {
    _homeKey.currentState?.reload();
    _rollCallKey.currentState?.reload();
    _sickKey.currentState?.reload();
  }

  Future<void> _openReportSick() async {
    final homeState = _homeKey.currentState;
    int? blockId = homeState?.selectedBlockId;
    var students = homeState?.students ?? const <Map<String, dynamic>>[];

    if (blockId == null || students.isEmpty) {
      try {
        final res = await context.read<HostelApi>().dashboard();
        if (!mounted) return;
        final data = asMap(res['data'] ?? res);
        blockId = hostelInt(asMap(data['block'])['blockID']);
        students = asMaps(data['students']);
      } catch (e) {
        if (!mounted) return;
        showAppToast(context, friendlyError(e), error: true);
        return;
      }
    }
    if (blockId == null || !mounted) return;

    final msg = await showReportSickSheet(
      context,
      blockId: blockId,
      students: students,
    );
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    _refreshAll();
  }

  void _openReportScreen() {
    final homeState = _homeKey.currentState;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HostelReportScreen(
          initialBlockId: homeState?.selectedBlockId,
          initialDate: homeState?.selectedDate,
          initialSession: homeState?.selectedSession,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    void openRollCall() {
      setState(() => _index = 1);
      final h = _homeKey.currentState;
      _rollCallKey.currentState?.reload(
        blockId: h?.selectedBlockId,
        date: h?.selectedDate,
        session: h?.selectedSession,
      );
    }

    void openSickBay() {
      setState(() => _index = 3);
      _sickKey.currentState?.reload(
        blockId: _homeKey.currentState?.selectedBlockId,
      );
    }

    void openProfile() => setState(() => _index = 4);

    // Nav: 0 Home, 1 Roll Call, 2 Report Sick(center), 3 Sick Bay, 4 Profile
    final stackIndex = switch (_index) {
      1 => 1,
      3 => 2,
      4 => 3,
      _ => 0,
    };

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: stackIndex,
        children: [
          _HostelHomeTab(
            key: _homeKey,
            onOpenRollCall: openRollCall,
            onReportSick: _openReportSick,
            onOpenSickBay: openSickBay,
            onOpenReport: _openReportScreen,
            onOpenProfile: openProfile,
            onSickUpdated: _refreshAll,
          ),
          HostelRollCallScreen(
            key: _rollCallKey,
            embedded: true,
            onBack: _goHome,
            onSaved: () => _homeKey.currentState?.reload(),
          ),
          HostelSickScreen(
            key: _sickKey,
            embedded: true,
            onBack: _goHome,
            onUpdated: () => _homeKey.currentState?.reload(),
          ),
          AccountScreen(
            embedded: true,
            onBack: _goHome,
            title: l.t('Wasifu', 'Profile'),
          ),
        ],
      ),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
        items: [
          NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
          NavSpec(Icons.fact_check_outlined, l.t('Mahudhurio', 'Roll Call')),
          NavSpec(
            Icons.medical_services_rounded,
            l.t('Mgonjwa', 'Sick'),
            center: true,
          ),
          NavSpec(Icons.local_hospital_outlined, l.t('Wagonjwa', 'Sick Bay')),
          NavSpec(Icons.person_outline_rounded, l.t('Wasifu', 'Profile')),
        ],
        index: _index,
        onTap: (i) {
          if (i == 2) {
            _openReportSick();
            return;
          }
          if (i == 1) {
            openRollCall();
            return;
          }
          if (i == 3) {
            openSickBay();
            return;
          }
          setState(() => _index = i);
          if (i == 0) _homeKey.currentState?.reload();
        },
      ),
    );
  }
}

class _HostelHomeTab extends StatefulWidget {
  final VoidCallback onOpenRollCall;
  final VoidCallback onReportSick;
  final VoidCallback onOpenSickBay;
  final VoidCallback onOpenReport;
  final VoidCallback onOpenProfile;
  final VoidCallback onSickUpdated;

  const _HostelHomeTab({
    super.key,
    required this.onOpenRollCall,
    required this.onReportSick,
    required this.onOpenSickBay,
    required this.onOpenReport,
    required this.onOpenProfile,
    required this.onSickUpdated,
  });

  @override
  State<_HostelHomeTab> createState() => _HostelHomeTabState();
}

class _HostelHomeTabState extends State<_HostelHomeTab> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  int? _blockId;
  String _date = hostelTodayIso();
  String _session = hostelDefaultSession();

  int? get selectedBlockId => _blockId;
  String get selectedDate => _date;
  String get selectedSession => _session;
  List<Map<String, dynamic>> get students => asMaps(_data?['students']);

  Future<void> reload() => _load(soft: true);

  void _openStaffPage(Widget page) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => page),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await context.read<HostelApi>().dashboard(
        blockId: _blockId,
        date: _date,
        session: _session,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final block = asMap(data['block']);
      final rc = asMap(data['rollcall']);
      setState(() {
        _data = data;
        _blockId = hostelInt(block['blockID']) ?? _blockId;
        if (s(rc['date']).isNotEmpty) _date = s(rc['date']);
        // Keep time-aware / user-picked session (Morning vs Night).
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

  Future<void> _followUp(Map<String, dynamic> report) async {
    final msg = await showSickFollowUpSheet(context, report: report);
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    widget.onSickUpdated();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();

    final block = asMap(_data?['block']);
    final stats = asMap(_data?['stats']);
    final activeSick = asMaps(_data?['active_sick_reports']);

    final myRolesRaw = block['my_roles'];
    final roleSubtitle = myRolesRaw is List && myRolesRaw.isNotEmpty
        ? myRolesRaw.map((e) => '$e').join(' / ')
        : (auth.positionName.isNotEmpty
              ? auth.positionName
              : l.t('Matron / Patron', 'Matron / Patron'));

    final blockName = s(block['block_name']);
    final present = '${stats['present'] ?? 0}';
    final absent = '${stats['absent'] ?? 0}';
    final permission = '${stats['permission'] ?? 0}';
    final unmarked = hostelInt(stats['unmarked']) ?? 0;
    final occupied = '${stats['occupied_beds'] ?? 0}';
    final totalBeds = '${stats['total_beds'] ?? 0}';
    final totalRooms = '${stats['total_rooms'] ?? 0}';
    final activeSickCount = '${stats['active_sick'] ?? activeSick.length}';
    final recoveredCount = '${stats['recovered_last_30_days'] ?? 0}';

    final bannerColor = unmarked > 0 ? hostelRed : hostelGreen;
    final bannerTitle = blockName.isEmpty
        ? l.t('Mahudhurio ya Bweni', 'Hostel Roll Call')
        : blockName;
    final bannerSub = unmarked > 0
        ? '$_session · $unmarked ${l.t('bado hawajawekwa', 'unmarked')} · $occupied/$totalBeds ${l.t('vitanda', 'beds')}'
        : '$_session · $totalRooms ${l.t('vyumba', 'rooms')} · $occupied/$totalBeds ${l.t('vitanda', 'beds')}';

    final statItems = [
      (
        Icons.check_circle_outline_rounded,
        hostelGreen,
        l.t('Wapo', 'Present'),
        present,
      ),
      (
        Icons.cancel_outlined,
        hostelRed,
        l.t('Hawapo', 'Absent'),
        absent,
      ),
      (
        Icons.assignment_turned_in_outlined,
        hostelBlue,
        l.t('Ruhusa', 'Permission'),
        permission,
      ),
      (
        Icons.groups_rounded,
        hostelBlue,
        l.t('Wanafunzi', 'Students'),
        '${stats['total_students'] ?? students.length}',
      ),
      (
        Icons.local_hospital_outlined,
        hostelOrange,
        l.t('Wagonjwa', 'Active Sick'),
        activeSickCount,
      ),
      (
        Icons.favorite_border_rounded,
        hostelGreen,
        l.t('Waliopona', 'Recovered'),
        recoveredCount,
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: HomeProfileBar(
              subtitle: roleSubtitle,
              onBellTap: () => _load(soft: true),
              onContextTap: widget.onOpenProfile,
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
              child: _loading && _data == null
                  ? const SkeletonList(
                      padding: EdgeInsets.fromLTRB(16, 18, 16, 110),
                    )
                  : _data == null
                  ? AppEmptyState(
                      title:
                          _error ?? l.t('Kuna tatizo', 'Something went wrong'),
                      actionLabel: l.t('Jaribu tena', 'Try again'),
                      onAction: _load,
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
                        children: [
                          if (_loading)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: LinearProgressIndicator(
                                color: AppColors.primary,
                                minHeight: 2,
                              ),
                            ),
                          const SystemAlertsStrip(),
                          HostelSessionTabs(
                            session: _session,
                            onChanged: (sess) {
                              setState(() => _session = sess);
                              _load(soft: true);
                            },
                          ),
                          const SizedBox(height: 14),
                          HomeQuickCard(
                            items: [
                              (
                                Icons.fact_check_rounded,
                                l.t('Mahudhurio', 'Roll Call'),
                                widget.onOpenRollCall,
                              ),
                              (
                                Icons.medical_services_rounded,
                                l.t('Ripoti Mgonjwa', 'Report Sick'),
                                widget.onReportSick,
                              ),
                              (
                                Icons.assessment_rounded,
                                l.t('Ripoti', 'Report'),
                                widget.onOpenReport,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Clean Board-Member-style Roll Call Banner Card
                          Material(
                            color: bannerColor,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: widget.onOpenRollCall,
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  11,
                                  10,
                                  11,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      unmarked > 0
                                          ? Icons.pending_actions_rounded
                                          : Icons.fact_check_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            bannerTitle,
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
                                            bannerSub,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white.withValues(
                                                alpha: 0.9,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      height: 30,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        l.t('Fungua', 'Open'),
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: bannerColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            l.t('Muhtasari', 'Overview'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Original circular HomeTodayMetrics design in 1 horizontal scrolling row
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            child: Row(
                              children: [
                                for (var i = 0; i < statItems.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  _CircleMetricItem(
                                    icon: statItems[i].$1,
                                    color: statItems[i].$2,
                                    label: statItems[i].$3,
                                    value: statItems[i].$4,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (activeSick.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  l.t(
                                    'Wagonjwa Wanaoendelea',
                                    'Active Sick Students',
                                  ),
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: palette.text,
                                  ),
                                ),
                                TextButton(
                                  onPressed: widget.onOpenSickBay,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    l.t('Angalia wote', 'View all'),
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            for (final r in activeSick.take(3))
                              HostelSickCard(
                                report: r,
                                onFollowUp: () => _followUp(r),
                              ),
                          ],
                          const SizedBox(height: 18),
                          Text(
                            l.t('Huduma', 'Services'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          HomeServicesActionGrid(
                            items: [
                              (
                                Icons.fingerprint_rounded,
                                AppColors.primary,
                                l.t('Ingia kazini', 'Sign in'),
                                () => _openStaffPage(
                                  const TeacherSystemAttendanceScreen(),
                                ),
                              ),
                              (
                                Icons.fact_check_rounded,
                                hostelGreen,
                                l.t('Mahudhurio', 'Roll Call'),
                                widget.onOpenRollCall,
                              ),
                              (
                                Icons.medical_services_rounded,
                                hostelRed,
                                l.t('Ripoti Mgonjwa', 'Report Sick'),
                                widget.onReportSick,
                              ),
                              (
                                Icons.local_hospital_rounded,
                                hostelOrange,
                                l.t('Wagonjwa', 'Sick Bay'),
                                widget.onOpenSickBay,
                              ),
                              (
                                Icons.assessment_rounded,
                                hostelBlue,
                                l.t('Ripoti', 'Hostel Report'),
                                widget.onOpenReport,
                              ),
                              (
                                Icons.calculate_rounded,
                                AppColors.primary,
                                l.t('Zana za Hisabati', 'Mathematics Toolkit'),
                                () => context.push('/math-toolkit'),
                              ),
                              (
                                Icons.edit_note_rounded,
                                const Color(0xFF00897B),
                                l.t('Daftari langu', 'My Notebook'),
                                () => context.push('/notebook'),
                              ),
                              (
                                Icons.view_in_ar_rounded,
                                const Color(0xFF5E35B1),
                                l.t('Kujifunza kwa 3D', 'Interactive Learning'),
                                () => context.push('/learning'),
                              ),
                              (
                                Icons.inventory_2_rounded,
                                const Color(0xFF00897B),
                                l.t('Ombi la Stoo', 'Requisitions'),
                                () => _openStaffPage(
                                  const TeacherStoreRequisitionsScreen(),
                                ),
                              ),
                              (
                                Icons.lightbulb_rounded,
                                hostelOrange,
                                l.t('Mapendekezo', 'Suggestions'),
                                () => _openStaffPage(
                                  const TeacherFeedbackScreen.suggestions(),
                                ),
                              ),
                              (
                                Icons.report_problem_rounded,
                                hostelRed,
                                l.t('Matukio', 'Incidents'),
                                () => _openStaffPage(
                                  const TeacherFeedbackScreen.incidents(),
                                ),
                              ),
                              (
                                Icons.checklist_rounded,
                                hostelBlue,
                                l.t('Kazi (SGPM)', 'SGPM Tasks'),
                                () => _openStaffPage(
                                  const TeacherSgpmScreen(),
                                ),
                              ),
                              (
                                Icons.insights_rounded,
                                hostelGreen,
                                l.t('Utendaji', 'Scorecard'),
                                () => _openStaffPage(
                                  const TeacherScorecardScreen(),
                                ),
                              ),
                              (
                                Icons.campaign_rounded,
                                hostelOrange,
                                l.t('Matangazo', 'Announcements'),
                                () => _openStaffPage(
                                  const TeacherAnnouncementsScreen(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Exact HomeTodayMetrics circular metric item, sized for horizontal scroll.
class _CircleMetricItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _CircleMetricItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: 78,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: palette.text,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
