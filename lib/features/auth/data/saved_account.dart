import 'package:shared_preferences/shared_preferences.dart';

class SavedAccount {
  final String email;
  final String name;
  final String schoolName;
  /// Profile photo URL (same as home avatar), not school logo.
  final String logoUrl;

  const SavedAccount({
    required this.email,
    required this.name,
    this.schoolName = '',
    this.logoUrl = '',
  });

  String get photoUrl => logoUrl;
}

class SavedAccountStore {
  static const _emailKey = 'saved_account_email';
  static const _nameKey = 'saved_account_name';
  static const _schoolKey = 'saved_account_school';
  static const _logoKey = 'saved_account_logo';

  Future<SavedAccount?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_emailKey);
    if (email == null || email.isEmpty) return null;
    // Prefer saved quick-login photo; fall back to last session photo.
    var photo = prefs.getString(_logoKey) ?? '';
    if (photo.isEmpty) {
      photo = prefs.getString('session_photo') ?? '';
    }
    return SavedAccount(
      email: email,
      name: prefs.getString(_nameKey) ?? '',
      schoolName: prefs.getString(_schoolKey) ?? '',
      logoUrl: photo,
    );
  }

  Future<void> save(SavedAccount account) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, account.email);
    await prefs.setString(_nameKey, account.name);
    await prefs.setString(_schoolKey, account.schoolName);
    await prefs.setString(_logoKey, account.logoUrl);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_emailKey);
    await prefs.remove(_nameKey);
    await prefs.remove(_schoolKey);
    await prefs.remove(_logoKey);
  }
}
