import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../features/shell/presentation/role_bottom_nav.dart';
import '../theme/app_theme.dart';

/// Shared red header + themed sheet used across feature screens.
class AppScreenScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget>? actions;
  final bool showBack;
  final Widget? bottomBar;
  final Widget? floatingActionButton;
  final VoidCallback? onBack;

  const AppScreenScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions,
    this.showBack = true,
    this.bottomBar,
    this.floatingActionButton,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    // Show back whenever the route can pop, or a custom handler was provided.
    final canGoBack = onBack != null || context.canPop();
    final backVisible = showBack && canGoBack;
    final palette = context.palette;
    final isDark = palette.isDark;
    final isRoleNav = bottomBar is RoleBottomNav;
    final hideRoleNav = isRoleNav && RoleBottomNav.keyboardOpen(context);
    final liftAboveNav =
        bottomBar != null && !isRoleNav && RoleNavInset.activeOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: palette.page,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: palette.header,
        // Role nav stays docked; hide it while the IME is open so it cannot
        // ride up. Form action bars still resize above the keyboard.
        resizeToAvoidBottomInset: !isRoleNav,
        floatingActionButton: floatingActionButton,
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(backVisible ? 4 : 16, 4, 8, 14),
                child: Row(
                  children: [
                    if (backVisible)
                      IconButton(
                        onPressed:
                            onBack ??
                            () {
                              if (context.canPop()) context.pop();
                            },
                        icon: const Icon(
                          Icons.arrow_back_ios_new,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                        ],
                      ),
                    ),
                    ...?actions,
                  ],
                ),
              ),
            ),
            Expanded(
              child: Material(
                color: palette.page,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                clipBehavior: Clip.antiAlias,
                child: body,
              ),
            ),
            if (bottomBar != null && !hideRoleNav)
              ColoredBox(
                color: palette.card,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: liftAboveNav ? RoleNavInset.overhang : 0,
                  ),
                  child: bottomBar!,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
