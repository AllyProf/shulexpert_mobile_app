import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_auth_service.dart';

/// Locks the app after [idleTimeout] of no interaction when fingerprint is on.
class AppLockService extends ChangeNotifier with WidgetsBindingObserver {
  static final instance = AppLockService._();
  AppLockService._();

  static const idleTimeout = Duration(minutes: 3);

  bool _locked = false;
  bool _enabled = false;
  DateTime _lastActive = DateTime.now();
  bool _observing = false;

  bool get isLocked => _locked && _enabled;
  bool get isEnabled => _enabled;

  Future<void> init() async {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    final prefs = await SharedPreferences.getInstance();
    final wantLock = prefs.getBool('app_lock_enabled') ?? false;
    final bioOn = await BiometricAuthService.instance.isEnabled();
    _enabled = wantLock && bioOn;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('app_lock_enabled', value);
    final bioOn = await BiometricAuthService.instance.isEnabled();
    _enabled = value && bioOn;
    if (!_enabled) _locked = false;
    notifyListeners();
  }

  void bumpActivity() {
    _lastActive = DateTime.now();
  }

  void checkIdle() {
    if (!_enabled || _locked) return;
    if (DateTime.now().difference(_lastActive) >= idleTimeout) {
      _locked = true;
      notifyListeners();
    }
  }

  Future<bool> unlock({required String reason}) async {
    final ok = await BiometricAuthService.instance.authenticate(reason: reason);
    if (ok) {
      _locked = false;
      _lastActive = DateTime.now();
      notifyListeners();
    }
    return ok;
  }

  void lockNow() {
    if (!_enabled) return;
    _locked = true;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      checkIdle();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Pause starts the idle clock from now.
      _lastActive = DateTime.now();
    }
  }

  @override
  void dispose() {
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    super.dispose();
  }
}
