import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/capabilities/open_assigned_module.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/notifications/session_alerts.dart';
import '../../../core/services/teacher_favorites.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/in_app_notifier.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/countdown.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import 'teacher_shell.dart';
import '../data/teacher_api.dart';
import '../data/teacher_provider.dart';
import 'teacher_kit.dart' show titleOf;
import 'teacher_modules.dart' show TeacherProfileScreen;
import 'teacher_permissions_screen.dart';
import 'teacher_system_attendance_screen.dart';

const _feedbackRoute = '/teacher/feedback';

class _Svc {
  final IconData icon;
  final Color color;
  final String label;
  final String route;
  final String pinKey;
  final int badge;

  /// Amber assignment pip — not the usual red notification badge.
  final bool assignmentMark;
  const _Svc(
    this.icon,
    this.color,
    this.label,
    this.route, {
    String? pinKey,
    this.badge = 0,
    this.assignmentMark = false,
  }) : pinKey = pinKey ?? route;
}

Widget _serviceIcon(_Svc item, {double size = 28}) {
  final icon = Icon(item.icon, color: item.color, size: size);
  if (item.assignmentMark) {
    final n = item.badge <= 0 ? 1 : item.badge;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -6,
          top: -5,
          child: Container(
            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFFC107),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white, width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFC107).withValues(alpha: 0.45),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              n > 99 ? '99+' : '$n',
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: Color(0xFF3E2723),
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
  return Badge(
    isLabelVisible: item.badge > 0,
    label: Text('${item.badge}'),
    child: icon,
  );
}

