import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeModeProvider extends ChangeNotifier {
  static const _key = 'app_theme_mode';
  static const _userSetKey = 'app_theme_mode_user_set';

  /// Default: light (white). Does not follow the phone’s dark mode.
  ThemeMode _mode = ThemeMode.light;

  ThemeMode get mode => _mode;

  /// Resolved dark flag for UI (accounts for [ThemeMode.system]).
  bool isDarkOf(BuildContext context) {
    if (_mode == ThemeMode.dark) return true;
    if (_mode == ThemeMode.light) return false;
    return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  }

  /// Prefer [isDarkOf]; this only reflects an explicit dark choice.
  bool get isDark => _mode == ThemeMode.dark;

  bool get followsSystem => _mode == ThemeMode.system;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final userSet = prefs.getBool(_userSetKey) ?? false;
    if (!userSet) {
      // Until the user picks Appearance, stay on light (white).
      _mode = ThemeMode.light;
      await prefs.setString(_key, 'light');
    } else {
      final raw = prefs.getString(_key);
      _mode = switch (raw) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
    }
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_userSetKey, true);
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_key, value);
  }

  Future<void> setDark(bool dark) async {
    await setMode(dark ? ThemeMode.dark : ThemeMode.light);
  }

  Future<void> toggle() => setDark(!isDark);
}
