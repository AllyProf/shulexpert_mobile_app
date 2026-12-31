import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../auth/data/auth_provider.dart';
import '../../auth/data/user_role.dart';
import '../../board/data/board_provider.dart';
import '../../board/presentation/board_shell.dart';
import '../../parent/data/parent_provider.dart';
import '../../staff/presentation/staff_shell.dart';
import '../../super_admin/data/super_admin_provider.dart';
import '../../super_admin/presentation/super_admin_shell.dart';
import '../../teacher/presentation/teacher_shell.dart';
import '../../transport/presentation/transport_shell.dart';
import 'role_bottom_nav.dart';

List<NavSpec> parentNavSpecs(LocaleProvider locale, int unread) => [
  NavSpec(Icons.home_rounded, locale.t('Nyumbani', 'Home')),
  NavSpec(Icons.apps_rounded, locale.t('Huduma', 'Services')),
  NavSpec(Icons.payments_rounded, locale.t('Lipa', 'Pay'), center: true),
  NavSpec(
    Icons.notifications_outlined,
    locale.t('Arifa', 'Alerts'),
    badge: unread,
  ),
  NavSpec(Icons.person_outline_rounded, locale.t('Akaunti', 'Account')),
];

List<NavSpec> watchmanNavSpecs(LocaleProvider l) => [
  NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
  NavSpec(Icons.apps_rounded, l.t('Huduma', 'Services')),
  NavSpec(
    Icons.person_add_alt_1_rounded,
    l.t('Sajili', 'Register'),
    center: true,
  ),
  NavSpec(Icons.badge_outlined, l.t('Wageni', 'Visitors')),
  NavSpec(Icons.person_outline_rounded, l.t('Wasifu', 'Profile')),
];

List<NavSpec> hostelNavSpecs(LocaleProvider l) => [
  NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
  NavSpec(Icons.fact_check_outlined, l.t('Mahudhurio', 'Roll Call')),
  NavSpec(Icons.medical_services_rounded, l.t('Mgonjwa', 'Sick'), center: true),
  NavSpec(Icons.local_hospital_outlined, l.t('Wagonjwa', 'Sick Bay')),
  NavSpec(Icons.person_outline_rounded, l.t('Wasifu', 'Profile')),
];

/// Shared chrome for routes every role can open (alerts, account, notices,
/// parent modules, hostel / watchman sub-pages). Draws the signed-in role's
/// bottom nav; tabs jump back to that role's home.
class ParentShell extends StatelessWidget {
  final Widget child;
  const ParentShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (!auth.isAuthenticated) return child;
    final locale = context.watch<LocaleProvider>();
    final path = GoRouterState.of(context).uri.path;
    final onAccount = path.startsWith('/account');

    late final List<NavSpec> items;
    late final int index;
    late final void Function(int) onTap;

    switch (auth.role) {
      case UserRole.parent:
        items = parentNavSpecs(
          locale,
          context.select<ParentProvider, int>((p) => p.unread),
        );
        index = _parentIndex(path);
        onTap = (i) => context.go('/home?tab=$i');
      case UserRole.teacher:
      case UserRole.academic:
        items = teacherNavSpecs(locale);
        index = onAccount ? 4 : 1;
        onTap = (i) => goTeacherTab(context, i);
      case UserRole.board:
        items = boardNavSpecs(
          locale,
          context.select<BoardProvider, int>((b) => b.unreadMessages),
        );
        index = onAccount ? 4 : 1;
        onTap = (i) => goBoardTab(context, i);
      case UserRole.watchman:
        items = watchmanNavSpecs(locale);
        index = path.startsWith('/watchman/visitors')
            ? 3
            : onAccount
            ? 4
            : 1;
        onTap = (i) => context.go('/watchman?tab=$i');
      case UserRole.hostel:
        items = hostelNavSpecs(locale);
        index = path.startsWith('/hostel/rollcall')
            ? 1
            : path.startsWith('/hostel/sick')
            ? 3
            : onAccount
            ? 4
            : 0;
        onTap = (i) => context.go('/hostel?tab=$i');
      case UserRole.transport:
        items = transportNavSpecs(locale);
        index = onAccount ? 4 : 1;
        onTap = (i) => goTransportTab(context, i);
      case UserRole.staff:
        items = staffNavSpecs(locale);
        index = onAccount ? 4 : 1;
        onTap = (i) => goStaffTab(context, i);
      case UserRole.superAdmin:
        final sa = context.watch<SuperAdminProvider>();
        items = superAdminNavSpecs(
          locale,
          pending: sa.pendingRequests,
          tickets: sa.openTickets,
        );
        index = onAccount ? 4 : 0;
        onTap = (i) => goSuperAdminTab(context, i);
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: RoleNavInset(
        active: !RoleBottomNav.keyboardOpen(context),
        child: child,
      ),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(items: items, index: index, onTap: onTap),
    );
  }

  static int _parentIndex(String path) {
    if (path.startsWith('/parent-payments') || path.startsWith('/fees')) {
      return 2;
    }
    if (path.startsWith('/notices') ||
        path.startsWith('/parent-announcements')) {
      return 3;
    }
    if (path.startsWith('/account')) return 4;
    return 1;
  }
}