/// Menu items. Items are only added when the teacher's capability allows it
/// (same rules as the website sidebar).
List<_Svc> _services(TeacherProvider t, LocaleProvider l) {
  _Svc m(
    IconData icon,
    Color color,
    String sw,
    String en,
    String key, {
    int badge = 0,
    bool assignmentMark = false,
  }) => _Svc(
    icon,
    color,
    l.t(sw, en),
    '/teacher/m/$key',
    pinKey: key,
    badge: badge,
    assignmentMark: assignmentMark,
  );

  const blue = Color(0xFF1565C0);
  const green = Color(0xFF2E7D32);
  const purple = Color(0xFF7E57C2);
  const orange = Color(0xFFEF6C00);
  const teal = Color(0xFF00897B);
  const pink = Color(0xFFD81B60);

  return [
    // Teaching
    _Svc(
      Icons.co_present_rounded,
      AppColors.primary,
      l.t('Vipindi', 'Sessions'),
      '/teacher/sessions',
    ),
    _Svc(
      Icons.fact_check_rounded,
      green,
      l.t('Masomo yangu', 'My Subjects'),
      '/teacher/my-subjects',
    ),
    _Svc(
      Icons.menu_book_rounded,
      purple,
      l.t('Logbook', 'Logbook'),
      '/teacher/logbook',
    ),
    m(Icons.task_alt_rounded, orange, 'Kazi zangu', 'My Tasks', 'tasks'),
    m(
      Icons.account_tree_rounded,
      purple,
      'Scheme of work',
      'Scheme of work',
      'scheme-of-work',
    ),
    m(
      Icons.auto_stories_rounded,
      blue,
      'Mipango ya masomo',
      'Lesson plans',
      'lesson-plans',
    ),
    m(
      Icons.inventory_2_rounded,
      orange,
      'Home Package',
      'Home Package',
      'home-packages',
    ),
    m(Icons.description_rounded, orange, 'Notes', 'Notes', 'subject-notes'),
    m(
      Icons.history_edu_rounded,
      blue,
      'Past Papers',
      'Past Papers',
      'past-papers',
    ),
    _Svc(
      Icons.calculate_rounded,
      AppColors.primary,
      l.t('Zana za Hisabati', 'Mathematics Toolkit'),
      '/math-toolkit',
    ),
    _Svc(
      Icons.edit_note_rounded,
      const Color(0xFF00897B),
      l.t('Daftari langu', 'My Notebook'),
      '/notebook',
    ),
    _Svc(
      Icons.view_in_ar_rounded,
      const Color(0xFF5E35B1),
      l.t('Kujifunza kwa 3D', 'Interactive Learning'),
      '/learning',
    ),
    m(Icons.groups_rounded, green, 'Students', 'Students', 'subject-students'),
    m(
      Icons.visibility_rounded,
      blue,
      'Angalia matokeo',
      'View Results',
      'view-subject-results',
    ),
    if (t.can('can_add_results')) ...[
      m(
        Icons.playlist_add_check_rounded,
        green,
        'Ongeza matokeo',
        'Add Results',
        'subject-results',
      ),
      m(
        Icons.edit_note_rounded,
        orange,
        'Hariri matokeo',
        'Edit Results',
        'edit-subject-results',
      ),
    ],
    m(
      Icons.calendar_view_week_rounded,
      blue,
      'Ratiba yangu',
      'My timetable',
      'timetable',
    ),
    m(Icons.event_rounded, teal, 'Kalenda', 'Calendar', 'calendar'),
    if (t.can('has_assigned_class'))
      _Svc(
        Icons.class_rounded,
        green,
        l.t('Darasa langu', 'My class'),
        '/teacher/my-class',
        pinKey: 'my-class',
      ),
    if (t.can('is_hod'))
      m(
        Icons.library_books_rounded,
        purple,
        'Logbook ya idara',
        'Department logbooks',
        'department-logbook',
      ),
    // Exams hub (Add Results / Supervise / Papers / Approvals / Attendance)
    _Svc(
      Icons.quiz_rounded,
      blue,
      l.t('Mitihani', 'Exams'),
      '/teacher/exams',
      badge:
          t.badge('pending_paper_approvals') +
          t.badge('pending_result_approvals'),
    ),
    if (t.hasAssignments)
      _Svc(
        Icons.assignment_late_rounded,
        const Color(0xFFB45309),
        l.t('Kazi zilizokabidhiwa', 'Assignments'),
        '/teacher/assignments',
        pinKey: 'assignments',
        badge: t.assignmentCount,
        assignmentMark: true,
      ),
    // Hide approval services unless the user is in that chain (badge/cap).
    if (t.badge('pending_result_approvals') > 0 || t.can('can_approve_results'))
      _Svc(
        Icons.verified_rounded,
        teal,
        l.t('Idhini za matokeo', 'Result approvals'),
        '/teacher/exams/result-approvals',
        badge: t.badge('pending_result_approvals'),
      ),
    // HR
    m(
      Icons.my_location_rounded,
      green,
      'Mahudhurio ya mfumo',
      'System Attendance',
      'system-attendance',
    ),
    _Svc(
      Icons.assignment_ind_rounded,
      const Color(0xFF6A1B9A),
      l.t('Ruhusa', 'Permissions'),
      '/teacher/permissions',
    ),
    if (t.badge('pending_permission_approvals') > 0 ||
        t.can('can_approve_permissions'))
      m(
        Icons.approval_rounded,
        orange,
        'Idhini za ruhusa',
        'Permission approvals',
        'permission-approvals',
        badge: t.badge('pending_permission_approvals'),
      ),
    if (t.can('is_student_requester'))
      m(
        Icons.child_care_rounded,
        pink,
        'Ruhusa za wanafunzi',
        'Student leave',
        'student-leave',
      ),
    // Sentinel route — shell switches to Profile tab (keeps bottom nav).
    _Svc(
      Icons.person_rounded,
      AppColors.primary,
      l.t('Wasifu wangu', 'My profile'),
      '__profile_tab__',
      pinKey: 'profile',
    ),
    // Goals & performance (HR & Goals)
    m(Icons.flag_rounded, teal, 'Malengo', 'Goals', 'goals'),
    if (t.hasDirectGoals)
      m(
        Icons.flag_circle_rounded,
        teal,
        'Malengo ya moja kwa moja',
        'Direct goals',
        'goals-direct',
      ),
    if (t.hasAssignedTasks)
      m(
        Icons.assignment_turned_in_rounded,
        teal,
        'Kazi zilizowekwa',
        'Assigned tasks',
        'goals-assigned',
      ),
    if (t.can('is_hod'))
      m(
        Icons.groups_rounded,
        teal,
        'Malengo ya idara',
        'Team goals',
        'goals-team',
      ),
    m(
      Icons.checklist_rounded,
      blue,
      'Kazi zangu (SGPM)',
      'My tasks (SGPM)',
      'sgpm',
    ),
    if (t.hasScorecard)
      m(
        Icons.insights_rounded,
        green,
        'Alama za utendaji',
        'Scorecard',
        'performance',
      ),
    // Feedback & conduct
    m(
      Icons.lightbulb_outline_rounded,
      orange,
      'Mapendekezo',
      'Suggestions',
      'suggestions',
      badge: t.badge('unread_suggestions'),
    ),
    m(
      Icons.report_outlined,
      orange,
      'Matukio',
      'Incidents',
      'incidents',
      badge: t.badge('unread_incidents'),
    ),
    _Svc(
      Icons.feedback_rounded,
      orange,
      l.t('Tuma maoni', 'Send feedback'),
      _feedbackRoute,
    ),
    m(
      Icons.emoji_people_rounded,
      pink,
      'Tathmini ya tabia',
      'Character assessment',
      'character',
    ),
    m(
      Icons.report_gmailerrorred_rounded,
      AppColors.error,
      'Ripoti mwanafunzi',
      'Report a student',
      'black-book-report',
    ),
    if (t.can('has_inventory_access'))
      m(
        Icons.inventory_rounded,
        teal,
        'Stoo (inventory)',
        'Store inventory',
        'hub-inventory',
      ),
    m(
      Icons.assignment_turned_in_rounded,
      orange,
      'Kitabu cha zamu',
      'Duty book',
      'duty-book',
    ),
    m(
      Icons.inventory_2_rounded,
      teal,
      'Maombi ya stoo',
      'Store requisitions',
      'store-requisitions',
    ),
    if (t.hasLearningPortal)
      m(
        Icons.school_rounded,
        blue,
        'Learning portal',
        'Learning portal',
        'learning-portal',
      ),
    if (t.hasPocketMoney)
      m(
        Icons.account_balance_wallet_rounded,
        green,
        'Pochi',
        'Pocket money',
        'pocket-money',
        badge: t.badge('pending_deposit_requests'),
      ),
    if (t.hasAnnouncements)
      m(
        Icons.campaign_rounded,
        orange,
        'Matangazo',
        'Announcements',
        'announcements',
        badge: t.badge('unread_announcements'),
      ),
    // Extra assigned functions (Transport, Hostel, Fees, …) from modules[].
    for (final mod in t.modules)
      if (!teacherMenuCovers(mod))
        _Svc(
          mod.icon,
          mod.color,
          mod.label,
          assignedGoRoute(mod, isTeacher: true),
          pinKey: 'mod-${mod.norm}',
        ),
  ];
}

