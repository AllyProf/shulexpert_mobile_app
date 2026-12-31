import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../shell/presentation/role_bottom_nav.dart';

List<NavSpec> staffNavSpecs(LocaleProvider l) => [
      NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
      NavSpec(Icons.apps_rounded, l.t('Huduma', 'Services')),
      NavSpec(
        Icons.qr_code_2_rounded,
        l.t('Mahudhurio', 'Attendance'),
        center: true,
        centerAsset: 'assets/images/qr_code_animation_transparent.gif',
      ),
      NavSpec(Icons.lightbulb_outline_rounded, l.t('Maoni', 'Feedback')),
      NavSpec(Icons.person_outline_rounded, l.t('Wasifu', 'Profile')),
    ];

void goStaffTab(BuildContext context, int i) {
  if (i == 2) {
    context.push('/staff/system-attendance');
    return;
  }
  context.go('/staff?tab=$i');
}

/// Keeps staff bottom nav on assigned-function pages (Transport, Hostel, …).
/// Staff home draws its own bar, so this one is hidden there.
class StaffShell extends StatelessWidget {
  final Widget child;
  const StaffShell({super.key, required this.child});

  int _navIndex(GoRouterState state) {
    final path = state.uri.path;
    if (path == '/staff') {
      return (int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0)
          .clamp(0, 4);
    }
    if (path.startsWith('/staff/feedback')) return 3;
    if (path == '/account') return 4;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final state = GoRouterState.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: RoleNavInset(
        active: !RoleBottomNav.keyboardOpen(context),
        child: child,
      ),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
              items: staffNavSpecs(locale),
              index: _navIndex(state),
              onTap: (i) => goStaffTab(context, i),
            ),
    );
  }
}
