import 'package:flutter/foundation.dart';

import '../../features/auth/data/user_role.dart';
import '../api/api_client.dart';

/// Live school-wide alerts + mobile banners for every school role.
/// Seeded from login / `/auth/me`, refreshed from `/{role}/system-alerts`.
class SystemAlerts extends ChangeNotifier {
  SystemAlerts._();
  static final SystemAlerts instance = SystemAlerts._();

  ApiClient? _client;
  UserRole? _role;
  bool _loading = false;
  List<Map<String, dynamic>> _alerts = const [];
  List<Map<String, dynamic>> _banners = const [];
  final Set<String> _dismissed = {};

  List<Map<String, dynamic>> get alerts => _alerts;
  List<Map<String, dynamic>> get banners => _banners;
  bool get loading => _loading;

  /// Text alerts the user hasn't closed on the home strip.
  List<Map<String, dynamic>> get visibleAlerts => [
        for (final a in _alerts)
          if (!_dismissed.contains(idOf(a))) a,
      ];

  static String idOf(Map<String, dynamic> row) => '${row['id'] ?? ''}';

  static String bannerUrl(Map<String, dynamic> row) =>
      '${row['mobile_banner_url'] ?? ''}'.trim();

  void attach(ApiClient client) => _client = client;

  void setRole(UserRole? role) => _role = role;

  void dismiss(Map<String, dynamic> row) {
    if (_dismissed.add(idOf(row))) notifyListeners();
  }

  void clear() {
    _role = null;
    _alerts = const [];
    _banners = const [];
    _dismissed.clear();
    notifyListeners();
  }

  /// Reads `system_alerts` / `mobile_banners` from a login, me, profile or
  /// list response (top level, `data`, or `capabilities`).
  bool ingest(Map<String, dynamic>? raw) {
    if (raw == null) return false;
    Map<String, dynamic>? source;
    for (final m in _candidates(raw)) {
      if (m.containsKey('system_alerts') || m.containsKey('mobile_banners')) {
        source = m;
        break;
      }
    }
    if (source == null) return false;
    final alerts = _maps(source['system_alerts']);
    var banners = _maps(source['mobile_banners']);
    if (banners.isEmpty) {
      banners = [
        for (final a in alerts)
          if (a['has_mobile_banner'] != false && bannerUrl(a).isNotEmpty) a,
      ];
    }
    _alerts = alerts;
    _banners = [
      for (final b in banners)
        if (bannerUrl(b).isNotEmpty) b,
    ];
    notifyListeners();
    return true;
  }

  Future<void> refresh() async {
    final client = _client;
    final path = _pathFor(_role);
    if (client == null || path == null || _loading) return;
    _loading = true;
    notifyListeners();
    try {
      final res = await client.get(path);
      if (!ingest(res)) {
        ingest(await client.get('/auth/me'));
      }
    } catch (_) {
      try {
        ingest(await client.get('/auth/me'));
      } catch (_) {}
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  static String? _pathFor(UserRole? role) {
    switch (role) {
      case UserRole.teacher:
      case UserRole.academic:
        return '/teacher/system-alerts';
      case UserRole.parent:
        return '/parent/system-alerts';
      case UserRole.watchman:
        return '/watchman/system-alerts';
      case UserRole.board:
        return '/board/system-alerts';
      case UserRole.staff:
      case UserRole.hostel:
      case UserRole.transport:
        return '/staff/system-alerts';
      case UserRole.superAdmin:
      case null:
        return null;
    }
  }

  static Iterable<Map<String, dynamic>> _candidates(
    Map<String, dynamic> raw,
  ) sync* {
    final data = raw['data'];
    if (data is Map) {
      final d = data.cast<String, dynamic>();
      yield d;
      final caps = d['capabilities'];
      if (caps is Map) yield caps.cast<String, dynamic>();
    }
    yield raw;
    final caps = raw['capabilities'];
    if (caps is Map) yield caps.cast<String, dynamic>();
  }

  static List<Map<String, dynamic>> _maps(dynamic v) => v is List
      ? [
          for (final e in v)
            if (e is Map) e.cast<String, dynamic>(),
        ]
      : const [];
}
