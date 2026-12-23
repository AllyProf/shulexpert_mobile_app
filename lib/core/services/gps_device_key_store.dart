import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Stable phone ID for GPS System Attendance (anti-fraud device lock).
///
/// Generated once and kept in encrypted storage. Do not rotate on login.
class GpsDeviceKeyStore {
  static const _key = 'gps_system_attendance_device_key_v1';
  static final instance = GpsDeviceKeyStore._();
  GpsDeviceKeyStore._();

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<String> getOrCreate() async {
    final existing = await _storage.read(key: _key);
    if (existing != null && existing.trim().length >= 8) {
      return existing.trim();
    }
    final created = const Uuid().v4();
    await _storage.write(key: _key, value: created);
    return created;
  }

  Future<String> deviceName() async {
    try {
      final info = DeviceInfoPlugin();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final a = await info.androidInfo;
        final brand = a.brand.trim();
        final model = a.model.trim();
        final label = [
          if (brand.isNotEmpty) brand,
          if (model.isNotEmpty) model,
        ].join(' ').trim();
        if (label.isNotEmpty) return label;
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final i = await info.iosInfo;
        final name = i.name.trim();
        if (name.isNotEmpty) return name;
        final model = i.utsname.machine.trim();
        if (model.isNotEmpty) return model;
      }
    } catch (_) {}
    return 'Mobile device';
  }

  Future<String> deviceInfo() async {
    try {
      final info = DeviceInfoPlugin();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final a = await info.androidInfo;
        return 'Android ${a.version.release} / ${a.model}'.trim();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final i = await info.iosInfo;
        return 'iOS ${i.systemVersion} / ${i.utsname.machine}'.trim();
      }
    } catch (_) {}
    return defaultTargetPlatform.name;
  }
}