Future<String?> showFeedbackSheet(BuildContext context) {
  final api = context.read<TeacherApi>();
  final l = context.read<LocaleProvider>();
  final msg = TextEditingController();
  var type = 'suggestion';

  String typeLabel(String v) => v == 'incident'
      ? l.t('Tukio', 'Incident')
      : l.t('Pendekezo', 'Suggestion');

  return showFormSheet(
    context: context,
    title: l.t('Tuma maoni', 'Send feedback'),
    submitLabel: l.t('Tuma', 'Send'),
    fields: (ctx, set) => [
      AppSheetField(
        label: l.t('Aina', 'Type'),
        value: typeLabel(type),
        placeholder: l.t('Chagua', 'Choose'),
        onTap: () async {
          final p = await pickFromSheet(
            context: ctx,
            title: l.t('Aina ya maoni', 'Feedback type'),
            options: [
              AppPickerOption(
                id: 'suggestion',
                label: typeLabel('suggestion'),
                icon: Icons.lightbulb_outline_rounded,
              ),
              AppPickerOption(
                id: 'incident',
                label: typeLabel('incident'),
                icon: Icons.report_outlined,
              ),
            ],
          );
          if (p != null) set(() => type = p.id);
        },
      ),
      BoardTextField(
        label: l.t('Ujumbe', 'Message'),
        controller: msg,
        maxLines: 4,
      ),
    ],
    onSubmit: () async {
      if (msg.text.trim().length < 5) {
        throw FormError(
          l.t(
            'Andika ujumbe wa angalau herufi 5',
            'Write at least 5 characters',
          ),
        );
      }
      final res = await api.sendFeedback(type: type, message: msg.text.trim());
      final server = s(res['message']);
      return server.isEmpty
          ? l.t('Asante, ujumbe umetumwa', 'Thanks, your message was sent')
          : server;
    },
  );
}

/// Teacher app shell: same chrome and bottom navigation as the parent app.
class TeacherHomeScreen extends StatefulWidget {
  final int initialTab;
  const TeacherHomeScreen({super.key, this.initialTab = 0});

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen>
    with WidgetsBindingObserver {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialTab.clamp(0, 4);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TeacherProvider>().load();
    });
  }

  @override
  void didUpdateWidget(covariant TeacherHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab.clamp(0, 4);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Capabilities can change while the app is in the background.
    if (state == AppLifecycleState.resumed) {
      context.read<TeacherProvider>().load();
      context.read<AuthProvider>().refreshCapabilities();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();

    void goHome() => setState(() => _index = 0);
    void openProfile() => setState(() => _index = 4);
    final pages = <Widget>[
      _TeacherHomeTab(
        onOpenAttendance: () => setState(() => _index = 2),
        onOpenProfile: openProfile,
      ),
      TeacherServicesScreen(
        embedded: true,
        onBack: goHome,
        onOpenProfile: openProfile,
      ),
      TeacherSystemAttendanceScreen(embedded: true, onBack: goHome),
      TeacherPermissionsScreen(embedded: true, onBack: goHome),
      // My Profile (TANGE) — bottom nav stays visible on this tab.
      TeacherProfileScreen(embedded: true, onBack: goHome),
    ];

    final nav = teacherNavSpecs(locale);

    final onAttendance = _index == 2;

    // Keep all tabs alive — remounting via KeyedSubtree caused dispose
    // races (_dependents.isEmpty) when switching to Sessions/Profile.
    final hideNav = onAttendance || RoleBottomNav.keyboardOpen(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(index: _index, children: pages),
      // Full-map attendance — no bottom nav (Back on the map returns home).
      // Keyboard open — hide the bar so it does not ride up over the field.
      bottomNavigationBar: hideNav
          ? null
          : RoleBottomNav(
              items: nav,
              index: _index,
              onTap: (i) {
                setState(() => _index = i);
                context.read<TeacherProvider>().load();
              },
            ),
    );
  }
}

