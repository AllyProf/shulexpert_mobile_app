import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One assigned function from `capabilities.modules[]`.
class CapModule {
  final String key;
  final String label;
  final String screen;
  final String category;
  final String apiPrefix;
  final bool hasMobileApi;
  final List<CapAction> actions;

  const CapModule({
    required this.key,
    required this.label,
    required this.screen,
    this.category = '',
    this.apiPrefix = '',
    this.hasMobileApi = true,
    this.actions = const [],
  });

  String get id {
    final s = screen.trim();
    if (s.isNotEmpty) return s;
    return key;
  }

  String get norm => _norm(id);

  bool matches(String other) {
    final a = _norm(other);
    if (a.isEmpty) return false;
    return _norm(key) == a ||
        _norm(screen) == a ||
        _norm(category) == a ||
        _norm(label) == a;
  }

  bool get isTransport => matches('transport');
  bool get isHostel => matches('hostel') || matches('accommodation');

  /// GET path under `/api/v1` (no `/api/v1` prefix).
  String get fetchPath {
    for (final a in actions) {
      if (a.isGet && a.path.isNotEmpty) return stripApiPrefix(a.path);
    }
    if (apiPrefix.isNotEmpty) {
      final prefix = stripApiPrefix(apiPrefix);
      if (prefix == '/transport' || prefix == '/hostel') {
        return '$prefix/dashboard';
      }
      return prefix;
    }
    return '';
  }

  IconData get icon => iconFor(norm);
  Color get color => colorFor(norm);

  static String stripApiPrefix(String path) {
    var p = path.trim();
    if (p.startsWith('/api/v1')) p = p.substring(7);
    if (p.isEmpty) return p;
    if (!p.startsWith('/')) p = '/$p';
    return p;
  }

  static String _norm(String v) =>
      v.trim().toLowerCase().replaceAll(' ', '_').replaceAll('-', '_');

  static List<CapModule> listFrom(dynamic raw) {
    if (raw is! List) return const [];
    final out = <CapModule>[];
    final seen = <String>{};
    for (final e in raw) {
      if (e is! Map) continue;
      final m = fromMap(e.cast<String, dynamic>());
      if (m.key.isEmpty && m.screen.isEmpty) continue;
      final id = m.norm;
      if (id.isEmpty || !seen.add(id)) continue;
      out.add(m);
    }
    return out;
  }

  static CapModule fromMap(Map<String, dynamic> m) {
    final actionsRaw = m['actions'];
    final actions = actionsRaw is List
        ? [
            for (final a in actionsRaw)
              if (a is Map) CapAction.fromMap(a.cast<String, dynamic>()),
          ]
        : const <CapAction>[];
    final key = '${m['key'] ?? ''}'.trim();
    final screen = '${m['screen'] ?? ''}'.trim();
    final label = '${m['label'] ?? ''}'.trim();
    return CapModule(
      key: key,
      label: label.isNotEmpty ? label : (screen.isNotEmpty ? screen : key),
      screen: screen,
      category: '${m['category'] ?? ''}'.trim(),
      apiPrefix: '${m['api_prefix'] ?? m['apiPrefix'] ?? ''}'.trim(),
      hasMobileApi: m['has_mobile_api'] != false,
      actions: actions,
    );
  }

  static CapModule fallback({
    required String key,
    required String label,
    String apiPrefix = '',
  }) => CapModule(
    key: key,
    label: label,
    screen: key,
    category: key,
    apiPrefix: apiPrefix,
  );

  static IconData iconFor(String norm) {
    switch (norm) {
      case 'transport':
        return Icons.directions_bus_rounded;
      case 'hostel':
      case 'accommodation':
        return Icons.night_shelter_rounded;
      case 'watchman':
        return Icons.security_rounded;
      case 'dashboard':
      case 'superadmin_dashboard':
        return Icons.dashboard_rounded;
      case 'customer_inquiries':
      case 'superadmin_customer_inquiries':
        return Icons.mail_rounded;
      case 'school_requests':
      case 'superadmin_school_requests':
        return Icons.domain_add_rounded;
      case 'system_logs':
      case 'superadmin_system_logs':
        return Icons.history_rounded;
      case 'user_password':
      case 'superadmin_user_password':
        return Icons.lock_reset_rounded;
      case 'schools':
      case 'superadmin_schools':
      case 'superadmin_school_view':
      case 'superadmin_school_edit':
      case 'superadmin_school_register':
        return Icons.apartment_rounded;
      case 'system_alerts':
      case 'superadmin_system_alerts':
        return Icons.campaign_rounded;
      case 'support_tickets':
      case 'superadmin_support_tickets':
      case 'superadmin_support_ticket_view':
        return Icons.support_agent_rounded;
      case 'sms_config':
      case 'superadmin_sms_config':
      case 'superadmin_sms_config_edit':
        return Icons.sms_rounded;
      case 'ai_settings':
      case 'superadmin_ai_settings':
        return Icons.auto_awesome_rounded;
      case 'fees':
        return Icons.payments_rounded;
      case 'add_results':
      case 'addresults':
        return Icons.playlist_add_check_rounded;
      case 'pocket_money':
        return Icons.account_balance_wallet_rounded;
      case 'announcements':
        return Icons.campaign_rounded;
      case 'inventory':
        return Icons.inventory_rounded;
      case 'library':
        return Icons.menu_book_rounded;
      case 'examination':
      case 'exams':
        return Icons.quiz_rounded;
      case 'student':
      case 'students':
        return Icons.groups_rounded;
      case 'classes':
        return Icons.class_rounded;
      case 'timetable':
        return Icons.calendar_view_week_rounded;
      case 'attendance':
        return Icons.fact_check_rounded;
      case 'teacher':
      case 'staff':
        return Icons.badge_rounded;
      case 'hr':
        return Icons.handshake_rounded;
      case 'sms':
        return Icons.sms_rounded;
      default:
        return Icons.apps_rounded;
    }
  }

  static Color colorFor(String norm) {
    switch (norm) {
      case 'transport':
        return const Color(0xFF1565C0);
      case 'hostel':
      case 'accommodation':
        return const Color(0xFF6A1B9A);
      case 'fees':
        return const Color(0xFF2E7D32);
      case 'watchman':
        return const Color(0xFF37474F);
      case 'add_results':
        return const Color(0xFF2E7D32);
      case 'pocket_money':
        return const Color(0xFF00897B);
      case 'announcements':
        return const Color(0xFFEF6C00);
      default:
        return AppColors.primary;
    }
  }
}

class CapAction {
  final String key;
  final String label;
  final String method;
  final String path;

  const CapAction({
    required this.key,
    required this.label,
    required this.method,
    required this.path,
  });

  bool get isGet => method.isEmpty || method.toUpperCase() == 'GET';

  factory CapAction.fromMap(Map<String, dynamic> m) {
    return CapAction(
      key: '${m['key'] ?? ''}'.trim(),
      label: '${m['label'] ?? ''}'.trim(),
      method: '${m['method'] ?? 'GET'}'.trim(),
      path: '${m['path'] ?? ''}'.trim(),
    );
  }
}

/// Categories the website sidebar uses for Management.
List<String> managementCategoriesFrom(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      '$e'.trim(),
  ].where((e) => e.isNotEmpty).toList();
}
