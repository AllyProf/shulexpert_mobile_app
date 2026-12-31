import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../services/app_lock_service.dart';
import '../../features/auth/data/auth_provider.dart';
import '../../features/splash/presentation/splash_screen.dart';

/// Quiet lock: dim the app and prompt fingerprint immediately — no extra screen.
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  bool _prompting = false;

  @override
  void initState() {
    super.initState();
    AppLockService.instance.init();
    AppLockService.instance.addListener(_onLock);
    SplashStatus.instance.addListener(_onLock);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onLock());
  }

  @override
  void dispose() {
    AppLockService.instance.removeListener(_onLock);
    SplashStatus.instance.removeListener(_onLock);
    super.dispose();
  }

  void _onLock() {
    if (!mounted) return;
    if (SplashStatus.instance.active) return;
    final auth = context.read<AuthProvider>();
    final lock = AppLockService.instance;
    if (auth.isAuthenticated && lock.isLocked) {
      _promptUnlock();
    }
  }

  Future<void> _promptUnlock() async {
    if (_prompting || !mounted) return;
    _prompting = true;
    final l = context.read<LocaleProvider>();
    await AppLockService.instance.unlock(
      reason: l.t('Fungua ShuleXpert', 'Unlock ShuleXpert'),
    );
    if (mounted) setState(() => _prompting = false);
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
                child: GestureDetector(
                  onTap: _prompting ? null : _promptUnlock,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45),
                    child: const Center(
                      child: Icon(
                        Icons.fingerprint_rounded,
                        color: Colors.white,
                        size: 56,
                      ),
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
