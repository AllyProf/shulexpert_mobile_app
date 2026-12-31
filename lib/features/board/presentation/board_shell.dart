import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/board_provider.dart';

List<NavSpec> boardNavSpecs(LocaleProvider locale, int unread) => [
  NavSpec(Icons.home_rounded, locale.t('Nyumbani', 'Home')),
  NavSpec(Icons.apps_rounded, locale.t('Huduma', 'Services')),
  NavSpec(
    Icons.mail_rounded,
    locale.t('Ujumbe', 'Messages'),
    center: true,
    badge: unread,
  ),
  NavSpec(Icons.event_outlined, locale.t('Mikutano', 'Meetings')),
  NavSpec(Icons.person_outline_rounded, locale.t('Akaunti', 'Account')),
];

void goBoardTab(BuildContext context, int i) {
  context.go('/board?tab=$i');
  context.read<BoardProvider>().refreshUnread();
}

/// Persistent board chrome: keeps [RoleBottomNav] while nested `/board/...`
/// module screens are pushed on top of the home tabs.
class BoardShell extends StatefulWidget {
  final Widget child;
  const BoardShell({super.key, required this.child});

  @override
  State<BoardShell> createState() => _BoardShellState();
}

class _BoardShellState extends State<BoardShell> with WidgetsBindingObserver {
  BoardProvider? _board;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _board = context.read<BoardProvider>()
        ..loadProfile()
        ..startAutoRefresh();
    });
  }

  @override
  void dispose() {
    _board?.stopAutoRefresh();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<BoardProvider>().refreshUnread();
    }
  }

  int _navIndex(GoRouterState state) {
    final path = state.uri.path;
    if (path == '/board') {
      return (int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0).clamp(
        0,
        4,
      );
    }
    if (path.startsWith('/board/messages')) return 2;
    if (path.startsWith('/board/meetings')) return 3;
    // Minutes, documents, members, resolutions, committees, action-items…
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final board = context.watch<BoardProvider>();
    final routerState = GoRouterState.of(context);
    final index = _navIndex(routerState);

    final nav = boardNavSpecs(locale, board.unreadMessages);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: RoleNavInset(
        active: !RoleBottomNav.keyboardOpen(context),
        child: widget.child,
      ),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
              items: nav,
              index: index,
              onTap: (i) => goBoardTab(context, i),
            ),
    );
  }
}
