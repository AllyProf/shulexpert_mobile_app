import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../shell/presentation/role_bottom_nav.dart';

List<NavSpec> transportNavSpecs(LocaleProvider l) => [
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

void goTransportTab(BuildContext context, int i) {
  if (i == 2) {
    context.go('/transport/boarding');
    return;
  }
  context.go('/transport?tab=$i');
}

/// Keeps Transport bottom nav on boarding, students, trips, map, reports.
/// Home (`/transport`) draws its own nav so this bar is hidden there.
class TransportShell extends StatelessWidget {
  final Widget child;
  const TransportShell({super.key, required this.child});

  int _navIndex(GoRouterState state) {
    final path = state.uri.path;
    if (path == '/transport') {
      return (int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0)
          .clamp(0, 4);
    }
    if (path.startsWith('/transport/services') ||
        path.startsWith('/transport/students') ||
        path.startsWith('/transport/tracking') ||
        path.startsWith('/transport/reports')) {
      return 1;
    }
    if (path.startsWith('/transport/boarding')) return 2;
    if (path.startsWith('/transport/trips')) return 3;
    if (path.startsWith('/transport/tracking') ||
        path.startsWith('/transport/reports')) {
      return 0;
    }
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final state = GoRouterState.of(context);
    final onHome = state.uri.path == '/transport';

    final hideNav = onHome || RoleBottomNav.keyboardOpen(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: RoleNavInset(active: !hideNav, child: child),
      bottomNavigationBar: hideNav
          ? null
          : RoleBottomNav(
              items: transportNavSpecs(locale),
              index: _navIndex(state),
              onTap: (i) => goTransportTab(context, i),
            ),
    );
  }
}
