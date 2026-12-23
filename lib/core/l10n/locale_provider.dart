import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLang { sw, en }

class LocaleProvider extends ChangeNotifier {
  AppLang _lang = AppLang.sw;

  AppLang get lang => _lang;
  bool get isSwahili => _lang == AppLang.sw;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('app_lang') ?? 'sw';
    _lang = code == 'en' ? AppLang.en : AppLang.sw;
    notifyListeners();
  }

  Future<void> setLang(AppLang lang) async {
    _lang = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_lang', lang == AppLang.en ? 'en' : 'sw');
    notifyListeners();
  }

  Future<void> toggle() async {
    await setLang(isSwahili ? AppLang.en : AppLang.sw);
  }

  String t(String sw, String en) => isSwahili ? sw : en;
}
