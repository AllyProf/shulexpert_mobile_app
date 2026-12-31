import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/language_picker_sheet.dart';
import '../../../core/widgets/password_fields.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/data/board_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../../parent/data/parent_provider.dart';
import '../data/teacher_api.dart';
import '../data/teacher_provider.dart';
import 'teacher_assignments_screen.dart';
import 'teacher_assign_task_sheet.dart';
import 'teacher_black_book_report_screen.dart';
import 'teacher_character_assessment_screen.dart';
import 'teacher_duty_book_screen.dart';
import 'teacher_exam_screens.dart';
import 'teacher_feedback_screen.dart';
import 'teacher_result_approvals_screen.dart';
import 'teacher_goals_screens.dart';
import 'teacher_hubs.dart';
import 'teacher_kit.dart';
import 'teacher_learning_portal_screen.dart';
import 'teacher_pocket_money_screen.dart';
import '../../announcements/presentation/announcements_screen.dart';
import 'teacher_lesson_screens.dart';
import 'teacher_my_tasks_screen.dart';
import 'teacher_store_requisitions_screen.dart';
import 'teacher_teaching_screens.dart';
import 'teacher_home_packages_screen.dart';
import 'teacher_my_class_screen.dart';
import 'teacher_my_subjects_screen.dart';
import 'teacher_subject_notes_screen.dart';
import 'teacher_subject_results_screen.dart';
import 'teacher_subject_students_screen.dart';
import 'teacher_system_attendance_history_screen.dart';
import 'teacher_system_attendance_screen.dart';
import 'teacher_timetable_screen.dart';

typedef ModuleBuilder = Widget Function(BuildContext context);

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _blue = Color(0xFF1565C0);
const _green = Color(0xFF2E7D32);
const _orange = Color(0xFFEF6C00);
const _teal = Color(0xFF00897B);
const _pink = Color(0xFFD81B60);

Widget _p(
  BuildContext c,
  String sw,
  String en,
  String path, {
  Map<String, Object?> query = const {},
  IconData icon = Icons.description_outlined,
  Color color = AppColors.primary,
  List<TeacherItemAction> actions = const [],
  List<TeacherDownload> downloads = const [],
  String? dataKey,
  String? fabLabel,
  Future<String?> Function(BuildContext)? onFab,
}) {
  final l = c.read<LocaleProvider>();
  return TeacherPage(
    title: l.t(sw, en),
    path: path,
    query: query,
    icon: icon,
    color: color,
    itemActions: actions,
    downloads: downloads,
    dataKey: dataKey,
    fabLabel: fabLabel,
    onFab: onFab,
  );
}

/// Shared by every "search a student" step (leave, black book).
Future<Map<String, dynamic>?> searchStudent(
  BuildContext context,
  String path,
) async {
  final l = context.read<LocaleProvider>();
  final api = context.read<TeacherApi>();
  final ctrl = TextEditingController();
  final q = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.t('Tafuta mwanafunzi', 'Find a student')),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(
          hintText: l.t('Jina au namba ya usajili', 'Name or admission no.'),
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l.t('Ghairi', 'Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(l.t('Tafuta', 'Search')),
        ),
      ],
    ),
  );
  if (q == null || q.length < 2 || !context.mounted) return null;
  try {
    final res = await api.page(path, query: {'query': q, 'q': q});
    final list = _firstList(res['data'] ?? res);
    if (!context.mounted) return null;
    if (list.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna mwanafunzi aliyepatikana', 'No student found'),
        error: true,
      );
      return null;
    }
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua mwanafunzi', 'Choose a student'),
      options: [
        for (var i = 0; i < list.length; i++)
          AppPickerOption(
            id: '$i',
            label: titleOf(list[i]),
            subtitle: [
              for (final k in const [
                'class_name',
                'class',
                'admission_number',
                'subclass_name',
              ])
                if (s(list[i][k]).isNotEmpty) s(list[i][k]),
            ].join(' · '),
          ),
      ],
    );
    return picked == null ? null : list[int.parse(picked.id)];
  } catch (e) {
    if (context.mounted) showAppToast(context, friendlyError(e), error: true);
    return null;
  }
}

List<Map<String, dynamic>> _firstList(dynamic v) {
  if (v is List) return asMaps(v);
  if (v is Map) {
    for (final e in v.values) {
      final r = _firstList(e);
      if (r.isNotEmpty) return r;
    }
  }
  return const [];
}

// ---------------------------------------------------------------------------
// Student leave
// ---------------------------------------------------------------------------