/// Services grid with search, same look as the parent services tab.
class TeacherServicesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onOpenProfile;
  const TeacherServicesScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.onOpenProfile,
  });

  @override
  State<TeacherServicesScreen> createState() => _TeacherServicesScreenState();
}

class _TeacherServicesScreenState extends State<TeacherServicesScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(BuildContext context, _Svc item) {
    if (item.route == _feedbackRoute) {
      showFeedbackSheet(context).then((msg) {
        if (msg != null && context.mounted) showAppToast(context, msg);
      });
      return;
    }
    if (item.route == '__profile_tab__') {
      if (widget.onOpenProfile != null) {
        widget.onOpenProfile!();
      } else {
        context.go('/teacher?tab=4');
      }
      return;
    }
    context.push(item.route);
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final teacher = context.watch<TeacherProvider>();
    final items = _services(teacher, locale)
        .where((e) => e.label.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return AppScreenScaffold(
      title: locale.t('Huduma za mwalimu', 'Teacher services'),
      subtitle: locale.t('Menyu ya portal', 'Portal menu'),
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
                hintText: locale.t('Tafuta…', 'Search…'),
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
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: items.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.68,
              ),
              itemBuilder: (context, i) => _ServiceTile(
                item: items[i],
                delay: Duration(milliseconds: 35 * (i % 10)),
                onTap: () => _open(context, items[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  final _Svc item;
  final Duration delay;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ServiceTile({
    required this.item,
    required this.delay,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      delay: delay,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
        decoration: BoxDecoration(
          color: context.palette.chip,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _serviceIcon(item, size: 24),
            const SizedBox(height: 4),
            Text(
              item.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: context.palette.text,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scrollable services pages (4 columns × 3 rows) with page dots.
class _ServicesPager extends StatefulWidget {
  final List<_Svc> items;
  final void Function(_Svc item) onTap;
  final void Function(_Svc item)? onLongPress;
  const _ServicesPager({
    required this.items,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<_ServicesPager> createState() => _ServicesPagerState();
}

class _ServicesPagerState extends State<_ServicesPager> {
  static const _cols = 4;
  static const _rows = 3;
  static const _perPage = _cols * _rows; // 12
  static const _gap = 6.0;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final pages = (widget.items.length / _perPage).ceil().clamp(1, 99);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cellW = (width - _gap * (_cols - 1)) / _cols;
        // Compact tiles: slightly wider than tall so 3 rows sit tight.
        const aspect = 0.92;
        final cellH = cellW / aspect;
        final gridH = cellH * _rows + _gap * (_rows - 1);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: gridH,
              child: PageView.builder(
                itemCount: pages,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, page) {
                  final start = page * _perPage;
                  final slice = widget.items
                      .skip(start)
                      .take(_perPage)
                      .toList();
                  return GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: slice.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: _cols,
                          mainAxisSpacing: _gap,
                          crossAxisSpacing: _gap,
                          childAspectRatio: aspect,
                        ),
                    itemBuilder: (context, i) {
                      final item = slice[i];
                      return _ServiceTile(
                        item: item,
                        delay: Duration(milliseconds: 30 * i),
                        onTap: () => widget.onTap(item),
                        onLongPress: widget.onLongPress == null
                            ? null
                            : () => widget.onLongPress!(item),
                      );
                    },
                  );
                },
              ),
            ),
            if (pages > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pages; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page
                            ? AppColors.primary
                            : AppColors.divider,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class TeacherAllServicesScreen extends StatefulWidget {
  const TeacherAllServicesScreen({super.key});

  @override
  State<TeacherAllServicesScreen> createState() =>
      _TeacherAllServicesScreenState();
}

class _TeacherAllServicesScreenState extends State<TeacherAllServicesScreen> {
  final _q = TextEditingController();
  List<String> _pins = const [];

  @override
  void initState() {
    super.initState();
    TeacherFavorites.load().then((v) {
      if (mounted) setState(() => _pins = v);
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _open(_Svc item) {
    if (item.route == _feedbackRoute) {
      showFeedbackSheet(context).then((msg) {
        if (msg != null && mounted) showAppToast(context, msg);
      });
      return;
    }
    if (item.route == '__profile_tab__') {
      context.go('/teacher?tab=4');
      return;
    }
    context.push(item.route);
  }

  Future<void> _togglePin(_Svc item, LocaleProvider l) async {
    final next = await TeacherFavorites.toggle(item.pinKey);
    if (!mounted) return;
    setState(() => _pins = next);
    final pinned = next.contains(item.pinKey);
    showAppToast(
      context,
      pinned
          ? l.t('Imewekwa kwenye vipendwa', 'Pinned to favorites')
          : l.t('Imeondolewa kwenye vipendwa', 'Removed from favorites'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final teacher = context.watch<TeacherProvider>();
    final all = _services(teacher, l);
    final query = _q.text.trim().toLowerCase();
    final items = query.isEmpty
        ? all
        : all.where((e) => e.label.toLowerCase().contains(query)).toList();

    return AppScreenScaffold(
      title: l.t('Huduma zote', 'All services'),
      subtitle: l.t(
        'Bonyeza pin au bonyeza kwa muda ili kubandika/kuondoa (hadi 4)',
        'Tap the pin or long-press to pin/unpin (up to 4)',
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w600,
                color: context.palette.text,
              ),
              decoration: InputDecoration(
                hintText: l.t('Tafuta huduma…', 'Search services…'),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: context.palette.card,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      l.t('Hakuna matokeo', 'No results'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        color: context.palette.text,
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                    itemCount: items.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.68,
                        ),
                    itemBuilder: (_, i) {
                      final item = items[i];
                      final pinned = _pins.contains(item.pinKey);
                      return Pressable(
                        delay: Duration(milliseconds: 25 * i),
                        onTap: () => _open(item),
                        onLongPress: () => _togglePin(item, l),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                          decoration: BoxDecoration(
                            color: context.palette.chip,
                            borderRadius: BorderRadius.circular(16),
                            border: pinned
                                ? Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.45,
                                    ),
                                    width: 1.4,
                                  )
                                : null,
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                top: -6,
                                right: -6,
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  onPressed: () => _togglePin(item, l),
                                  icon: Icon(
                                    pinned
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    size: 14,
                                    color: pinned
                                        ? AppColors.primary
                                        : context.palette.muted,
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _serviceIcon(item, size: 28),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.label,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: context.palette.text,
                                      height: 1.15,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Home tab: quick actions and the services grid. The dashboard payload only feeds the notifications bell.
class _TeacherHomeTab extends StatefulWidget {
  final VoidCallback onOpenAttendance;
  final VoidCallback? onOpenProfile;
  const _TeacherHomeTab({required this.onOpenAttendance, this.onOpenProfile});

  @override
  State<_TeacherHomeTab> createState() => _TeacherHomeTabState();
}

class _TeacherHomeTabState extends State<_TeacherHomeTab> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _nextSession;
  bool _loading = true;
  Timer? _sessionTimer;
  List<String> _pins = const [];

  @override
  void initState() {
    super.initState();
    TeacherFavorites.load().then((v) {
      if (mounted) setState(() => _pins = v);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    // Refresh upcoming/live card so "upcoming" flips to "live" on time.
    _sessionTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      _refreshNextSession();
    });
  }

  List<_Svc> _orderedServices(TeacherProvider teacher, LocaleProvider locale) {
    final all = _services(teacher, locale);
    if (_pins.isEmpty) return all;
    final byKey = {for (final s in all) s.pinKey: s};
    final pinned = <_Svc>[
      for (final k in _pins)
        if (byKey.containsKey(k)) byKey[k]!,
    ];
    final rest = all.where((s) => !_pins.contains(s.pinKey)).toList();
    return [...pinned, ...rest];
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshNextSession() async {
    try {
      final sess = await context.read<TeacherApi>().sessions(week: 0);
      if (!mounted) return;
      final next = _findNextSession(asMap(sess['data'] ?? sess));
      setState(() => _nextSession = next);
      await _notifySession(next);
    } catch (_) {}
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final api = context.read<TeacherApi>();
      final res = await api.dashboard();
      Map<String, dynamic>? next;
      try {
        final sess = await api.sessions(week: 0);
        next = _findNextSession(asMap(sess['data'] ?? sess));
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
        _nextSession = next;
        _loading = false;
      });
      await _notifySession(next);
      if (!mounted) return;
      _announceNewAlerts(_alerts);
      final onDuty =
          context.read<TeacherProvider>().isOnDuty ||
          _data?['is_on_duty_today'] == true ||
          _data?['is_on_duty'] == true;
      _announceOnDutyIfNeeded(onDuty);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _notifySession(Map<String, dynamic>? next) async {
    if (next == null || !mounted) return;
    final locale = context.read<LocaleProvider>();
    final start = next['_start'] as DateTime?;
    if (start == null) return;
    await SessionAlerts.maybeNotify(
      sessionId: asInt(next['session_timetableID'] ?? next['id']),
      start: start,
      end: next['_end'] as DateTime?,
      subject: s(next['subject_name'] ?? next['subject']),
      klass: s(next['class_label'] ?? next['class_name'] ?? next['class']),
      swahili: locale.isSwahili,
    );
  }

  Map<String, dynamic>? _findNextSession(Map<String, dynamic> data) {
    final now = DateTime.now();
    Map<String, dynamic>? best;
    DateTime? bestStart;
    var bestLive = false;

    void consider(Map<String, dynamic> x, String date) {
      final start = parseEventTime(date, x['start_time']);
      if (start == null) return;
      final end =
          parseEventTime(date, x['end_time']) ??
          start.add(const Duration(minutes: 40));
      if (!end.isAfter(now)) return; // already ended
      final live = !start.isAfter(now) && end.isAfter(now);
      // Prefer live now; otherwise earliest upcoming start.
      if (best == null ||
          (live && !bestLive) ||
          (live == bestLive && start.isBefore(bestStart!))) {
        bestLive = live;
        bestStart = start;
        best = {...x, 'attendance_date': date, '_start': start, '_end': end};
      }
    }

    for (final day in asMaps(data['days'])) {
      final date = s(day['date']);
      for (final x in asMaps(day['sessions'])) {
        consider(x, date);
      }
    }
    for (final x in asMaps(data['sessions'])) {
      consider(x, s(x['date'] ?? x['attendance_date']));
    }
    return best;
  }

  String _fmtHm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// e.g. `Today · 11:40-12:40` when end is known.
  String _sessionWhen(LocaleProvider locale, DateTime start, {DateTime? end}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(start.year, start.month, start.day);
    final range = end == null
        ? _fmtHm(start)
        : '${_fmtHm(start)}-${_fmtHm(end)}';
    if (day == today) return locale.t('Leo · $range', 'Today · $range');
    if (day == today.add(const Duration(days: 1))) {
      return locale.t('Kesho · $range', 'Tomorrow · $range');
    }
    return '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')} · $range';
  }

  final Set<String> _readAlertKeys = {};
  final Set<String> _announcedAlertKeys = {};
  bool _alertsBaselineDone = false;
  bool _dutyAnnounced = false;

  List<Map<String, dynamic>> get _alerts {
    final d = _data ?? const {};
    return [
      for (final n in [
        ...asMaps(d['rejection_notifications']),
        ...asMaps(d['notifications']),
      ])
        if (!_readAlertKeys.contains(_alertKey(n)) &&
            n['is_read'] != true &&
            n['is_viewed'] != true)
          n,
    ];
  }

  void _announceNewAlerts(List<Map<String, dynamic>> alerts) {
    final fresh = <Map<String, dynamic>>[];
    for (final n in alerts) {
      final k = _alertKey(n);
      if (_announcedAlertKeys.add(k) && _alertsBaselineDone) {
        fresh.add(n);
      }
    }
    _alertsBaselineDone = true;
    if (fresh.isEmpty || !mounted) return;
    final locale = context.read<LocaleProvider>();
    final first = fresh.first;
    final title = () {
      final t = titleOf(first);
      if (t.isNotEmpty) return t;
      final msg = s(first['message']).isNotEmpty
          ? s(first['message'])
          : s(first['rejection_reason']);
      return msg.isEmpty ? locale.t('Arifa mpya', 'New notification') : msg;
    }();
    final message = () {
      final t = titleOf(first);
      final msg = s(first['message']).isNotEmpty
          ? s(first['message'])
          : s(first['rejection_reason']);
      if (t.isEmpty || msg == t) {
        return fresh.length > 1
            ? locale.t(
                '+${fresh.length - 1} zaidi',
                '+${fresh.length - 1} more',
              )
            : '';
      }
      final extra = fresh.length > 1
          ? locale.t(
              '  (+${fresh.length - 1} zaidi)',
              '  (+${fresh.length - 1} more)',
            )
          : '';
      return '$msg$extra';
    }();
    InAppNotifier.show(
      title: title,
      message: message,
      route: '/teacher',
      icon: Icons.notifications_active_rounded,
    );
    final id =
        int.tryParse('${first['notificationID'] ?? first['id']}') ??
        DateTime.now().millisecondsSinceEpoch.remainder(100000);
    LocalNotifications.show(
      id: 7200 + (id % 1000),
      title: title,
      body: message.isEmpty ? 'ShuleXpert' : message,
    );
  }

  void _announceOnDutyIfNeeded(bool onDuty) {
    if (!onDuty || _dutyAnnounced || !mounted) return;
    _dutyAnnounced = true;
    final locale = context.read<LocaleProvider>();
    final title = locale.t('Uko zamu leo', 'You are on duty today');
    final message = locale.t('Fungua kitabu cha zamu', 'Open the duty book');
    InAppNotifier.show(
      title: title,
      message: message,
      route: '/teacher/m/duty-book',
      icon: Icons.shield_rounded,
    );
    LocalNotifications.show(id: 7301, title: title, body: message);
  }

  String _alertKey(Map<String, dynamic> n) =>
      '${n['source'] ?? n['type'] ?? ''}:${n['notificationID'] ?? n['id'] ?? n['title']}';

  Future<void> _markAllAlertsRead({bool silent = false}) async {
    final locale = context.read<LocaleProvider>();
    final keys = [for (final n in _alerts) _alertKey(n)];
    if (keys.isEmpty && silent) return;
    setState(() => _readAlertKeys.addAll(keys));
    try {
      await context.read<TeacherApi>().markAllNotificationsRead();
      if (!mounted || silent) return;
      showAppToast(context, locale.t('Zote zimesomwa', 'All marked as read'));
    } catch (e) {
      if (!mounted || silent) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Widget _section(String text, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: context.palette.text,
            ),
          ),
        ),
        if (trailing != null) trailing,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final teacher = context.watch<TeacherProvider>();

    final subtitle = auth.positionName.isEmpty
        ? locale.t('Mwalimu', 'Teacher')
        : auth.positionName;

    final quick = [
      (
        Icons.my_location_outlined,
        locale.t('Mahudhurio', 'Attendance'),
        widget.onOpenAttendance,
      ),
      (
        Icons.fact_check_outlined,
        locale.t('Alama', 'Marks'),
        () => context.push('/teacher/subjects'),
      ),
      (
        Icons.assignment_ind_outlined,
        locale.t('Ruhusa', 'Permissions'),
        () => context.push('/teacher/permissions'),
      ),
    ];
    return Scaffold(
      backgroundColor: context.palette.header,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: HomeProfileBar(
              unread: _alerts.length,
              subtitle: subtitle,
              photoUrl: () {
                final fromAuth = auth.photo?.trim() ?? '';
                if (fromAuth.isNotEmpty) return fromAuth;
                final t = teacher.caps['teacher'];
                if (t is Map) {
                  final p = '${t['photo'] ?? t['image_url'] ?? ''}'.trim();
                  return p.isEmpty ? null : p;
                }
                return null;
              }(),
              onBellTap: () {
                _markAllAlertsRead(silent: true);
                context.push('/teacher/notices');
              },
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: context.palette.page,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  await teacher.load();
                  await _load();
                },
                child: ListView(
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
                    HomeQuickCard(items: quick),
                    if (!DutyHomeBannerSession.dismissed &&
                        (teacher.isOnDuty ||
                            _data?['is_on_duty_today'] == true ||
                            _data?['is_on_duty'] == true)) ...[
                      const SizedBox(height: 12),
                      Dismissible(
                        key: const ValueKey('duty-home-banner'),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) {
                          DutyHomeBannerSession.dismissed = true;
                          setState(() {});
                        },
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B5E20),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                        child: Material(
                          color: const Color(0xFF2E7D32),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: () => context.push('/teacher/m/duty-book'),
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
                                    Icons.shield_rounded,
                                    size: 17,
                                    color: Colors.white.withValues(alpha: 0.95),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      locale.t(
                                        'Uko zamu leo',
                                        'You are on duty today',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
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
                                      locale.t('Fungua', 'Open'),
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF2E7D32),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_nextSession != null) ...[
                      const SizedBox(height: 12),
                      Builder(
                        builder: (_) {
                          final start = _nextSession!['_start'] as DateTime;
                          final end = _nextSession!['_end'] as DateTime?;
                          final now = DateTime.now();
                          final live =
                              !start.isAfter(now) &&
                              (end == null || end.isAfter(now));
                          final subject = s(
                            _nextSession!['subject_name'] ??
                                _nextSession!['subject'],
                          );
                          final klass = s(
                            _nextSession!['class_label'] ??
                                _nextSession!['class_name'] ??
                                _nextSession!['class'],
                          );
                          final when = _sessionWhen(locale, start, end: end);
                          return HomeSessionHero(
                            title: live
                                ? locale.t(
                                    'Kipindi kinaendelea',
                                    'Session live now',
                                  )
                                : locale.t(
                                    'Kipindi kinakuja',
                                    'Upcoming session',
                                  ),
                            subtitle: [
                              subject,
                              klass,
                            ].where((e) => e.isNotEmpty).join(' · '),
                            // Keep top-right clear; day + clock sit in the chip.
                            detail: '',
                            actionLabel: live
                                ? locale.t(
                                    'Chukua mahudhurio',
                                    'Take attendance',
                                  )
                                : locale.t('Fungua kipindi', 'Open session'),
                            icon: live
                                ? Icons.play_circle_fill_rounded
                                : Icons.schedule_rounded,
                            color: live
                                ? const Color(0xFF2E7D32)
                                : AppColors.primary,
                            trailing: live
                                ? CountdownChip(
                                    start: start,
                                    end: end,
                                    onDark: true,
                                  )
                                : _SessionWhenChip(label: when),
                            onAction: () {
                              final id = asInt(
                                _nextSession!['session_timetableID'] ??
                                    _nextSession!['id'],
                              );
                              if (id == null) {
                                context.push('/teacher/sessions');
                                return;
                              }
                              context.push(
                                '/teacher/attendance',
                                extra: {
                                  ..._nextSession!,
                                  'session_timetableID': id,
                                  'attendance_date': s(
                                    _nextSession!['attendance_date'],
                                  ),
                                },
                              );
                            },
                          );
                        },
                      ),
                    ],
                    // Academic attention: compact colored status banners
                    // (distinct color & icon per status, matching session/meeting banners).
                    if (teacher.badge('pending_result_approvals') > 0) ...[
                      const SizedBox(height: 12),
                      Builder(
                        builder: (_) {
                          final n = teacher.badge('pending_result_approvals');
                          final urgent = n >= 5;
                          return _AcademicStatusBanner(
                            color: urgent
                                ? const Color(0xFFC62828)
                                : const Color(0xFF00897B),
                            icon: urgent
                                ? Icons.priority_high_rounded
                                : Icons.verified_rounded,
                            title: urgent
                                ? locale.t(
                                    'Idhini ya haraka',
                                    'Urgent approval',
                                  )
                                : locale.t(
                                    'Mahitaji ya hatua',
                                    'Needs attention',
                                  ),
                            subtitle: locale.t(
                              '$n matokeo yanayosubiri idhini yako',
                              '$n results awaiting your approval',
                            ),
                            actionLabel: locale.t('Kagua', 'Review'),
                            onTap: () =>
                                context.push('/teacher/exams/result-approvals'),
                          );
                        },
                      ),
                    ],
                    if (teacher.badge('pending_paper_approvals') > 0) ...[
                      const SizedBox(height: 10),
                      Builder(
                        builder: (_) {
                          final n = teacher.badge('pending_paper_approvals');
                          final urgent = n >= 5;
                          return _AcademicStatusBanner(
                            color: urgent
                                ? const Color(0xFFD84315)
                                : const Color(0xFFEF6C00),
                            icon: urgent
                                ? Icons.warning_amber_rounded
                                : Icons.description_rounded,
                            title: urgent
                                ? locale.t(
                                    'Karatasi za haraka',
                                    'Urgent papers pending',
                                  )
                                : locale.t(
                                    'Karatasi zinazosubiri',
                                    'Papers pending',
                                  ),
                            subtitle: locale.t(
                              '$n karatasi zinahitaji idhini',
                              '$n papers need approval',
                            ),
                            actionLabel: locale.t('Fungua', 'Open'),
                            onTap: () =>
                                context.push('/teacher/exams/approvals'),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 6),
                    _section(
                      locale.t('Huduma', 'Services'),
                      trailing: TextButton(
                        onPressed: () async {
                          await context.push('/teacher/services');
                          final v = await TeacherFavorites.load();
                          if (mounted) setState(() => _pins = v);
                        },
                        child: Text(
                          locale.t('Angalia zote', 'See all'),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            color: context.palette.text,
                          ),
                        ),
                      ),
                    ),
                    _ServicesPager(
                      items: _orderedServices(teacher, locale),
                      onTap: (item) {
                        if (item.route == _feedbackRoute) {
                          showFeedbackSheet(context).then((msg) {
                            if (msg != null && context.mounted) {
                              showAppToast(context, msg);
                            }
                          });
                          return;
                        }
                        if (item.route == '__profile_tab__') {
                          widget.onOpenProfile?.call();
                          return;
                        }
                        context.push(item.route);
                      },
                      onLongPress: (item) async {
                        final next = await TeacherFavorites.toggle(item.pinKey);
                        if (!mounted) return;
                        setState(() => _pins = next);
                        final pinned = next.contains(item.pinKey);
                        showAppToast(
                          context,
                          pinned
                              ? locale.t(
                                  'Imewekwa kwenye vipendwa',
                                  'Pinned to favorites',
                                )
                              : locale.t(
                                  'Imeondolewa kwenye vipendwa',
                                  'Removed from favorites',
                                ),
                        );
                      },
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

/// Compact colored status banner matching the Board meeting / Hostel roll-call
/// banners, with distinct color, icon, and action per academic approval status.
class _AcademicStatusBanner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  const _AcademicStatusBanner({
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          child: Row(
            children: [
              Icon(icon, size: 20, color: Colors.white.withValues(alpha: 0.95)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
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
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 30,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  actionLabel,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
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

/// Clean day + clock chip for upcoming session (e.g. Tomorrow · 08:00-09:20).
class _SessionWhenChip extends StatelessWidget {
  final String label;

  const _SessionWhenChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.event_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
