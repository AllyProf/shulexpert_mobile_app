import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class BiometricCredentials {
  final String email;
  final String password;

  const BiometricCredentials({required this.email, required this.password});
}

enum BioAuthFail {
  cancelled,
  notAvailable,
  notEnrolled,
  lockedOut,
  other,
}

class BioAuthResult {
  final bool ok;
  final BioAuthFail? fail;
  final String? detail;

  const BioAuthResult.success() : ok = true, fail = null, detail = null;
  const BioAuthResult.fail(this.fail, [this.detail]) : ok = false;
}

/// Thin wrapper around local_auth + secure storage for quick login.
class BiometricAuthService {
  BiometricAuthService._();
  static final instance = BiometricAuthService._();

  final _auth = LocalAuthentication();
  final _storage = const FlutterSecureStorage();

  static const _enabledKey = 'biometric_enabled';
  static const _emailKey = 'biometric_email';
  static const _passwordKey = 'biometric_password';

  Future<bool> isAvailable() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      return canCheck || supported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isEnabled() async {
    final v = await _storage.read(key: _enabledKey);
    return v == '1';
  }

  Future<bool> authenticate({required String reason}) async {
    final result = await authenticateDetailed(reason: reason);
    return result.ok;
  }

  /// Prompts for biometrics (device PIN allowed as fallback).
  Future<BioAuthResult> authenticateDetailed({required String reason}) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        return const BioAuthResult.fail(BioAuthFail.notAvailable);
      }

      // Always allow device credential fallback — Samsung and others often
      // report empty biometric lists even when a fingerprint is enrolled.
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
          sensitiveTransaction: false,
        ),
      );
      if (ok) return const BioAuthResult.success();
      return const BioAuthResult.fail(BioAuthFail.cancelled);
    } on PlatformException catch (e) {
      debugPrint('BiometricAuth: ${e.code} ${e.message}');
      final fail = switch (e.code) {
        'NotAvailable' => BioAuthFail.notAvailable,
        'NotEnrolled' => BioAuthFail.notEnrolled,
        'PasscodeNotSet' => BioAuthFail.notEnrolled,
        'LockedOut' || 'PermanentlyLockedOut' => BioAuthFail.lockedOut,
        'UserCancel' || 'userCanceled' || 'auth_in_progress' =>
          BioAuthFail.cancelled,
        _ => BioAuthFail.other,
      };

      // One retry with a short delay — prompt often fails right after a sheet.
      if (fail == BioAuthFail.other || fail == BioAuthFail.cancelled) {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          final ok = await _auth.authenticate(
            localizedReason: reason,
            options: const AuthenticationOptions(
              biometricOnly: false,
              stickyAuth: true,
              useErrorDialogs: true,
              sensitiveTransaction: false,
            ),
          );
          if (ok) return const BioAuthResult.success();
        } catch (e2) {
          debugPrint('BiometricAuth retry: $e2');
        }
      }
      return BioAuthResult.fail(fail, e.message);
    } catch (e) {
      debugPrint('BiometricAuth: $e');
      return BioAuthResult.fail(BioAuthFail.other, '$e');
    }
  }

  Future<BiometricCredentials?> loadCredentials() async {
    final email = await _storage.read(key: _emailKey);
    final password = await _storage.read(key: _passwordKey);
    if (email == null || password == null) return null;
    return BiometricCredentials(email: email, password: password);
  }

  Future<void> saveCredentials({
    required String email,
    required String password,
  }) async {
    await _storage.write(key: _emailKey, value: email);
    await _storage.write(key: _passwordKey, value: password);
    await _storage.write(key: _enabledKey, value: '1');
  }

  /// Store credentials but leave fingerprint off until the user opts in.
  Future<void> stashCredentials({
    required String email,
    required String password,
  }) async {
    await _storage.write(key: _emailKey, value: email);
    await _storage.write(key: _passwordKey, value: password);
  }

  Future<void> setEnabled(bool enabled) async {
    if (enabled) {
      final creds = await loadCredentials();
      if (creds == null) return;
      await _storage.write(key: _enabledKey, value: '1');
    } else {
      await _storage.delete(key: _enabledKey);
    }
  }

  Future<bool> hasCredentials() async {
    final creds = await loadCredentials();
    return creds != null;
  }

  Future<void> clear() async {
    await _storage.delete(key: _emailKey);
    await _storage.delete(key: _passwordKey);
    await _storage.delete(key: _enabledKey);
  }
}
