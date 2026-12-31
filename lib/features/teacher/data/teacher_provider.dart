import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/capabilities/cap_module.dart';
import 'teacher_api.dart';

/// On-duty home banner: swipe-dismiss for this login only (back on next login).
class DutyHomeBannerSession {
  static bool dismissed = false;
  static void reset() => dismissed = false;
}

/// Capability flags and badges that decide which teacher menu items show.
/// Reloaded after login, on resume and on pull-to-refresh (never cached long).
class TeacherProvider extends ChangeNotifier {
  final TeacherApi api;

  TeacherProvider(this.api);

  Map<String, dynamic> caps = const {};

  /// From `GET /goals` — Direct / Assigned / HOD visibility.
  Map<String, dynamic> goalsMenu = const {};
  bool loaded = false;
  String? error;

  bool can(String flag) => caps[flag] == true;

  int capCount(String key) {
    final v = caps[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  /// Admin assigned this teacher to enter exam results.
  bool get hasResultEntryAssignment =>
      can('can_add_results') || capCount('result_entry_assignment_count') > 0;

  /// On duty today, or a duty week that has not ended.
  bool get hasDutyAssignment =>
      can('is_on_duty') || capCount('upcoming_duty_count') > 0;

  bool get hasAssignments => hasResultEntryAssignment || hasDutyAssignment;

  int get assignmentCount {
    final n =
        capCount('result_entry_assignment_count') +
        capCount('upcoming_duty_count');
    if (n > 0) return n;
    return hasAssignments ? 1 : 0;
  }

  /// Learning Portal menu — both school portal + teacher access required.
  bool get hasLearningPortal {
    if (!can('student_portal_enabled')) return false;
    if (can('has_learning_portal_access')) return true;
    final cats = caps['permissions_by_category'];
    if (cats is Map) {
      final lp = cats['learning_portal'];
      if (lp is Map) {
        if (lp['view'] == true ||
            lp['can_view'] == true ||
            lp['create'] == true ||
            lp['update'] == true ||
            lp['delete'] == true) {
          return true;
        }
        if (lp.values.any((v) => v == true)) return true;
      }
      if (lp is List && lp.isNotEmpty) return true;
      if (lp == true) return true;
    }
    return false;
  }

  /// Pocket money — school feature on and this teacher is the custodian.
  bool get hasPocketMoney =>
      can('pocket_money_enabled') && can('is_pocket_money_custodian');

  bool get hasAnnouncements => can('announcements_enabled');

  /// The teacher scorecard route is limited to the performance permission.
  bool get hasScorecard {
    final cats = caps['management_permission_categories'];
    if (cats is List &&
        cats.any((c) => '$c'.trim().toLowerCase() == 'performance')) {
      return true;
    }
    final byCategory = caps['permissions_by_category'];
    if (byCategory is Map) {
      for (final key in byCategory.keys) {
        if ('$key'.trim().toLowerCase() == 'performance') return true;
      }
    }
    return modules.any((m) => m.matches('performance'));
  }

  int badge(String key) {
    final b = caps['badges'];
    if (b is! Map) return 0;
    return int.tryParse('${b[key] ?? 0}') ?? 0;
  }

  bool get isOnDuty => can('is_on_duty');

  List<CapModule> get modules => CapModule.listFrom(caps['modules']);

  bool _submenuVisible(String key) {
    final subs = goalsMenu['submenus'];
    if (subs is! List) return false;
    for (final e in subs) {
      if (e is! Map) continue;
      if ('${e['key']}' != key) continue;
      return e['visible'] == true;
    }
    return false;
  }

  /// Direct Goals — only when admin assigned GoalTask rows to you.
  bool get hasDirectGoals =>
      goalsMenu['has_direct_goals'] == true || _submenuVisible('direct_goals');

  /// Assigned tasks — hide only when API explicitly says false.
  bool get hasAssignedTasks {
    if (goalsMenu.isEmpty) return true;
    if (goalsMenu.containsKey('has_assigned_tasks')) {
      return goalsMenu['has_assigned_tasks'] == true;
    }
    if (_submenuVisible('assigned_tasks') || _submenuVisible('assigned')) {
      return true;
    }
    // API omitted the flag — keep the menu item.
    return true;
  }

  List<String> get roleNames {
    final r = caps['roles'];
    if (r is! List) return const [];
    return r
        .whereType<Map>()
        .map((e) => '${e['name'] ?? ''}')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> load() async {
    try {
      final res = await api.capabilities();
      caps = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      loaded = true;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    try {
      final g = await api.page('/goals');
      goalsMenu =
          (g['data'] as Map?)?.cast<String, dynamic>() ??
          (g is Map ? g.cast<String, dynamic>() : const {});
    } catch (_) {
      // Goals menu is optional for capability load — keep previous flags.
    }
    notifyListeners();
  }

  void reset() {
    caps = const {};
    goalsMenu = const {};
    loaded = false;
    error = null;
    notifyListeners();
  }
}
