import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../services/app_lock_service.dart';
import '../theme/app_theme.dart';
import '../../features/auth/data/auth_provider.dart';

/// Blocks the UI with a fingerprint unlock sheet when the app is locked.
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  @override
  void initState() {
    super.initState();
    AppLockService.instance.init();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lock = AppLockService.instance;
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final show = auth.isAuthenticated && lock.isLocked;
        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                lock.bumpActivity();
                lock.checkIdle();
              },
              child: widget.child,
            ),
            if (show)
              Positioned.fill(
                child: Material(
                  color: AppColors.primary,
                  child: SafeArea(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.lock_rounded,
                          color: Colors.white,
                          size: 56,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          context.watch<LocaleProvider>().t(
                            'Programu imefungwa',
                            'App locked',
                          ),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.watch<LocaleProvider>().t(
                            'Tumia alama ya kidole kufungua',
                            'Use fingerprint to unlock',
                          ),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: 28),
                        FilledButton.icon(
                          onPressed: () async {
                            final l = context.read<LocaleProvider>();
                            await lock.unlock(
                              reason: l.t(
                                'Fungua ShuleXpert',
                                'Unlock ShuleXpert',
                              ),
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 14,
                            ),
                          ),
                          icon: const Icon(Icons.fingerprint_rounded),
                          label: Text(
                            context.watch<LocaleProvider>().t(
                              'Fungua',
                              'Unlock',
                            ),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
