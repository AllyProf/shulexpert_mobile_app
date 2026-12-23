import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../dashboard/presentation/dashboard_screen.dart';
import '../../parent/data/parent_provider.dart';
import '../../notices/presentation/notices_screen.dart';
import '../../parent/presentation/parent_payments_screen.dart';
import '../../parent/presentation/parent_services_screen.dart';
import '../../profile/presentation/account_screen.dart';
import 'role_bottom_nav.dart';

class MainShell extends StatefulWidget {
  final int initialTab;

  const MainShell({super.key, this.initialTab = 0});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  late int _index = widget.initialTab.clamp(0, 4);

  void _goHome() => setState(() => _index = 0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _parent = context.read<ParentProvider>()..startAutoRefresh();
    });
  }

  ParentProvider? _parent;

  @override
  void dispose() {
    _parent?.stopAutoRefresh();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<ParentProvider>().loadNotifications(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final unread = context.watch<ParentProvider>().unread;
    final pages = [
      const DashboardScreen(),
      ParentServicesScreen(embedded: true, onBack: _goHome),
      ParentPaymentsScreen(embedded: true, onBack: _goHome),
      NoticesScreen(embedded: true, onBack: _goHome),
      AccountScreen(embedded: true, onBack: _goHome),
    ];
    final nav = [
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

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
        items: nav,
        index: _index,
        onTap: (i) {
          setState(() => _index = i);
          final parent = context.read<ParentProvider>();
          if (i == 2) {
            // Pay tab — clear fee/payment badges.
            parent.markFeesRead();
          } else if (i == 3) {
            // Alerts tab — clear header + nav notification badges.
            parent.markAllRead();
          } else {
            parent.loadNotifications(silent: true);
          }
        },
      ),
    );
  }
}
