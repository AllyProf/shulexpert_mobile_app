import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/teacher_provider.dart';

List<NavSpec> teacherNavSpecs(LocaleProvider locale) => [
      NavSpec(Icons.home_rounded, locale.t('Nyumbani', 'Home')),
      NavSpec(Icons.apps_rounded, locale.t('Huduma', 'Services')),
      NavSpec(
        Icons.qr_code_2_rounded,
        locale.t('Mahudhurio', 'Attendance'),
        center: true,
        centerAsset: 'assets/images/qr_code_animation_transparent.gif',
      ),
      NavSpec(Icons.assignment_ind_outlined, locale.t('Ruhusa', 'Permissions')),
      NavSpec(Icons.person_outline_rounded, locale.t('Wasifu', 'Profile')),
    ];

void goTeacherTab(BuildContext context, int i) {
  context.go('/teacher?tab=$i');
  context.read<TeacherProvider>().load();
}

/// Persistent teacher chrome for nested `/teacher/...` module screens.
/// Home (`/teacher`) keeps its own nav so attendance can hide it.
class TeacherShell extends StatelessWidget {
  final Widget child;
  const TeacherShell({super.key, required this.child});

  int _navIndex(GoRouterState state) {
    final path = state.uri.path;
    if (path == '/teacher') {
      return (int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0)
          .clamp(0, 4);
    }
    if (path.startsWith('/teacher/permissions')) return 3;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final state = GoRouterState.of(context);
    final onHome = state.uri.path == '/teacher';

    final hideNav = onHome || RoleBottomNav.keyboardOpen(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: RoleNavInset(active: !hideNav, child: child),
      bottomNavigationBar: hideNav
          ? null
          : RoleBottomNav(
              items: teacherNavSpecs(locale),
              index: _navIndex(state),
              onTap: (i) => goTeacherTab(context, i),
            ),
    );
  }
}
