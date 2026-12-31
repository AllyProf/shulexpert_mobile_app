import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_busy.dart';
import '../../features/teacher/data/teacher_api.dart';

/// Queues Learning Portal mutations while offline, then flushes on reconnect.
class OfflineLearningPortalQueue {
  static const _key = 'offline_learning_portal_queue_v1';
  static final instance = OfflineLearningPortalQueue._();
  OfflineLearningPortalQueue._();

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

  Future<void> enqueue(Map<String, dynamic> op) async {
    final items = await _load();
    items.add({
      ...op,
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
        final action = '${item['action'] ?? ''}';
        final id = int.tryParse('${item['id'] ?? ''}');
        switch (action) {
          case 'toggle_note':
            if (id != null) await api.toggleLearningNote(id);
            break;
          case 'delete_note':
            if (id != null) await api.deleteLearningNote(id);
            break;
          case 'toggle_book':
            if (id != null) await api.toggleLearningBook(id);
            break;
          case 'delete_book':
            if (id != null) await api.deleteLearningBook(id);
            break;
          case 'toggle_quiz':
            if (id != null) await api.toggleLearningQuiz(id);
            break;
          case 'delete_quiz':
            if (id != null) await api.deleteLearningQuiz(id);
            break;
          case 'create_note_fields':
            final fields =
                (item['fields'] as Map?)?.cast<String, Object?>() ?? {};
            await api.createLearningNote(fields: fields);
            break;
          case 'create_book_fields':
            final fields =
                (item['fields'] as Map?)?.cast<String, Object?>() ?? {};
            await api.createLearningBook(fields: fields);
            break;
          case 'create_quiz':
            final body = (item['body'] as Map?)?.cast<String, dynamic>() ?? {};
            await api.createLearningQuiz(body);
            break;
          case 'update_quiz':
            if (id != null) {
              final body =
                  (item['body'] as Map?)?.cast<String, dynamic>() ?? {};
              await api.updateLearningQuiz(id, body);
            }
            break;
          case 'mark_attempt':
            final quizId = int.tryParse('${item['quizId'] ?? ''}');
            final attemptId = int.tryParse('${item['attemptId'] ?? ''}');
            if (quizId != null && attemptId != null) {
              await api.markLearningAttempt(
                quizId: quizId,
                attemptId: attemptId,
                marks:
                    (item['marks'] as Map?)?.cast<String, dynamic>() ??
                    const {},
                feedback:
                    (item['feedback'] as Map?)?.cast<String, dynamic>(),
              );
            }
            break;
          default:
            // Unknown / file uploads stay queued until online create with file.
            remaining.add(item);
            continue;
        }
        ok++;
      } catch (_) {
        remaining.add(item);
      }
    }
    await _save(remaining);
    return ok;
  }
}