Future<String?> _newStudentLeave(BuildContext context) async {
  final l = context.read<LocaleProvider>();
  final api = context.read<TeacherApi>();
  final student = await searchStudent(context, '/student-leave/search');
  if (student == null || !context.mounted) return null;
  final studentId = pickId(student, ['studentID', 'student_id', 'id']);
  if (studentId == null) return null;

  return showSpecForm(
    context,
    title: '${l.t('Ruhusa ya', 'Leave for')} ${titleOf(student)}',
    submit: l.t('Tuma ombi', 'Submit request'),
    fields: [
      FSpec(
        'time_mode',
        l.t('Aina', 'Mode'),
        type: FType.choice,
        initial: 'days',
        options: [
          AppPickerOption(id: 'days', label: l.t('Siku', 'Days')),
          AppPickerOption(id: 'hours', label: l.t('Saa', 'Hours')),
        ],
      ),
      FSpec(
        'start_date',
        l.t('Tarehe ya kuanza', 'Start date'),
        type: FType.date,
      ),
      FSpec(
        'end_date',
        l.t('Tarehe ya mwisho (siku)', 'End date (days)'),
        type: FType.date,
        required: false,
      ),
      FSpec(
        'start_time',
        l.t('Saa ya kuanza (saa)', 'Start time (hours)'),
        type: FType.time,
        required: false,
      ),
      FSpec(
        'end_time',
        l.t('Saa ya mwisho (saa)', 'End time (hours)'),
        type: FType.time,
        required: false,
      ),
      FSpec(
        'reason_type',
        l.t('Sababu', 'Reason'),
        type: FType.choice,
        options: [
          for (final r in const [
            'medical',
            'official',
            'professional',
            'emergency',
            'other',
          ])
            AppPickerOption(id: r, label: humanize(r)),
        ],
      ),
      FSpec(
        'reason_description',
        l.t('Maelezo', 'Description'),
        type: FType.multiline,
        minLength: 5,
      ),
      FSpec(
        'attachment',
        l.t('Kiambatisho (hiari)', 'Attachment (optional)'),
        type: FType.file,
        required: false,
      ),
    ],
    onSubmit: (v, files) async {
      final hours = v['time_mode'] == 'hours';
      final body = <String, String>{
        'student_id': studentId,
        'time_mode': v['time_mode'] ?? 'days',
        'reason_type': v['reason_type']!,
        'reason_description': v['reason_description']!,
      };
      if (hours) {
        if (v['start_time'] == null || v['end_time'] == null) {
          throw FormError(
            l.t('Weka saa za kuanza na kumaliza', 'Set start and end time'),
          );
        }
        body['start_date_hours'] = v['start_date']!;
        body['start_time'] = v['start_time']!;
        body['end_time'] = v['end_time']!;
      } else {
        final end = v['end_date'] ?? v['start_date']!;
        final a = DateTime.parse(v['start_date']!);
        final b = DateTime.parse(end);
        if (b.isBefore(a)) {
          throw FormError(
            l.t(
              'Tarehe ya mwisho ni kabla ya kuanza',
              'End date is before the start date',
            ),
          );
        }
        body['start_date'] = v['start_date']!;
        body['end_date'] = end;
        body['days_count'] = '${b.difference(a).inDays + 1}';
      }
      final file = files['attachment'];
      final res = file?.path == null
          ? await api.send('/student-leave', body)
          : await api.upload(
              '/student-leave',
              fields: body,
              files: [
                await http.MultipartFile.fromPath('attachment', file!.path!),
              ],
            );
      return resultMessage(res, l.t('Ombi limetumwa', 'Request submitted'));
    },
  );
}

// ---------------------------------------------------------------------------
// Tasks
// ---------------------------------------------------------------------------

/// Assign a task for a session, or resubmit a rejected one.
/// Loads `GET /sessions/tasks/form` for create (locked date/time + can_assign).
Future<String?> showTaskForm(
  BuildContext context, {
  required int sessionId,
  required String date,
  String? sessionLabel,
  int? taskId,
  Map<String, dynamic>? initial,
}) {
  return showAssignTaskSheet(
    context,
    sessionId: sessionId,
    date: date,
    sessionLabel: sessionLabel,
    taskId: taskId,
    initial: initial,
  );
}

// ---------------------------------------------------------------------------
// Registry
// ---------------------------------------------------------------------------

