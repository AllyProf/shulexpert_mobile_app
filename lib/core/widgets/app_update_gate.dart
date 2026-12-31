import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/auth/data/auth_provider.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../l10n/locale_provider.dart';
import '../services/app_lock_service.dart';
import '../theme/app_theme.dart';
import 'in_app_notifier.dart';

class AppUpdateInfo {
  final int versionCode;
  final bool required;

  const AppUpdateInfo({required this.versionCode, this.required = false});

  static AppUpdateInfo? fromMap(Map<dynamic, dynamic>? data) {
    if (data == null || data['available'] != true) return null;
    return AppUpdateInfo(
      versionCode: (data['versionCode'] as num?)?.toInt() ?? 0,
      required: ((data['priority'] as num?)?.toInt() ?? 0) >= 4,
    );
  }
}

class AppUpdateGate extends StatefulWidget {
  final Widget child;
  const AppUpdateGate({super.key, required this.child});

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('shule_xpert/app_update');
  AppUpdateInfo? _pending;
  int? _dismissedVersion;
  bool _checking = false;
  bool _showing = false;
  DateTime? _lastCheck;
  Timer? _timer;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (!_supported) return;
    WidgetsBinding.instance.addObserver(this);
    SplashStatus.instance.addListener(_onReady);
    AppLockService.instance.addListener(_onReady);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check();
    });
    _timer = Timer.periodic(const Duration(hours: 6), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _check();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _showing) return;
    final last = _lastCheck;
    if (last == null ||
        DateTime.now().difference(last) >= const Duration(hours: 1)) {
      _check();
    }
  }

  void _onReady() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showPending();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _check() async {
    if (!mounted || _checking || _showing) return;
    _checking = true;
    try {
      final data = await _channel
          .invokeMapMethod<dynamic, dynamic>('check')
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      _lastCheck = DateTime.now();
      final info = AppUpdateInfo.fromMap(data);
      _pending =
          info != null &&
              (info.required || info.versionCode != _dismissedVersion)
          ? info
          : null;
      _showPending();
    } catch (_) {
      // Update checks are optional when the device is offline or Google Play
      // is unavailable.
    } finally {
      _checking = false;
    }
  }

  Future<void> _showPending() async {
    final info = _pending;
    if (!mounted || info == null || _showing) return;
    if (SplashStatus.instance.active) return;
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated && AppLockService.instance.isLocked) return;
    final nav = appNavigatorKey.currentContext;
    if (nav == null || !nav.mounted) return;

    _showing = true;
    _pending = null;
    try {
      await showDialog<void>(
        context: nav,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (_) => AppUpdateDialog(info: info, onUpdate: _startUpdate),
      );
      _dismissedVersion = info.versionCode;
    } finally {
      _showing = false;
    }
  }

  Future<bool> _startUpdate() async {
    try {
      final status = await _channel.invokeMethod<String>('start');
      if (status == 'accepted' || status == 'cancelled') return true;
      if (status == 'busy') return true;
    } catch (_) {
      // Fall back to the Play Store listing.
    }
    try {
      return await launchUrl(
        Uri.parse(
          'https://play.google.com/store/apps/details?id=com.shulexpert.shule_xpert',
        ),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    if (_supported) {
      WidgetsBinding.instance.removeObserver(this);
      SplashStatus.instance.removeListener(_onReady);
      AppLockService.instance.removeListener(_onReady);
      _timer?.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;
  final Future<bool> Function() onUpdate;

  const AppUpdateDialog({
    super.key,
    required this.info,
    required this.onUpdate,
  });

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _update() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await widget.onUpdate();
    if (!mounted) return;
    if (ok && !widget.info.required) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final required = widget.info.required;
    return PopScope(
      canPop: !required && !_busy,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: .1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.system_update_rounded,
            color: AppColors.primary,
            size: 28,
          ),
        ),
        title: Text(
          l.t('Sasisho jipya lipo', 'Update available'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              required
                  ? l.t(
                      'Toleo jipya la ShuleXpert linapatikana. Sasisha programu ili kuendelea kuitumia.',
                      'A new version of ShuleXpert is available. Update the app to continue using it.',
                    )
                  : l.t(
                      'Toleo jipya la ShuleXpert linapatikana kwenye Google Play. Sasisha sasa ili kupata vipengele vipya na maboresho.',
                      'A new version of ShuleXpert is available on Google Play. Update now to get the latest features and improvements.',
                    ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 14,
                height: 1.4,
              ),
            ),
            if (_failed) ...[
              const SizedBox(height: 12),
              Text(
                l.t(
                  'Imeshindwa kufungua sasisho. Jaribu tena.',
                  'Unable to open the update. Please try again.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.primary, fontSize: 13),
              ),
            ],
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          if (!required)
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: Text(l.t('Baadaye', 'Later')),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: _busy ? null : _update,
            child: Text(l.t('Sasisha sasa', 'Update now')),
          ),
        ],
      ),
    );
  }
}
