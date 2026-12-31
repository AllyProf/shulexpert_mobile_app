import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_busy.dart';
import '../../features/teacher/data/teacher_api.dart';

/// Queues GPS check-in / check-out punches while offline, then syncs via
/// `POST /teacher/system-attendance/sync` (max 50 per request).
class OfflineGpsAttendanceQueue {
  static const _key = 'offline_gps_attendance_queue_v1';
  static final instance = OfflineGpsAttendanceQueue._();
  OfflineGpsAttendanceQueue._();

  Future<List<Map<String, dynamic>>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(items));
  }

  Future<int> pendingCount() async => (await _load()).length;

  Future<void> enqueue(Map<String, dynamic> record) async {
    final items = await _load();
    final uuid = '${record['client_uuid'] ?? ''}';
    if (uuid.isNotEmpty) {
      items.removeWhere((e) => '${e['client_uuid']}' == uuid);
    }
    items.add({
      ...record,
      'queued_at': DateTime.now().toIso8601String(),
    });
    await _save(items);
  }

  /// Returns accepted count. Removes accepted / rejected rows; keeps only
  /// those that failed to reach the server.
  Future<({int accepted, int rejected, List<String> messages})> flush(TeacherApi api) => AppBusy.silent(() => _flush(api));

  Future<({int accepted, int rejected, List<String> messages})> _flush(TeacherApi api) async {
    final items = await _load();
    if (items.isEmpty) {
      return (accepted: 0, rejected: 0, messages: <String>[]);
    }

    var accepted = 0;
    var rejected = 0;
    final messages = <String>[];
    final remaining = <Map<String, dynamic>>[];

    // Chronological: oldest first (API expects order).
    items.sort((a, b) {
      final ta = DateTime.tryParse('${a['client_timestamp'] ?? a['queued_at']}');
      final tb = DateTime.tryParse('${b['client_timestamp'] ?? b['queued_at']}');
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return ta.compareTo(tb);
    });

    for (var i = 0; i < items.length; i += 50) {
      final chunk = items.sublist(i, i + 50 > items.length ? items.length : i + 50);
      try {
        final payload = [
          for (final r in chunk)
            {
              'action': r['action'],
              'device_key': r['device_key'],
              if (r['device_name'] != null) 'device_name': r['device_name'],
              'latitude': r['latitude'],
              'longitude': r['longitude'],
              if (r['accuracy_m'] != null) 'accuracy_m': r['accuracy_m'],
              if (r['is_mock_location'] != null)
                'is_mock_location': r['is_mock_location'],
              'client_uuid': r['client_uuid'],
              if (r['client_timestamp'] != null)
                'client_timestamp': r['client_timestamp'],
              if (r['device_info'] != null) 'device_info': r['device_info'],
            },
        ];
        final res = await api.systemAttendanceSync(payload);
        final data = res['data'];
        final results = data is Map && data['results'] is List
            ? data['results'] as List
            : const [];

        final handled = <int>{};
        for (final raw in results) {
          if (raw is! Map) continue;
          final idx = raw['index'];
          final ok = raw['success'] == true;
          final msg = '${raw['message'] ?? ''}'.trim();
          final localIndex = idx is int ? idx : int.tryParse('$idx');
          if (localIndex != null &&
              localIndex >= 0 &&
              localIndex < chunk.length) {
            handled.add(localIndex);
            if (ok) {
              accepted++;
            } else {
              rejected++;
              if (msg.isNotEmpty) messages.add(msg);
            }
          }
        }

        // Any index without a result: treat as accepted if overall success,
        // otherwise keep for retry.
        for (var j = 0; j < chunk.length; j++) {
          if (handled.contains(j)) continue;
          if (res['success'] == true) {
            accepted++;
          } else {
            remaining.add(chunk[j]);
          }
        }
      } catch (_) {
        remaining.addAll(chunk);
      }
    }

    await _save(remaining);
    return (accepted: accepted, rejected: rejected, messages: messages);
  }
}
