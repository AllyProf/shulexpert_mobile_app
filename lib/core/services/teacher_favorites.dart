import 'package:shared_preferences/shared_preferences.dart';

/// Pins up to 4 teacher service keys on the home grid.
class TeacherFavorites {
  static const _key = 'teacher_favorite_services';
  static const maxPins = 4;

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? const [];
  }

  static Future<void> save(List<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, keys.take(maxPins).toList());
  }

  static Future<List<String>> toggle(String key) async {
    final cur = [...await load()];
    if (cur.contains(key)) {
      cur.remove(key);
    } else if (cur.length < maxPins) {
      cur.add(key);
    }
    await save(cur);
    return cur;
  }
}
