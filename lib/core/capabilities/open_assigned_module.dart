import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../features/auth/data/auth_provider.dart';
import '../../features/teacher/presentation/teacher_modules.dart';
import 'cap_module.dart';

String assignedGoRoute(CapModule m, {required bool isTeacher}) {
  final k = m.norm;
  switch (k) {
    case 'transport':
      return '/staff/transport';
    case 'hostel':
    case 'accommodation':
      return '/staff/hostel';
    case 'watchman':
      return '/watchman';
    case 'announcements':
      return isTeacher ? '/teacher/m/announcements' : '/staff/announcements';
    case 'pocket_money':
      return isTeacher ? '/teacher/m/pocket-money' : '/staff/m/${m.id}';
    case 'add_results':
    case 'addresults':
      return isTeacher
          ? '/teacher/exams/add-results'
          : '/staff/m/${m.screen.isNotEmpty ? m.screen : m.key}';
    case 'duty_book':
      return isTeacher ? '/teacher/m/duty-book' : '/staff/m/duty-book';
    case 'inventory':
      return isTeacher ? '/teacher/m/hub-inventory' : '/staff/m/${m.id}';
  }
  final slug = m.id.replaceAll('_', '-');
  if (isTeacher) {
    if (teacherModules.containsKey(slug) || teacherModules.containsKey(m.id)) {
      return '/teacher/m/${teacherModules.containsKey(slug) ? slug : m.id}';
    }
    return '/teacher/m/$slug';
  }
  return '/staff/m/${m.screen.isNotEmpty ? m.screen : m.key}';
}

void openAssignedModule(BuildContext context, CapModule m) {
  final auth = context.read<AuthProvider>();
  context.push(assignedGoRoute(m, isTeacher: auth.isTeacher), extra: m);
}

/// Teacher menu already covers these screens via capability flags.
bool teacherMenuCovers(CapModule m) {
  const covered = {
    'add_results',
    'addresults',
    'duty_book',
    'pocket_money',
    'announcements',
    'inventory',
    'learning_portal',
    'black_book',
    'my_class',
    'student_leave',
    'performance',
  };
  return covered.contains(m.norm);
}