final Map<String, ModuleBuilder> teacherModules = {
  // Teaching
  'timetable': (c) => const TeacherTimetableScreen(),
  'hub-inventory': (c) => const TeacherInventoryScreen(),
  'hub-black-book': (c) => const TeacherBlackBookHub(),
  'my-class': (c) => const TeacherMyClassScreen(),
  'tasks': (_) => const TeacherMyTasksScreen(),
  'my-tasks': (_) => const TeacherMyTasksScreen(),
  'scheme-of-work': (c) => const TeacherSchemeOfWorkScreen(),
  'lesson-plans': (c) => const TeacherLessonPlansScreen(),
  'calendar': (c) => const TeacherCalendarScreen(),
  'department-logbook': (c) => const TeacherDepartmentLogbookScreen(),
  'hub-exams': (c) => const TeacherExamsHubScreen(),
  'add-results': (c) => const TeacherAddResultsScreen(),
  'assignments': (c) => const TeacherAssignmentsScreen(),

  // Exams (dedicated screens)
  'exam-supervise': (c) => const TeacherSuperviseExamsScreen(),
  'exam-supervise-timetable': (c) => _p(
    c,
    'Ratiba ya usimamizi',
    'Supervision timetable',
    '/exams/supervise/timetable',
    icon: Icons.schedule_rounded,
    color: _blue,
  ),
  'exam-papers': (c) => const TeacherExamPapersScreen(),
  'exam-paper-approvals': (c) => const TeacherExamPaperApprovalsScreen(),
  // Academic marks approvals — NOT exam-paper-approvals.
  'exam-approvals': (c) => const TeacherResultApprovalsScreen(),
  'result-approvals': (c) => const TeacherResultApprovalsScreen(),
  'exam-attendance': (c) => const TeacherExamAttendanceScreen(),

  // HR
  'system-attendance': (c) => const TeacherSystemAttendanceScreen(),
  'system-attendance-history': (c) =>
      const TeacherSystemAttendanceHistoryScreen(),
  'home-packages': (c) => const TeacherHomePackagesScreen(),
  'subject-notes': (c) => const TeacherSubjectNotesScreen(),
  'notes': (c) => const TeacherSubjectNotesScreen(),
  'past-papers': (c) => const TeacherSubjectNotesScreen.pastPapers(),
  'subject-students': (c) => const TeacherSubjectStudentsScreen(),
  'my-subjects': (c) => const TeacherMySubjectsScreen(),
  'subject-results': (c) => const TeacherSubjectResultsScreen(),
  'add-subject-results': (c) => const TeacherSubjectResultsScreen(),
  'edit-subject-results': (c) => const TeacherSubjectResultsScreen.edit(),
  'view-subject-results': (c) => const TeacherSubjectResultsScreen.view(),
  'my-attendance': (c) => const TeacherAttendanceHistoryScreen(),
  'profile': (c) => const TeacherProfileScreen(embedded: false),
  'permission-approvals': (c) {
    final l = c.read<LocaleProvider>();
    String? id(Map<String, dynamic> m) =>
        pickId(m, ['permissionID', 'permission_id', 'id']);
    const ids = {
      'permissionID': ['permission_id', 'id'],
    };
    return _p(
      c,
      'Idhini za ruhusa',
      'Permission approvals',
      '/permission-approvals',
      icon: Icons.approval_rounded,
      color: _orange,
      actions: [
        openAction(
          label: l.t('Maendeleo', 'Progress'),
          pathOf: (m) => id(m) == null
              ? null
              : '/permissions/progress?permissionID=${id(m)}',
        ),
        downloadAction(
          label: 'PDF',
          filename: 'permission',
          pathOf: (m) => id(m) == null ? null : '/permissions/${id(m)}/pdf',
        ),
        formAction(
          label: l.t('Idhinisha', 'Approve'),
          icon: Icons.check_circle_outline_rounded,
          color: AppColors.success,
          pathOf: (m) => id(m) == null ? null : '/permission-approvals/approve',
          fields: (ctx, m) => [
            FSpec(
              'comment',
              l.t('Maoni (hiari)', 'Comment (optional)'),
              type: FType.multiline,
              required: false,
            ),
          ],
          extraBody: (m) => {'permissionID': id(m)},
          alias: {
            'comment': const ['remarks', 'comments'],
            ...ids,
          },
        ),
        formAction(
          label: l.t('Kataa', 'Reject'),
          icon: Icons.cancel_outlined,
          color: AppColors.error,
          pathOf: (m) => id(m) == null ? null : '/permission-approvals/reject',
          fields: (ctx, m) => [
            FSpec(
              'rejection_reason',
              l.t('Sababu ya kukataa', 'Reason'),
              type: FType.multiline,
              minLength: 5,
            ),
          ],
          extraBody: (m) => {'permissionID': id(m)},
          alias: {
            'rejection_reason': const ['reason', 'comment', 'remarks'],
            ...ids,
          },
        ),
      ],
    );
  },
  'student-leave': (c) {
    final l = c.read<LocaleProvider>();
    String? id(Map<String, dynamic> m) =>
        pickId(m, ['leaveID', 'leave_id', 'studentLeaveID', 'id']);
    return _p(
      c,
      'Ruhusa za wanafunzi',
      'Student leave',
      '/student-leave/requests',
      icon: Icons.child_care_rounded,
      color: _pink,
      fabLabel: l.t('Ombi jipya', 'New request'),
      onFab: _newStudentLeave,
      actions: [
        openAction(
          label: l.t('Maelezo', 'Details'),
          pathOf: (m) => id(m) == null ? null : '/student-leave/${id(m)}',
        ),
        openAction(
          label: l.t('Maendeleo', 'Progress'),
          icon: Icons.timeline_rounded,
          pathOf: (m) =>
              id(m) == null ? null : '/student-leave/${id(m)}/progress',
        ),
      ],
    );
  },

  // Goals & performance (HR & Goals — match website menus)
  'goals': (_) => const TeacherGoalsHubScreen(),
  'goals-my': (_) => const TeacherGoalsHubScreen(),
  'goals-team': (c) => TeacherGoalsListScreen(
        path: '/goals/hod/assigned',
        fallbackTitle: c.read<LocaleProvider>().t('Malengo ya idara', 'Team Goals'),
        isTeam: true,
      ),
  'goals-hod': (c) => TeacherGoalsListScreen(
        path: '/goals/hod/assigned',
        fallbackTitle: c.read<LocaleProvider>().t('Malengo ya idara', 'Team Goals'),
        isTeam: true,
      ),
  'goals-direct': (c) => TeacherGoalsListScreen(
        path: '/goals/direct',
        fallbackTitle:
            c.read<LocaleProvider>().t('Malengo ya moja kwa moja', 'Direct Goals'),
      ),
  'goals-assigned': (c) => TeacherGoalsListScreen(
        path: '/goals/assigned',
        fallbackTitle:
            c.read<LocaleProvider>().t('Kazi zilizowekwa', 'Assigned Tasks'),
      ),
  'goals-notifications': (c) {
    final l = c.read<LocaleProvider>();
    return _p(
      c,
      'Arifa za malengo',
      'Goal notifications',
      '/goals/notifications',
      icon: Icons.notifications_active_rounded,
      color: _orange,
      fabLabel: l.t('Soma zote', 'Mark all read'),
      onFab: (ctx) async {
        final res = await ctx.read<TeacherApi>().send(
          '/goals/notifications/read-all',
        );
        return resultMessage(res, l.t('Zote zimesomwa', 'All marked as read'));
      },
      actions: [
        postAction(
          label: l.t('Weka kama imesomwa', 'Mark read'),
          pathOf: (m) {
            final id = pickId(m, ['notificationID', 'id']);
            return id == null ? null : '/goals/notifications/$id/read';
          },
        ),
      ],
    );
  },
  'sgpm': (_) => const TeacherSgpmScreen(),
  'performance': (_) => const TeacherScorecardScreen(),
  'performance-hod': (c) => _p(
    c,
    'Utendaji wa idara',
    'Department performance',
    '/performance/hod',
    icon: Icons.stacked_line_chart_rounded,
    color: _teal,
  ),

  // Feedback & conduct
  'suggestions': (_) => const TeacherFeedbackScreen.suggestions(),
  'incidents': (_) => const TeacherFeedbackScreen.incidents(),
  'character': (c) => const TeacherCharacterAssessmentScreen(),
  'character-students': (c) => const TeacherCharacterAssessmentScreen(),
  'character-history': (c) => const TeacherCharacterAssessmentScreen(),
  'black-book-report': (c) => const TeacherBlackBookReportScreen(),
  'black-book': (c) {
    final l = c.read<LocaleProvider>();
    String? id(Map<String, dynamic> m) =>
        pickId(m, ['reportID', 'report_id', 'id']);
    return _p(
      c,
      'Black book',
      'Black book',
      '/black-book/reports',
      icon: Icons.menu_book_rounded,
      color: c.palette.text,
      actions: [
        for (final a in const ['view', 'resolve', 'end-monitoring'])
          postAction(
            label: switch (a) {
              'view' => l.t('Weka kama imeonekana', 'Mark viewed'),
              'resolve' => l.t('Tatua', 'Resolve'),
              _ => l.t('Maliza ufuatiliaji', 'End monitoring'),
            },
            icon: switch (a) {
              'view' => Icons.visibility_rounded,
              'resolve' => Icons.task_alt_rounded,
              _ => Icons.stop_circle_outlined,
            },
            pathOf: (m) =>
                id(m) == null ? null : '/black-book/reports/${id(m)}/$a',
          ),
      ],
    );
  },
  'black-book-stats': (c) => _p(
    c,
    'Takwimu za black book',
    'Black book analytics',
    '/black-book/analytics',
    icon: Icons.bar_chart_rounded,
    color: c.palette.text,
  ),
  'duty-book': (c) => const TeacherDutyBookScreen(),
  'store-requisitions': (c) => const TeacherStoreRequisitionsScreen(),
  'learning-portal': (c) => const TeacherLearningPortalScreen(),
  'student-portal-materials': (c) => const TeacherLearningPortalScreen(),
  'pocket-money': (c) => const TeacherPocketMoneyScreen(),
  'announcements': (c) => const TeacherAnnouncementsScreen(),
};

