import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_busy.dart';
import '../../features/teacher/data/teacher_api.dart';

/// Queues failed session attendance saves and retries when online.
class OfflineAttendanceQueue {
  static const _key = 'offline_attendance_queue_v1';
  static final instance = OfflineAttendanceQueue._();
  OfflineAttendanceQueue._();

  Future<List<Map<String, dynamic>>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(items));
  }

  Future<void> enqueue({
    required int sessionId,
    required String date,
    required List<Map<String, dynamic>> attendance,
    required bool isUpdate,
  }) async {
    final items = await _load();
    items.removeWhere(
      (e) => e['sessionId'] == sessionId && e['date'] == date,
    );
    items.add({
      'sessionId': sessionId,
      'date': date,
      'attendance': attendance,
      'isUpdate': isUpdate,
      'queued_at': DateTime.now().toIso8601String(),
    });
    await _save(items);
  }

  Future<int> pendingCount() async => (await _load()).length;

  Future<int> flush(TeacherApi api) => AppBusy.silent(() => _flush(api));

  Future<int> _flush(TeacherApi api) async {
    final items = await _load();
    if (items.isEmpty) return 0;
    final remaining = <Map<String, dynamic>>[];
    var ok = 0;
    for (final item in items) {
      try {
        final attendance = (item['attendance'] as List?)
                ?.whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList() ??
            const <Map<String, dynamic>>[];
        await api.saveSessionAttendance(
          sessionId: int.parse('${item['sessionId']}'),
          date: '${item['date']}',
          attendance: attendance,
          isUpdate: item['isUpdate'] == true,
        );
        ok++;
      } catch (_) {
        remaining.add(item);
      }
    }
    await _save(remaining);
    return ok;
  }
}
