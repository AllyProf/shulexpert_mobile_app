import 'package:shared_preferences/shared_preferences.dart';

/// Locally marks teaching sessions as done (green on My Sessions).
class SessionDoneStore {
  static const _key = 'teacher_sessions_marked_done';

  static String keyFor({required int sessionId, required String date}) =>
      '$sessionId|$date';

  static Future<Set<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return {...(prefs.getStringList(_key) ?? const [])};
  }

  static Future<Set<String>> setDone(
    String key, {
    required bool done,
  }) async {
    final cur = await load();
    if (done) {
      cur.add(key);
    } else {
      cur.remove(key);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, cur.toList());
    return cur;
  }

  static Future<Set<String>> toggle(String key) async {
    final cur = await load();
    return setDone(key, done: !cur.contains(key));
  }
}