/// Actions for drill-down pages opened through `/teacher/view`.
List<TeacherItemAction> viewActionsFor(BuildContext context, String? profile) {
  final l = context.read<LocaleProvider>();
  switch (profile) {
    case 'scheme':
      return [
        formAction(
          label: l.t('Ongeza maoni', 'Add remark'),
          icon: Icons.rate_review_rounded,
          pathOf: (m) {
            final scheme = pickId(m, ['schemeOfWorkID', 'scheme_of_work_id']);
            final item = pickId(m, [
              'schemeOfWorkItemID',
              'scheme_of_work_item_id',
              'item_id',
              'id',
            ]);
            return scheme == null || item == null
                ? null
                : '/scheme-of-work/$scheme/remark';
          },
          fields: (ctx, m) => [
            FSpec(
              'remark',
              l.t('Maoni', 'Remark'),
              type: FType.multiline,
              initial: s(m['remark']),
            ),
          ],
          extraBody: (m) => {
            'item_id': pickId(m, [
              'schemeOfWorkItemID',
              'scheme_of_work_item_id',
              'item_id',
              'id',
            ]),
          },
        ),
      ];
    case 'subtasks':
      String? id(Map<String, dynamic> m) =>
          pickId(m, ['subtaskID', 'subTaskID', 'sub_task_id', 'id']);
      return [
        openAction(
          label: l.t('Fungua', 'Open'),
          pathOf: (m) => id(m) == null ? null : '/goals/subtask/${id(m)}',
        ),
        postAction(
          label: l.t('Wasilisha', 'Submit'),
          icon: Icons.send_rounded,
          confirm: l.t('Wasilisha kazi ndogo hii?', 'Submit this sub-task?'),
          pathOf: (m) =>
              id(m) == null ? null : '/goals/subtask/${id(m)}/submit',
        ),
        deleteAction(
          label: l.t('Futa', 'Delete'),
          pathOf: (m) => id(m) == null ? null : '/goals/subtask/${id(m)}',
        ),
      ];
  }
  return hubActionsFor(context, profile);
}

// ===========================================================================
// My attendance (day / month)
// ===========================================================================

class TeacherAttendanceHistoryScreen extends StatefulWidget {
  const TeacherAttendanceHistoryScreen({super.key});

  @override
  State<TeacherAttendanceHistoryScreen> createState() =>
      _TeacherAttendanceHistoryScreenState();
}

