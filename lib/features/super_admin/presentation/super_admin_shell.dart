import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/super_admin_provider.dart';

List<NavSpec> superAdminNavSpecs(
  LocaleProvider locale, {
  int unread = 0,
  int pending = 0,
  int tickets = 0,
}) =>
    [
      NavSpec(Icons.home_rounded, locale.t('Nyumbani', 'Home')),
      NavSpec(
        Icons.support_agent_rounded,
        locale.t('Tiketi', 'Tickets'),
        badge: tickets,
      ),
      NavSpec(
        Icons.mail_rounded,
        locale.t('Maswali', 'Inquiries'),
        center: true,
      ),
      NavSpec(
        Icons.domain_add_rounded,
        locale.t('Maombi', 'Requests'),
        badge: pending,
      ),
      NavSpec(Icons.person_outline_rounded, locale.t('Akaunti', 'Account')),
    ];

void goSuperAdminTab(BuildContext context, int i) {
  context.go('/super-admin?tab=$i');
  context.read<SuperAdminProvider>().refreshUnread();
}

class SuperAdminShell extends StatefulWidget {
  final Widget child;
  const SuperAdminShell({super.key, required this.child});

  @override
  State<SuperAdminShell> createState() => _SuperAdminShellState();
}

class _SuperAdminShellState extends State<SuperAdminShell>
    with WidgetsBindingObserver {
  SuperAdminProvider? _sa;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _sa = context.read<SuperAdminProvider>()
        ..refreshUnread()
        ..startAutoRefresh();
    });
  }

  @override
  void dispose() {
    _sa?.stopAutoRefresh();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<SuperAdminProvider>().refreshUnread();
    }
  }

  int _navIndex(GoRouterState state) {
    final path = state.uri.path;
    if (path == '/super-admin') {
      return (int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0)
          .clamp(0, 4);
    }
    if (path.startsWith('/super-admin/tickets')) return 1;
    if (path.startsWith('/super-admin/inquiries')) return 2;
    if (path.startsWith('/super-admin/school-requests')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final sa = context.watch<SuperAdminProvider>();
    final state = GoRouterState.of(context);
    final path = state.uri.path;
    final onHome = path == '/super-admin';
    final hideNav = onHome || RoleBottomNav.keyboardOpen(context);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: RoleNavInset(active: !hideNav, child: widget.child),
      bottomNavigationBar: hideNav
          ? null
          : RoleBottomNav(
              items: superAdminNavSpecs(
                locale,
                pending: sa.pendingRequests,
                tickets: sa.openTickets,
              ),
              index: _navIndex(state),
              onTap: (i) => goSuperAdminTab(context, i),
            ),
    );
  }
}