class _TeacherAttendanceHistoryScreenState
    extends State<TeacherAttendanceHistoryScreen> {
  bool _month = false;
  DateTime _date = DateTime.now();
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  Map<String, Object?> get _query => _month
      ? {'filter_type': 'month', 'month': _date.month, 'year': _date.year}
      : {'filter_type': 'day', 'date': _ymd(_date)};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/attendance',
        query: _query,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      setState(() {
        _data = asMap(res['data'] ?? res);
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pick() async {
    if (_month) {
      final years = [
        for (var y = DateTime.now().year; y >= DateTime.now().year - 3; y--) y,
      ];
      final months = List.generate(12, (i) => i + 1);
      final pickedYear = await pickFromSheet(
        context: context,
        title: context.read<LocaleProvider>().t('Mwaka', 'Year'),
        options: [
          for (final y in years)
            AppPickerOption(id: '$y', label: '$y'),
        ],
      );
      if (pickedYear == null || !mounted) return;
      final pickedMonth = await pickFromSheet(
        context: context,
        title: context.read<LocaleProvider>().t('Mwezi', 'Month'),
        options: [
          for (final m in months)
            AppPickerOption(
              id: '$m',
              label: m.toString().padLeft(2, '0'),
            ),
        ],
      );
      if (pickedMonth == null || !mounted) return;
      setState(() {
        _date = DateTime(
          int.parse(pickedYear.id),
          int.parse(pickedMonth.id),
          1,
        );
      });
      await _load();
      return;
    }
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(DateTime.now().year - 3),
      lastDate: DateTime.now(),
    );
    if (d != null) {
      setState(() => _date = d);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final title = s(_data?['title']).isEmpty
        ? l.t('Mahudhurio yangu', 'My attendance')
        : s(_data?['title']);
    final label = _month
        ? '${_date.year}-${_date.month.toString().padLeft(2, '0')}'
        : _ymd(_date);
    final stats = asMap(_data?['statistics']);
    final records = asMaps(_data?['daily_records']);
    final person = asMap(_data?['person']);
    final daySummary = asMap(_data?['day_summary']);

    return AppScreenScaffold(
      title: title,
      subtitle: s(_data?['period_label']).isEmpty
          ? null
          : s(_data?['period_label']),
      actions: [
        IconButton(
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
          onPressed: () => downloadAndOpen(
            context,
            '/attendance/pdf',
            query: _query,
            filename: 'My_Attendance',
          ),
        ),
      ],
      body: Column(
        children: [
          Container(
            color: context.palette.card,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(l.t('Siku', 'Day')),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(l.t('Mwezi', 'Month')),
                      ),
                    ],
                    selected: {_month},
                    onSelectionChanged: (v) {
                      setState(() => _month = v.first);
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                ActionChip(
                  avatar: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(label),
                  onPressed: _pick,
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const SkeletonList()
                : _error != null
                ? AppEmptyState(
                    title: _error!,
                    actionLabel: l.t('Jaribu tena', 'Try again'),
                    onAction: _load,
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 40),
                      children: [
                        if (s(person['name']).isNotEmpty)
                          Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                            child: Text(
                              [
                                s(person['name']),
                                s(person['employee_number']),
                                if (s(_data?['work_start_time']).isNotEmpty)
                                  '${s(_data?['work_start_time'])}–${s(_data?['work_end_time'])}',
                              ].where((e) => e.isNotEmpty).join(' · '),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                color: context.palette.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (stats.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                            child: Text(
                              l.t('Muhtasari', 'Summary'),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: context.palette.muted,
                              ),
                            ),
                          ),
                          for (final e in stats.entries)
                            if (e.value is! Map && e.value is! List)
                              _attRow(
                                context,
                                humanize(e.key),
                                formatValue(e.value, l),
                                Icons.insights_rounded,
                                _green,
                              ),
                        ],
                        if (daySummary.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                            child: Text(
                              l.t('Muhtasari wa siku', 'Day summary'),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: context.palette.muted,
                              ),
                            ),
                          ),
                          for (final e in daySummary.entries)
                            if (e.value is! Map && e.value is! List)
                              _attRow(
                                context,
                                humanize(e.key),
                                formatValue(e.value, l),
                                Icons.today_rounded,
                                _blue,
                              ),
                        ],
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                          child: Text(
                            l.t('Rekodi', 'Daily records'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: context.palette.muted,
                            ),
                          ),
                        ),
                        if (records.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              l.t('Hakuna rekodi', 'No records'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                color: context.palette.muted,
                              ),
                            ),
                          )
                        else
                          for (final r in records)
                            _attRow(
                              context,
                              s(r['date'] ?? r['day'] ?? r['label'] ?? titleOf(r)),
                              [
                                s(r['status'] ?? r['status_label']),
                                s(r['check_in'] ?? r['time_in']),
                                s(r['check_out'] ?? r['time_out']),
                                s(r['remark'] ?? r['notes']),
                              ].where((e) => e.isNotEmpty).join(' · '),
                              Icons.fingerprint_rounded,
                              _green,
                            ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

Widget _attRow(
  BuildContext context,
  String title,
  String subtitle,
  IconData icon,
  Color color,
) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: context.palette.card,
      border: Border(
        bottom: BorderSide(color: context.palette.border, width: 0.8),
      ),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.isEmpty ? '—' : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11,
                    color: context.palette.muted,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ===========================================================================
// Profile — GET /profile (identity, TANGE, personal, employment, timeline)
// ===========================================================================

class TeacherProfileScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const TeacherProfileScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  bool _bioLoading = true;
  bool _appLock = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _load();
      await _refreshBio();
    });
  }

  Future<void> _refreshBio() async {
    final bio = BiometricAuthService.instance;
    final available = await bio.isAvailable();
    final enabled = await bio.isEnabled();
    final hasCreds = await bio.hasCredentials();
    await AppLockService.instance.init();
    if (!mounted) return;
    setState(() {
      _bioAvailable = available;
      _bioEnabled = enabled && hasCreds;
      _appLock = AppLockService.instance.isEnabled;
      _bioLoading = false;
    });
  }

  Future<String?> _askPassword(LocaleProvider locale) async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 16,
          ),
          child: Material(
            color: ctx.palette.sheet,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ctx.palette.divider,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    locale.t('Weka nenosiri', 'Enter password'),
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: locale.t('Nenosiri', 'Password'),
                    ),
                    onSubmitted: (v) => Navigator.pop(ctx, v),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      child: Text(
                        locale.t('Endelea', 'Continue'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    controller.dispose();
    return result;
  }

  Future<void> _toggleBio(bool value) async {
    final locale = context.read<LocaleProvider>();
    final auth = context.read<AuthProvider>();
    final bio = BiometricAuthService.instance;
    try {
      if (value) {
        final available = await bio.isAvailable();
        if (!available) {
          if (!mounted) return;
          setState(() => _bioEnabled = false);
          showAppToast(
            context,
            locale.t(
              'Kifaa hakina alama ya kidole',
              'This device has no fingerprint sensor',
            ),
            error: true,
          );
          return;
        }
        var has = await bio.hasCredentials();
        if (!has) {
          final password = await _askPassword(locale);
          if (password == null || password.isEmpty) {
            if (mounted) setState(() => _bioEnabled = false);
            return;
          }
          final loginId = auth.email.trim().isNotEmpty
              ? auth.email.trim()
              : auth.userName.trim();
          if (loginId.isEmpty) {
            if (!mounted) return;
            setState(() => _bioEnabled = false);
            showAppToast(
              context,
              locale.t(
                'Haikuweza kuhifadhi akaunti ya kuingia',
                'Could not save login credentials',
              ),
              error: true,
            );
            return;
          }
          await bio.stashCredentials(email: loginId, password: password);
          has = true;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          if (!mounted) return;
        }
        final result = await bio.authenticateDetailed(
          reason: locale.t(
            'Thibitisha alama ya kidole',
            'Confirm your fingerprint',
          ),
        );
        if (!mounted) return;
        if (!result.ok) {
          setState(() => _bioEnabled = false);
          if (result.fail == BioAuthFail.cancelled) return;
          showAppToast(
            context,
            locale.t(
              'Imeshindwa kuthibitisha alama ya kidole. Jaribu tena',
              'Could not confirm fingerprint. Try again',
            ),
            error: true,
          );
          return;
        }
        await bio.setEnabled(true);
      } else {
        await bio.setEnabled(false);
        await AppLockService.instance.setEnabled(false);
        _appLock = false;
      }
      if (!mounted) return;
      setState(() => _bioEnabled = value);
      showAppToast(
        context,
        value
            ? locale.t('Alama ya kidole imewashwa', 'Fingerprint login enabled')
            : locale.t('Alama ya kidole imezimwa', 'Fingerprint login disabled'),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _bioEnabled = false);
      showAppToast(
        context,
        locale.t('Hitilafu ya alama ya kidole', 'Fingerprint setup failed'),
        error: true,
      );
    }
  }

  Future<void> _toggleAppLock(bool value) async {
    final locale = context.read<LocaleProvider>();
    if (value && !_bioEnabled) {
      showAppToast(
        context,
        locale.t(
          'Washa alama ya kidole kwanza',
          'Enable fingerprint login first',
        ),
        error: true,
      );
      return;
    }
    await AppLockService.instance.setEnabled(value);
    if (!mounted) return;
    setState(() => _appLock = value);
  }

  Future<void> _load() async {
    try {
      final res = await context.read<TeacherApi>().profile();
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
      context.read<TeacherProvider>().load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Map<String, dynamic> get _identity => asMap(_data?['identity']);
  Map<String, dynamic> get _tange => asMap(_data?['tange']);
  Map<String, dynamic> get _personal => asMap(_data?['personal']);
  Map<String, dynamic> get _employment => asMap(_data?['employment']);
  Map<String, dynamic> get _timeline => asMap(_data?['service_timeline']);
  Map<String, dynamic> get _account => asMap(_data?['account']);

  List<String> get _editable {
    final raw = _data?['editable_fields'];
    if (raw is List) {
      return raw.map((e) => '$e').where((e) => e != 'image').toList();
    }
    return const [
      'first_name',
      'middle_name',
      'last_name',
      'gender',
      'phone_number',
      'email',
      'national_id',
      'bank_account_number',
      'tsc_number',
      'establishment_rank',
      'salary_scale',
      'position',
      'work_station',
      'date_of_birth',
      'date_hired',
      'date_confirmed',
      'date_current_rank',
      'date_of_retirement',
      'qualification',
      'specialization',
      'subjects_teaching',
      'address',
    ];
  }

  String get _photo {
    final fromIdentity = s(_identity['image_url']);
    if (fromIdentity.isNotEmpty) return fromIdentity;
    final caps = context.read<TeacherProvider>().caps['teacher'];
    if (caps is Map) return s(caps['photo'] ?? caps['image_url']);
    return '';
  }

  Future<void> _pickAndUpload(
    String path,
    String field,
    String okSw,
    String okEn,
  ) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    final file = r?.files.single;
    if (file?.path == null || !mounted) return;
    try {
      final res = await api.upload(
        path,
        files: [await http.MultipartFile.fromPath(field, file!.path!)],
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t(okSw, okEn)));
      final auth = context.read<AuthProvider>();
      final teacher = context.read<TeacherProvider>();
      if (path.contains('image') || field.contains('image')) {
        final data = asMap(res['data'] ?? res);
        final url = s(
          data['image_url'] ??
              data['photo'] ??
              data['url'] ??
              res['image_url'] ??
              res['photo'],
        );
        if (url.isNotEmpty) await auth.updatePhoto(url);
        await teacher.load();
      }
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      if (path.contains('image')) {
        final uploaded = _photo;
        if (uploaded.isNotEmpty) await auth.updatePhoto(uploaded);
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  dynamic _initialFor(String key) {
    for (final m in [_identity, _personal, _employment, _timeline, _account]) {
      if (m.containsKey(key) && m[key] != null) return m[key];
    }
    return null;
  }

  Future<void> _edit() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final keys = _editable;
    if (keys.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna sehemu za kuhariri', 'No editable fields'),
        error: true,
      );
      return;
    }
    final msg = await showSpecForm(
      context,
      title: l.t('Hariri wasifu', 'Edit profile'),
      submit: l.t('Hifadhi', 'Save'),
      fields: [
        for (final k in keys)
          FSpec(
            k,
            humanize(k),
            required: const {
              'first_name',
              'last_name',
              'gender',
              'phone_number',
              'email',
              'national_id',
            }.contains(k),
            initial: s(_initialFor(k)),
            type: switch (k) {
              'gender' => FType.choice,
              'phone_number' => FType.phone,
              _ => k.contains('date') ? FType.date : FType.text,
            },
            options: k == 'gender'
                ? const [
                    AppPickerOption(id: 'Male', label: 'Male'),
                    AppPickerOption(id: 'Female', label: 'Female'),
                  ]
                : const [],
          ),
      ],
      onSubmit: (v, _) async {
        final res = await api.send('/profile/update', v);
        return resultMessage(
          res,
          l.t('Wasifu umehifadhiwa', 'Profile saved'),
        );
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _changePassword() async {
    final l = context.read<LocaleProvider>();
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final msg = await showFormSheet(
      context: context,
      title: l.t('Badilisha nenosiri', 'Change password'),
      submitLabel: l.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        ChangePasswordFields(current: current, next: next, confirm: confirm),
      ],
      onSubmit: () async {
        if (current.text.isEmpty || next.text.length < 8) {
          throw FormError(
            l.t(
              'Nenosiri jipya liwe na angalau herufi 8',
              'New password must be at least 8 characters',
            ),
          );
        }
        if (next.text != confirm.text) {
          throw FormError(
            l.t('Manenosiri hayafanani', 'Passwords do not match'),
          );
        }
        final res = await context.read<TeacherApi>().send('/password/change', {
          'current_password': current.text,
          'new_password': next.text,
          'new_password_confirmation': confirm.text,
        });
        return resultMessage(
          res,
          l.t('Nenosiri limebadilishwa', 'Password changed'),
        );
      },
    );
    current.dispose();
    next.dispose();
    confirm.dispose();
    if (msg != null && mounted) showAppToast(context, msg);
  }

  Widget _infoTable(Map<String, dynamic> data) {
    final l = context.read<LocaleProvider>();
    final rows = [
      for (final e in data.entries)
        if (s(e.value).isNotEmpty &&
            e.value is! Map &&
            e.value is! List &&
            e.key != 'has_user_account' &&
            e.key != 'has_signature' &&
            e.key != 'signature_url')
          (humanize(e.key), formatValue(e.value, l)),
    ];
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          l.t('Hakuna taarifa', 'No information'),
          style: TextStyle(color: context.palette.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.1),
          1: FlexColumnWidth(1.6),
        },
        border: TableBorder(
          horizontalInside: BorderSide(
            color: context.palette.border.withValues(alpha: 0.9),
          ),
        ),
        children: [
          for (var i = 0; i < rows.length; i++)
            TableRow(
              decoration: BoxDecoration(
                color: i.isEven ? context.palette.chip : context.palette.card,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Text(
                    rows[i].$1,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      color: context.palette.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Text(
                    rows[i].$2,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _actionIcon({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) {
    final color = active ? const Color(0xFF2E7D32) : AppColors.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsTab(LocaleProvider l, ThemeModeProvider themeMode) {
    final palette = context.palette;
    final appearance = themeMode.followsSystem
        ? l.t('Fuata kifaa', 'Follow device')
        : themeMode.isDarkOf(context)
            ? l.t('Giza', 'Dark')
            : l.t('Nyeupe', 'Light');
    final rows = <(String, String, VoidCallback)>[
      (
        l.t('Lugha', 'Language'),
        l.isSwahili ? 'Kiswahili' : 'English',
        () => showLanguagePickerSheet(context),
      ),
      (
        l.t('Muonekano', 'Appearance'),
        appearance,
        () async {
          final picked = await showAppPickerSheet(
            context: context,
            title: l.t('Muonekano', 'Appearance'),
            options: [
              AppPickerOption(id: 'light', label: l.t('Nyeupe', 'Light')),
              AppPickerOption(id: 'dark', label: l.t('Giza', 'Dark')),
              AppPickerOption(
                id: 'system',
                label: l.t('Fuata kifaa', 'Follow device'),
              ),
            ],
          );
          if (picked == null || !mounted) return;
          await themeMode.setMode(switch (picked.id) {
            'dark' => ThemeMode.dark,
            'system' => ThemeMode.system,
            _ => ThemeMode.light,
          });
        },
      ),
      (
        l.t('Kuhusu', 'About'),
        'ShuleXpert',
        () => context.push('/about'),
      ),
    ];
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 0),
      itemBuilder: (context, i) {
        final row = rows[i];
        return Material(
          color: i.isEven ? palette.chip : palette.card,
          child: ListTile(
            dense: true,
            title: Text(
              row.$1,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11,
                color: palette.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  row.$2,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.edit_outlined, size: 16, color: palette.muted),
              ],
            ),
            onTap: row.$3,
          ),
        );
      },
    );
  }

  Widget _securityTab(LocaleProvider l) {
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Material(
          color: palette.chip,
          child: ListTile(
            dense: true,
            title: Text(
              l.t('Badilisha nenosiri', 'Change password'),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
            trailing: Icon(Icons.edit_outlined, size: 16, color: palette.muted),
            onTap: _changePassword,
          ),
        ),
        if (!_bioLoading)
          Material(
            color: palette.card,
            child: SwitchListTile(
              dense: true,
              value: _bioEnabled,
              onChanged: _bioAvailable
                  ? _toggleBio
                  : (_) {
                      showAppToast(
                        context,
                        l.t(
                          'Kifaa hakina alama ya kidole',
                          'This device has no fingerprint sensor',
                        ),
                        error: true,
                      );
                    },
              title: Text(
                l.t('Ingia kwa alama ya kidole', 'Fingerprint login'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
              activeThumbColor: AppColors.primary,
            ),
          ),
        if (!_bioLoading && _bioAvailable && _bioEnabled)
          Material(
            color: palette.chip,
            child: SwitchListTile(
              dense: true,
              value: _appLock,
              onChanged: _toggleAppLock,
              title: Text(
                l.t(
                  'Funga programu baada ya muda',
                  'Lock app when idle',
                ),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
              activeThumbColor: AppColors.primary,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final themeMode = context.watch<ThemeModeProvider>();
    final identity = _identity;
    final tange = _tange;
    final alert = asMap(tange['retirement_alert']);
    final missing = (tange['missing_fields'] is List)
        ? (tange['missing_fields'] as List).map((e) => '$e').toList()
        : const <String>[];
    final name = s(identity['full_name']).isNotEmpty
        ? s(identity['full_name'])
        : [
            s(identity['first_name']),
            s(identity['last_name']),
          ].where((e) => e.isNotEmpty).join(' ');
    final photo = _photo;
    final pct = tange['completion_percent'];

    return AppScreenScaffold(
      title: s(_data?['title']).isEmpty
          ? l.t('Wasifu wangu', 'My profile')
          : s(_data?['title']),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: 'TANGE PDF',
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
          onPressed: () =>
              downloadAndOpen(context, '/profile/pdf', filename: 'TANGE'),
        ),
      ],
      body: _loading
          ? const SkeletonList()
          : _data == null
          ? Center(child: Text(_error ?? ''))
          : DefaultTabController(
              length: 6,
              child: Column(
                children: [
                  Container(
                    color: context.palette.card,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => _pickAndUpload(
                                '/profile/image',
                                'teacher_image',
                                'Picha imebadilishwa',
                                'Photo updated',
                              ),
                              child: CircleAvatar(
                                radius: 28,
                                backgroundColor: AppColors.primary.withValues(
                                  alpha: 0.12,
                                ),
                                backgroundImage: photo.isEmpty
                                    ? null
                                    : NetworkImage(photo),
                                child: photo.isEmpty
                                    ? const Icon(
                                        Icons.person_rounded,
                                        color: AppColors.primary,
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name.isEmpty ? '—' : name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    [
                                      s(identity['employee_number']),
                                      s(identity['position']),
                                      s(identity['status']),
                                    ].where((e) => e.isNotEmpty).join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 11,
                                      color: context.palette.muted,
                                    ),
                                  ),
                                  if (pct != null) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Text(
                                          'TANGE $pct%',
                                          style: const TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: LinearProgressIndicator(
                                            minHeight: 4,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            value:
                                                ((pct is num
                                                            ? pct.toDouble()
                                                            : 0) /
                                                        100)
                                                    .clamp(0, 1),
                                            color: AppColors.primary,
                                            backgroundColor:
                                                context.palette.chip,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (missing.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                l.t(
                                  'Inakosekana: ${missing.take(3).join(', ')}',
                                  'Missing: ${missing.take(3).join(', ')}',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 10,
                                  color: context.palette.muted,
                                ),
                              ),
                            ),
                          ),
                        if (alert.isNotEmpty)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _orange.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              s(alert['message']),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w700,
                                color: _orange,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _actionIcon(
                                icon: Icons.edit_rounded,
                                label: l.t('Hariri', 'Edit'),
                                onTap: _edit,
                              ),
                              _actionIcon(
                                icon: Icons.fingerprint_rounded,
                                label: l.t(
                                  'Ingia kwa kidole',
                                  'Fingerprint',
                                ),
                                active: _bioEnabled,
                                onTap: _bioLoading
                                    ? () {}
                                    : () => _toggleBio(!_bioEnabled),
                              ),
                              _actionIcon(
                                icon: Icons.lock_rounded,
                                label: l.t('Nenosiri', 'Password'),
                                onTap: _changePassword,
                              ),
                              _actionIcon(
                                icon: Icons.draw_rounded,
                                label: l.t('Sahihi', 'Sign'),
                                onTap: () => _pickAndUpload(
                                  '/signature',
                                  'signature',
                                  'Sahihi imehifadhiwa',
                                  'Signature saved',
                                ),
                              ),
                              _actionIcon(
                                icon: Icons.logout_rounded,
                                label: l.t('Toka', 'Logout'),
                                onTap: () async {
                                  context.read<BoardProvider>().reset();
                                  context.read<TeacherProvider>().reset();
                                  context.read<ParentProvider>().reset();
                                  await context.read<AuthProvider>().logout();
                                  if (context.mounted) context.go('/login');
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Material(
                    color: context.palette.card,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: context.palette.muted,
                      indicatorColor: AppColors.primary,
                      labelStyle: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                      tabs: [
                        Tab(text: l.t('Binafsi', 'Personal')),
                        Tab(text: l.t('Ajira', 'Employment')),
                        Tab(text: l.t('Huduma', 'Service')),
                        Tab(text: l.t('Akaunti', 'Account')),
                        Tab(text: l.t('Mipangilio', 'Settings')),
                        Tab(text: l.t('Usalama', 'Security')),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _infoTable(_personal),
                        _infoTable(_employment),
                        _infoTable(_timeline),
                        _infoTable(_account),
                        _settingsTab(l, themeMode),
                        _securityTab(l),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
