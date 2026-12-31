import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

TextStyle _tBold(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 15,
  fontWeight: FontWeight.w800,
  color: context.palette.text,
);

TextStyle _tBody(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: context.palette.text,
  height: 1.35,
);

TextStyle _tMuted(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: AppColors.textSecondary,
);

const _defaultStages = <(String, String)>[
  ('Introduction', '5 minutes'),
  ('Competence development', '15 minutes'),
  ('Design', '15 minutes'),
  ('Realization', '5 minutes'),
];

BoxDecoration _card(BuildContext context) => BoxDecoration(
  color: context.palette.card,
  borderRadius: BorderRadius.circular(16),
  border: Border.all(color: context.palette.border, width: 0.8),
);

String _fmtTime(dynamic v) {
  final t = s(v);
  if (t.length >= 5) return t.substring(0, 5);
  return t;
}

Future<Map<String, dynamic>> _load(
  TeacherApi api,
  String path, {
  Map<String, Object?> query = const {},
}) async {
  final res = await api.page(path, query: query);
  if (res['success'] == false) {
    throw FormError(
      s(res['message']).isNotEmpty
          ? s(res['message'])
          : s(res['error']).isNotEmpty
          ? s(res['error'])
          : 'Request failed',
    );
  }
  return asMap(res['data'] ?? res);
}

Widget _sectionTitle(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
  child: Text(text, style: _tBold(context)),
);

Widget _hero({
  required String title,
  required String subtitle,
  IconData icon = Icons.menu_book_rounded,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Colors.white.withValues(alpha: 0.9)),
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
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

// ===========================================================================
// Shared list card + action sheet
// ===========================================================================

class _LpAction {
  final String id;
  final String label;
  final IconData icon;
  const _LpAction(this.id, this.label, this.icon);
}

Future<String?> _lpActions({
  required BuildContext context,
  required String title,
  required List<_LpAction> actions,
}) {
  if (actions.isEmpty) return Future.value(null);
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bottom = MediaQuery.of(ctx).padding.bottom;
      return Container(
        decoration: BoxDecoration(
          color: ctx.palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Text(
                title.toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Divider(height: 1, color: ctx.palette.border),
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0)
                Divider(height: 1, indent: 56, color: ctx.palette.border),
              ListTile(
                leading: Icon(actions[i].icon, color: ctx.palette.text),
                title: Text(
                  actions[i].label,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ctx.palette.text,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, actions[i].id),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                minVerticalPadding: 16,
              ),
            ],
          ],
        ),
      );
    },
  );
}

// ===========================================================================
// Hub — subjects
// ===========================================================================

class TeacherLessonPlansScreen extends StatefulWidget {
  const TeacherLessonPlansScreen({super.key});

  @override
  State<TeacherLessonPlansScreen> createState() =>
      _TeacherLessonPlansScreenState();
}

class _TeacherLessonPlansScreenState extends State<TeacherLessonPlansScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final data = await _load(context.read<TeacherApi>(), '/lesson-plans');
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  List<Map<String, dynamic>> get _subjects =>
      asMaps(_data?['subjects'] ?? _data?['class_subjects'] ?? _data?['items']);

  Future<void> _pickAndOpen() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final subjects = _subjects;
    if (subjects.isEmpty) return;

    final subPick = await pickFromSheet(
      context: context,
      title: l.t('Chagua somo', 'Choose subject'),
      options: [
        for (var i = 0; i < subjects.length; i++)
          AppPickerOption(
            id: '$i',
            label: [
              s(subjects[i]['subject_name'] ?? subjects[i]['subject']),
              s(subjects[i]['class_name'] ?? subjects[i]['class']),
            ].where((e) => e.isNotEmpty).join(' · '),
          ),
      ],
    );
    if (subPick == null || !mounted) return;
    final sub = subjects[int.parse(subPick.id)];
    final subjectId = asInt(
      sub['subjectID'] ?? sub['subject_id'] ?? sub['subjectId'],
    );
    if (subjectId == null) return;
    final subjectName = s(sub['subject_name'] ?? sub['subject']);
    final year = asInt(_data?['current_year']) ?? DateTime.now().year;

    try {
      final res = await api.page(
        '/sessions/by-subject',
        query: {'subjectID': subjectId},
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['error']).isNotEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final sessions = asMaps(
        res['sessions'] ?? asMap(res['data'])['sessions'],
      );
      if (sessions.isEmpty) {
        showAppToast(
          context,
          l.t('Hakuna vipindi', 'No sessions for this subject'),
          error: true,
        );
        return;
      }
      final sessPick = await pickFromSheet(
        context: context,
        title: l.t('Chagua kipindi', 'Choose session'),
        options: [
          for (var i = 0; i < sessions.length; i++)
            AppPickerOption(
              id: '$i',
              label: [
                s(sessions[i]['day']),
                [
                  _fmtTime(sessions[i]['start_time']),
                  _fmtTime(sessions[i]['end_time']),
                ].where((e) => e.isNotEmpty).join(' – '),
                [
                  s(sessions[i]['class_name']),
                  s(sessions[i]['subclass_name']),
                ].where((e) => e.isNotEmpty).join(' '),
              ].where((e) => e.isNotEmpty).join(' · '),
            ),
        ],
      );
      if (sessPick == null || !mounted) return;
      final session = sessions[int.parse(sessPick.id)];
      final sid = asInt(session['session_timetableID'] ?? session['id']);
      if (sid == null) return;
      context.push(
        '/teacher/lesson-plans/session',
        extra: {
          'session_timetableID': sid,
          'subject_name': s(session['subject_name']).isEmpty
              ? subjectName
              : s(session['subject_name']),
          'class_name': [
            s(session['class_name']),
            s(session['subclass_name']),
          ].where((e) => e.isNotEmpty).join(' '),
          'day': s(session['day']),
          'start_time': s(session['start_time']),
          'end_time': s(session['end_time']),
          'year': year,
        },
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final subjects = _subjects;
    final msg = s(_data?['message']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else if (subjects.isEmpty) {
      body = AppEmptyState(
        title: msg.isEmpty ? l.t('Hakuna masomo', 'No subjects yet') : msg,
        imageHeight: 180,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _hero(
            title: l.t('Mipango ya masomo', 'Lesson plans'),
            subtitle: l.t(
              'Chagua somo na kipindi',
              'Choose subject and session',
            ),
            icon: Icons.menu_book_rounded,
          ),
          const SizedBox(height: 16),
          AppSheetField(
            label: l.t('Anza', 'Start'),
            value: null,
            placeholder: l.t('Chagua somo', 'Choose subject'),
            onTap: _pickAndOpen,
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Mipango ya masomo', 'Lesson plans'),
      subtitle: s(_data?['school_type']).isEmpty
          ? null
          : s(_data?['school_type']),
      body: body,
    );
  }
}

// ===========================================================================
// Sessions for a subject
// ===========================================================================

class TeacherLessonSessionsScreen extends StatefulWidget {
  final int subjectId;
  final String subjectName;
  final int year;
  const TeacherLessonSessionsScreen({
    super.key,
    required this.subjectId,
    required this.subjectName,
    required this.year,
  });

  @override
  State<TeacherLessonSessionsScreen> createState() =>
      _TeacherLessonSessionsScreenState();
}

class _TeacherLessonSessionsScreenState
    extends State<TeacherLessonSessionsScreen> {
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/sessions/by-subject',
        query: {'subjectID': widget.subjectId},
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['error']).isNotEmpty ? s(res['error']) : s(res['message']),
        );
      }
      setState(() {
        _sessions = asMaps(res['sessions'] ?? asMap(res['data'])['sessions']);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
        _sessions = [];
      });
    }
  }

  void _open(Map<String, dynamic> session) {
    final sid = asInt(session['session_timetableID'] ?? session['id']);
    if (sid == null) return;
    context.push(
      '/teacher/lesson-plans/session',
      extra: {
        'session_timetableID': sid,
        'subject_name': s(session['subject_name']).isEmpty
            ? widget.subjectName
            : s(session['subject_name']),
        'class_name': [
          s(session['class_name']),
          s(session['subclass_name']),
        ].where((e) => e.isNotEmpty).join(' '),
        'day': s(session['day']),
        'start_time': s(session['start_time']),
        'end_time': s(session['end_time']),
        'year': widget.year,
      },
    );
  }

  Future<void> _pickSession() async {
    final l = context.read<LocaleProvider>();
    if (_sessions.isEmpty) {
      await _fetch();
      if (!mounted) return;
    }
    if (_sessions.isEmpty) {
      showAppToast(
        context,
        _error ?? l.t('Hakuna vipindi', 'No sessions for this subject'),
        error: true,
      );
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua kipindi', 'Choose session'),
      options: [
        for (var i = 0; i < _sessions.length; i++)
          AppPickerOption(
            id: '$i',
            label: [
              s(_sessions[i]['day']),
              [
                _fmtTime(_sessions[i]['start_time']),
                _fmtTime(_sessions[i]['end_time']),
              ].where((e) => e.isNotEmpty).join(' – '),
              [
                s(_sessions[i]['class_name']),
                s(_sessions[i]['subclass_name']),
              ].where((e) => e.isNotEmpty).join(' '),
            ].where((e) => e.isNotEmpty).join(' · '),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    _open(_sessions[int.parse(picked.id)]);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    Widget body;
    if (_loading && _sessions.isEmpty && _error == null) {
      body = const SkeletonList();
    } else if (_error != null && _sessions.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else if (_sessions.isEmpty) {
      body = AppEmptyState(
        title: l.t('Hakuna vipindi', 'No sessions for this subject'),
        imageHeight: 160,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _hero(
            title: widget.subjectName,
            subtitle: '${_sessions.length} ${l.t('vipindi', 'sessions')}',
            icon: Icons.schedule_rounded,
          ),
          const SizedBox(height: 16),
          AppSheetField(
            label: l.t('Kipindi', 'Session'),
            value: null,
            placeholder: l.t('Chagua kipindi', 'Choose session'),
            icon: Icons.schedule_rounded,
            onTap: _pickSession,
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Vipindi', 'Sessions'),
      subtitle: widget.subjectName.isEmpty ? null : widget.subjectName,
      body: body,
    );
  }
}

// ===========================================================================
// Session hub — Create / Manage / View tabs (website modal)
// ===========================================================================

enum _LpFilterKind { year, singleDate, dateRange }

class TeacherLessonSessionHubScreen extends StatefulWidget {
  final int sessionId;
  final String subjectName;
  final String className;
  final String day;
  final String startTime;
  final String endTime;
  final int year;

  const TeacherLessonSessionHubScreen({
    super.key,
    required this.sessionId,
    required this.subjectName,
    required this.className,
    required this.day,
    required this.startTime,
    required this.endTime,
    required this.year,
  });

  @override
  State<TeacherLessonSessionHubScreen> createState() =>
      _TeacherLessonSessionHubScreenState();
}

class _TeacherLessonSessionHubScreenState
    extends State<TeacherLessonSessionHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late int _year;

  // Create tab
  List<Map<String, dynamic>> _dates = [];
  List<Map<String, dynamic>> _existing = [];
  bool _loadingDates = true;
  bool _loadingExisting = true;
  String? _datesError;

  // Manage / View shared filter state
  _LpFilterKind _manageKind = _LpFilterKind.year;
  _LpFilterKind _viewKind = _LpFilterKind.year;
  String? _manageFrom;
  String? _manageTo;
  String? _viewFrom;
  String? _viewTo;
  List<Map<String, dynamic>> _managePlans = [];
  List<Map<String, dynamic>> _viewPlans = [];
  bool _loadingManage = false;
  bool _loadingView = false;
  final Set<int> _selected = {};

  Map<String, dynamic> get _sessionExtra => {
    'session_timetableID': widget.sessionId,
    'subject_name': widget.subjectName,
    'class_name': widget.className,
    'day': widget.day,
    'start_time': widget.startTime,
    'end_time': widget.endTime,
  };

  void _onTabChanged() {
    if (!mounted || _tabs.indexIsChanging) return;
    setState(() {});
    if (_tabs.index == 1 && _managePlans.isEmpty) _loadManage();
    if (_tabs.index == 2 && _viewPlans.isEmpty) _loadView();
  }

  @override
  void initState() {
    super.initState();
    _year = widget.year;
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fetchDates();
      _fetchExisting();
    });
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    // Let TabBar / TabBarView deactivate first, then drop the controller.
    final tabs = _tabs;
    super.dispose();
    tabs.dispose();
  }

  Future<void> _fetchDates() async {
    setState(() => _loadingDates = true);
    try {
      final data = await _load(
        context.read<TeacherApi>(),
        '/sessions/all-for-year',
        query: {'session_timetableID': widget.sessionId, 'year': _year},
      );
      if (!mounted) return;
      setState(() {
        _dates = asMaps(data['dates']);
        _loadingDates = false;
        _datesError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDates = false;
        _datesError = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _fetchExisting() async {
    setState(() => _loadingExisting = true);
    try {
      final data = await _load(
        context.read<TeacherApi>(),
        '/lesson-plans/by-filter',
        query: {
          'session_timetableID': widget.sessionId,
          'filter_type': 'year',
          'year': _year,
        },
      );
      if (!mounted) return;
      setState(() {
        _existing = asMaps(data['lesson_plans'] ?? data['items']);
        _loadingExisting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingExisting = false;
        _existing = [];
      });
    }
  }

  Map<String, Object?> _filterQuery(
    _LpFilterKind kind,
    String? from,
    String? to,
  ) {
    if (kind == _LpFilterKind.year) {
      return {
        'session_timetableID': widget.sessionId,
        'filter_type': 'year',
        'year': _year,
      };
    }
    final f = from ?? to ?? _ymd(DateTime.now());
    final t = to ?? from ?? f;
    return {
      'session_timetableID': widget.sessionId,
      'filter_type': 'date_range',
      'from_date': f,
      'to_date': t,
    };
  }

  Future<List<Map<String, dynamic>>> _fetchFiltered(
    _LpFilterKind kind,
    String? from,
    String? to,
  ) async {
    final data = await _load(
      context.read<TeacherApi>(),
      '/lesson-plans/by-filter',
      query: _filterQuery(kind, from, to),
    );
    return asMaps(data['lesson_plans'] ?? data['items']);
  }

  Future<void> _loadManage() async {
    setState(() => _loadingManage = true);
    try {
      final list = await _fetchFiltered(_manageKind, _manageFrom, _manageTo);
      if (!mounted) return;
      setState(() {
        _managePlans = list;
        _loadingManage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _managePlans = [];
        _loadingManage = false;
      });
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _loadView() async {
    setState(() => _loadingView = true);
    try {
      final list = await _fetchFiltered(_viewKind, _viewFrom, _viewTo);
      if (!mounted) return;
      setState(() {
        _viewPlans = list;
        _loadingView = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _viewPlans = [];
        _loadingView = false;
      });
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<String?> _pickDate({String? initial}) =>
      pickDateString(context, initial: initial ?? _ymd(DateTime.now()));

  Future<void> _pickYear() async {
    final l = context.read<LocaleProvider>();
    final now = DateTime.now().year;
    final years = [for (var y = now + 1; y >= now - 3; y--) y];
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Mwaka', 'Year'),
      options: [for (final y in years) AppPickerOption(id: '$y', label: '$y')],
    );
    if (picked == null) return;
    setState(() => _year = int.parse(picked.id));
    await _fetchDates();
    await _fetchExisting();
    if (_tabs.index == 1) await _loadManage();
    if (_tabs.index == 2) await _loadView();
  }

  Future<void> _openForm({
    required String date,
    int? planId,
    int? copyFromId,
    String mode = 'edit',
  }) async {
    await context.push(
      '/teacher/lesson-plans/form',
      extra: {
        ..._sessionExtra,
        'lesson_date': date,
        if (planId != null) 'lesson_planID': planId,
        if (copyFromId != null) 'copy_from_id': copyFromId,
        'mode': mode,
      },
    );
    if (!mounted) return;
    _fetchDates();
    _fetchExisting();
    if (_tabs.index == 1) _loadManage();
    if (_tabs.index == 2) _loadView();
  }

  Future<void> _createNew(Map<String, dynamic> d) async {
    final date = s(d['date'] ?? d['lesson_date']);
    if (date.isEmpty) return;
    final existingId = asInt(d['lesson_plan_id'] ?? d['lesson_planID']);
    final has = d['has_lesson_plan'] == true || existingId != null;
    if (has && existingId != null) {
      // Already exists → open manage/edit for that date.
      await _openForm(date: date, planId: existingId, mode: 'edit');
      return;
    }
    await _openForm(date: date, mode: 'create');
  }

  Future<void> _useExisting(Map<String, dynamic> plan) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(plan['lesson_planID'] ?? plan['id']);
    if (id == null) return;
    final newDate = await _pickDate();
    if (newDate == null || !mounted) return;
    // Block if already exists for that date.
    try {
      final exists = await context.read<TeacherApi>().page(
        '/lesson-plans/check-exists',
        query: {
          'session_timetableID': widget.sessionId,
          'date': newDate,
          'lesson_date': newDate,
        },
      );
      if (exists['exists'] == true) {
        if (!mounted) return;
        showAppToast(
          context,
          l.t(
            'Mpango upo kwa tarehe hiyo',
            'A plan already exists for that date',
          ),
          error: true,
        );
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    await _openForm(date: newDate, copyFromId: id, mode: 'copy');
  }

  Future<void> _sendPlan(int id) async {
    if (!await confirmAction(
      context,
      sw: 'Tuma mpango huu wa somo?',
      en: 'Send this lesson plan?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    try {
      final res = await context.read<TeacherApi>().send(
        '/lesson-plans/send-to-admin',
        {'lesson_planID': id},
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imetumwa', 'Sent')));
      _loadManage();
      _fetchExisting();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _manageMenu(Map<String, dynamic> plan) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(plan['lesson_planID'] ?? plan['id']);
    if (id == null) return;
    final canSend = plan['can_send'] == true || plan['sent_to_admin'] != true;
    final picked = await _lpActions(
      context: context,
      title: s(plan['lesson_date']),
      actions: [
        _LpAction('edit', l.t('Hariri', 'Edit'), Icons.edit_rounded),
        if (canSend)
          _LpAction(
            'send',
            l.t('Tuma kwa admin', 'Send to admin'),
            Icons.send_rounded,
          ),
        _LpAction('pdf', 'PDF', Icons.picture_as_pdf_rounded),
      ],
    );
    if (!mounted || picked == null) return;
    if (picked == 'edit') {
      await _openForm(date: s(plan['lesson_date']), planId: id, mode: 'edit');
    } else if (picked == 'send') {
      await _sendPlan(id);
    } else if (picked == 'pdf') {
      downloadAndOpen(
        context,
        '/lesson-plans/$id/pdf',
        filename: 'Lesson_Plan_${id}_${s(plan['lesson_date'])}',
      );
    }
  }

  Future<void> _viewMenu(Map<String, dynamic> plan) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(plan['lesson_planID'] ?? plan['id']);
    if (id == null) return;
    final picked = await _lpActions(
      context: context,
      title: s(plan['lesson_date']),
      actions: [
        _LpAction('view', l.t('Angalia', 'View'), Icons.visibility_rounded),
        _LpAction('pdf', 'PDF', Icons.picture_as_pdf_rounded),
      ],
    );
    if (!mounted || picked == null) return;
    if (picked == 'view') {
      await _openForm(date: s(plan['lesson_date']), planId: id, mode: 'view');
    } else if (picked == 'pdf') {
      downloadAndOpen(
        context,
        '/lesson-plans/$id/pdf',
        filename: 'Lesson_Plan_${id}_${s(plan['lesson_date'])}',
      );
    }
  }

  Future<void> _bulkPdf() async {
    final l = context.read<LocaleProvider>();
    if (_selected.isEmpty) {
      showAppToast(
        context,
        l.t('Chagua angalau moja', 'Select at least one'),
        error: true,
      );
      return;
    }
    await downloadPostAndOpen(
      context,
      '/lesson-plans/bulk-pdf',
      body: {'lesson_plan_ids': _selected.toList()},
      filename: 'Lesson_Plans_$_year',
    );
  }

  Widget _filterBar({
    required LocaleProvider l,
    required _LpFilterKind kind,
    required void Function(_LpFilterKind) onKind,
    required String? from,
    required String? to,
    required void Function(String?, String?) onDates,
    required VoidCallback onApply,
    bool allowSingle = true,
  }) {
    String kindLabel(_LpFilterKind k) => switch (k) {
      _LpFilterKind.year => l.t('Mwaka', 'By year'),
      _LpFilterKind.singleDate => l.t('Tarehe', 'Select date'),
      _LpFilterKind.dateRange => l.t('Kutoka–Hadi', 'Date range'),
    };

    Future<void> pickKind() async {
      final kinds = [
        _LpFilterKind.year,
        if (allowSingle) _LpFilterKind.singleDate,
        _LpFilterKind.dateRange,
      ];
      final picked = await pickFromSheet(
        context: context,
        title: l.t('Chuja', 'Filter'),
        options: [
          for (final k in kinds)
            AppPickerOption(id: k.name, label: kindLabel(k)),
        ],
      );
      if (picked == null) return;
      onKind(_LpFilterKind.values.firstWhere((e) => e.name == picked.id));
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: _card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSheetField(
            label: l.t('Chuja', 'Filter'),
            value: kindLabel(kind),
            placeholder: l.t('Chagua', 'Choose'),
            icon: Icons.filter_list_rounded,
            onTap: pickKind,
          ),
          const SizedBox(height: 10),
          if (kind == _LpFilterKind.year)
            AppSheetField(
              label: l.t('Mwaka', 'Year'),
              value: '$_year',
              placeholder: l.t('Chagua mwaka', 'Choose year'),
              icon: Icons.calendar_month_rounded,
              onTap: _pickYear,
            )
          else if (kind == _LpFilterKind.singleDate)
            AppSheetField(
              label: l.t('Tarehe', 'Date'),
              value: from,
              placeholder: l.t('Chagua', 'Pick'),
              icon: Icons.calendar_today_rounded,
              onTap: () async {
                final d = await _pickDate(initial: from);
                if (d != null) onDates(d, d);
              },
            )
          else
            Row(
              children: [
                Expanded(
                  child: AppSheetField(
                    label: l.t('Kutoka', 'From'),
                    value: from,
                    placeholder: l.t('Chagua', 'Pick'),
                    icon: Icons.calendar_today_rounded,
                    onTap: () async {
                      final d = await _pickDate(initial: from);
                      if (d != null) onDates(d, to);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppSheetField(
                    label: l.t('Hadi', 'To'),
                    value: to,
                    placeholder: l.t('Chagua', 'Pick'),
                    icon: Icons.calendar_today_rounded,
                    onTap: () async {
                      final d = await _pickDate(initial: to);
                      if (d != null) onDates(from, d);
                    },
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onApply,
              child: Text(l.t('Tekeleza', 'Apply')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _planTile({
    required int index,
    required Map<String, dynamic> plan,
    required VoidCallback onTap,
    required VoidCallback onMenu,
    bool selectable = false,
  }) {
    final l = context.read<LocaleProvider>();
    final id = asInt(plan['lesson_planID'] ?? plan['id']);
    final sent = plan['sent_to_admin'] == true;
    final selected = id != null && _selected.contains(id);
    return Pressable(
      delay: Duration(milliseconds: 12 * index),
      onTap: onTap,
      onLongPress: !selectable || id == null
          ? null
          : () {
              setState(() {
                if (selected) {
                  _selected.remove(id);
                } else {
                  _selected.add(id);
                }
              });
            },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        decoration: _card(context).copyWith(
          border: Border.all(
            color: selected ? AppColors.primary : context.palette.border,
            width: selected ? 1.4 : 0.8,
          ),
        ),
        child: Row(
          children: [
            if (selectable)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked,
                  color: selected ? AppColors.primary : AppColors.textHint,
                  size: 22,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s(plan['lesson_date']), style: _tBold(context)),
                  const SizedBox(height: 2),
                  Text(
                    s(plan['main_competence']).isEmpty
                        ? [
                            _fmtTime(plan['lesson_time_start']),
                            _fmtTime(plan['lesson_time_end']),
                          ].where((e) => e.isNotEmpty).join(' – ')
                        : s(plan['main_competence']),
                    style: _tMuted(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sent ? l.t('Imetumwa', 'Sent') : l.t('Rasimu', 'Draft'),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: sent ? AppColors.success : AppColors.warning,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onMenu,
              icon: const Icon(Icons.more_vert_rounded),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final time = [
      _fmtTime(widget.startTime),
      _fmtTime(widget.endTime),
    ].where((e) => e.isNotEmpty).join(' – ');

    return AppScreenScaffold(
      title: widget.subjectName.isEmpty
          ? l.t('Kipindi', 'Session')
          : widget.subjectName,
      subtitle: [
        widget.className,
        widget.day,
        time,
      ].where((e) => e.isNotEmpty).join(' · '),
      actions: [
        IconButton(
          tooltip: l.t('Mwaka', 'Year'),
          icon: const Icon(Icons.calendar_month_rounded, color: Colors.white),
          onPressed: _pickYear,
        ),
        if (_tabs.index == 2 && _selected.isNotEmpty)
          IconButton(
            tooltip: 'PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
            onPressed: _bulkPdf,
          ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: _hero(
              title: '$_year',
              subtitle: [
                widget.day,
                time,
                widget.className,
              ].where((e) => e.isNotEmpty).join(' · '),
              icon: Icons.event_rounded,
            ),
          ),
          TabBar(
            controller: _tabs,
            labelColor: AppColors.primary,
            unselectedLabelColor: context.palette.muted,
            indicatorColor: AppColors.primary,
            labelStyle: const TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
            tabs: [
              Tab(text: l.t('Unda', 'Create')),
              Tab(text: l.t('Simamia', 'Manage')),
              Tab(text: l.t('Angalia', 'View')),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [_createTab(l), _manageTab(l), _viewTab(l)],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickCreateDate() async {
    final l = context.read<LocaleProvider>();
    if (_datesError != null && _dates.isEmpty) {
      showAppToast(context, _datesError!, error: true);
      return;
    }
    if (_dates.isEmpty) {
      await _fetchDates();
      if (!mounted) return;
    }
    if (_dates.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna tarehe', 'No teaching dates'),
        error: true,
      );
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua tarehe', 'Choose date'),
      options: [
        for (var i = 0; i < _dates.length; i++)
          AppPickerOption(
            id: '$i',
            label: [
              s(_dates[i]['formatted_date']).isEmpty
                  ? s(_dates[i]['date'])
                  : s(_dates[i]['formatted_date']),
              if (_dates[i]['has_lesson_plan'] == true)
                l.t('(ipo)', '(exists)'),
            ].where((e) => e.isNotEmpty).join(' '),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    await _createNew(_dates[int.parse(picked.id)]);
  }

  Future<void> _pickUseExisting() async {
    final l = context.read<LocaleProvider>();
    if (_existing.isEmpty) {
      await _fetchExisting();
      if (!mounted) return;
    }
    if (_existing.isEmpty) {
      showAppToast(context, l.t('Hakuna mipango', 'No plans yet'), error: true);
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Tumia iliyopo', 'Use existing'),
      options: [
        for (var i = 0; i < _existing.length; i++)
          AppPickerOption(
            id: '$i',
            label: [
              s(_existing[i]['lesson_date']),
              s(_existing[i]['main_competence']),
            ].where((e) => e.isNotEmpty).join(' · '),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    await _useExisting(_existing[int.parse(picked.id)]);
  }

  Widget _createTab(LocaleProvider l) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        if (_loadingDates || _loadingExisting)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.primary,
            ),
          ),
        AppSheetField(
          label: l.t('Unda kwa tarehe', 'Create for date'),
          value: null,
          placeholder: l.t('Chagua tarehe', 'Choose date'),
          icon: Icons.calendar_today_rounded,
          onTap: _pickCreateDate,
        ),
        const SizedBox(height: 14),
        AppSheetField(
          label: l.t('Tumia iliyopo', 'Use existing'),
          value: null,
          placeholder: l.t('Chagua mpango', 'Choose a plan'),
          icon: Icons.copy_rounded,
          onTap: _pickUseExisting,
        ),
      ],
    );
  }

  Widget _manageTab(LocaleProvider l) {
    return Column(
      children: [
        _filterBar(
          l: l,
          kind: _manageKind,
          onKind: (k) => setState(() => _manageKind = k),
          from: _manageFrom,
          to: _manageTo,
          onDates: (f, t) => setState(() {
            _manageFrom = f;
            _manageTo = t;
          }),
          onApply: _loadManage,
          allowSingle: true,
        ),
        Expanded(
          child: _loadingManage
              ? const SkeletonList()
              : _managePlans.isEmpty
              ? AppEmptyState(
                  title: l.t('Hakuna mipango', 'No lesson plans'),
                  actionLabel: l.t('Tekeleza', 'Apply filter'),
                  onAction: _loadManage,
                  imageHeight: 120,
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _loadManage,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                    itemCount: _managePlans.length,
                    itemBuilder: (_, i) {
                      final p = _managePlans[i];
                      final id = asInt(p['lesson_planID'] ?? p['id']);
                      return _planTile(
                        index: i,
                        plan: p,
                        onTap: () => _openForm(
                          date: s(p['lesson_date']),
                          planId: id,
                          mode: 'edit',
                        ),
                        onMenu: () => _manageMenu(p),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _viewTab(LocaleProvider l) {
    return Column(
      children: [
        _filterBar(
          l: l,
          kind: _viewKind,
          onKind: (k) => setState(() => _viewKind = k),
          from: _viewFrom,
          to: _viewTo,
          onDates: (f, t) => setState(() {
            _viewFrom = f;
            _viewTo = t;
          }),
          onApply: _loadView,
          allowSingle: false,
        ),
        if (_selected.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Text(
                  '${_selected.length} ${l.t('zimechaguliwa', 'selected')}',
                  style: _tMuted(context),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _bulkPdf,
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: Text(l.t('PDF nyingi', 'Bulk PDF')),
                ),
              ],
            ),
          ),
        Expanded(
          child: _loadingView
              ? const SkeletonList()
              : _viewPlans.isEmpty
              ? AppEmptyState(
                  title: l.t('Hakuna mipango', 'No lesson plans'),
                  actionLabel: l.t('Tekeleza', 'Apply filter'),
                  onAction: _loadView,
                  imageHeight: 120,
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _loadView,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                    itemCount: _viewPlans.length,
                    itemBuilder: (_, i) {
                      final p = _viewPlans[i];
                      final id = asInt(p['lesson_planID'] ?? p['id']);
                      return _planTile(
                        index: i,
                        plan: p,
                        selectable: true,
                        onTap: () => _openForm(
                          date: s(p['lesson_date']),
                          planId: id,
                          mode: 'view',
                        ),
                        onMenu: () => _viewMenu(p),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Create / Edit form
// ===========================================================================

class TeacherLessonPlanFormScreen extends StatefulWidget {
  final int sessionId;
  final String lessonDate;
  final int? lessonPlanId;
  final int? copyFromId;

  /// create | edit | view | copy
  final String mode;
  final String subjectName;
  final String className;
  final String day;
  final String startTime;
  final String endTime;

  const TeacherLessonPlanFormScreen({
    super.key,
    required this.sessionId,
    required this.lessonDate,
    this.lessonPlanId,
    this.copyFromId,
    this.mode = 'edit',
    required this.subjectName,
    required this.className,
    required this.day,
    required this.startTime,
    required this.endTime,
  });

  bool get isView => mode == 'view';
  bool get isCopy => mode == 'copy';

  @override
  State<TeacherLessonPlanFormScreen> createState() =>
      _TeacherLessonPlanFormScreenState();
}

class _TeacherLessonPlanFormScreenState
    extends State<TeacherLessonPlanFormScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int? _planId;
  bool _canSend = true;
  bool _sent = false;
  Map<String, dynamic> _stats = {};

  final _mainCompetence = TextEditingController();
  final _specificCompetence = TextEditingController();
  final _mainActivity = TextEditingController();
  final _specificActivity = TextEditingController();
  final _resources = TextEditingController();
  final _references = TextEditingController();
  final _remarks = TextEditingController();
  final _reflection = TextEditingController();
  final _evaluation = TextEditingController();

  final List<_StageEditors> _stages = [];

  @override
  void initState() {
    super.initState();
    // Copy / create must not keep an old plan id (always POST create).
    _planId = widget.isCopy || widget.mode == 'create'
        ? null
        : widget.lessonPlanId;
    for (final s in _defaultStages) {
      _stages.add(_StageEditors(name: s.$1, time: s.$2));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _mainCompetence.dispose();
    _specificCompetence.dispose();
    _mainActivity.dispose();
    _specificActivity.dispose();
    _resources.dispose();
    _references.dispose();
    _remarks.dispose();
    _reflection.dispose();
    _evaluation.dispose();
    for (final st in _stages) {
      st.dispose();
    }
    super.dispose();
  }

  void _applyPlan(Map<String, dynamic> plan, {bool keepId = true}) {
    if (keepId) {
      _planId = asInt(plan['lesson_planID'] ?? plan['id']) ?? _planId;
      _canSend = plan['can_send'] != false && plan['sent_to_admin'] != true;
      _sent = plan['sent_to_admin'] == true;
    } else {
      _planId = null;
      _canSend = true;
      _sent = false;
    }
    _mainCompetence.text = s(plan['main_competence']);
    _specificCompetence.text = s(plan['specific_competence']);
    _mainActivity.text = s(plan['main_activity']);
    _specificActivity.text = s(plan['specific_activity']);
    _resources.text = s(plan['teaching_learning_resources']);
    _references.text = s(plan['references']);
    _remarks.text = s(plan['remarks']);
    _reflection.text = s(plan['reflection']);
    _evaluation.text = s(plan['evaluation']);
    final att = asMap(plan['attendance']);
    if (att.isNotEmpty) _stats = att;
    final stages = asMaps(plan['lesson_stages']);
    for (var i = 0; i < _stages.length; i++) {
      if (i >= stages.length) break;
      final st = stages[i];
      if (s(st['stage']).isNotEmpty) _stages[i].name = s(st['stage']);
      _stages[i].time.text = s(st['time']).isEmpty
          ? _stages[i].time.text
          : s(st['time']);
      _stages[i].teaching.text = s(st['teaching_activities']);
      _stages[i].learning.text = s(st['learning_activities']);
      _stages[i].assessment.text = s(st['assessment_criteria']);
    }
  }

  Future<void> _bootstrap() async {
    setState(() => _loading = true);
    final api = context.read<TeacherApi>();
    try {
      // Attendance stats (may block weekend/holiday).
      try {
        final stats = await _load(
          api,
          '/sessions/attendance-stats',
          query: {
            'session_timetableID': widget.sessionId,
            'date': widget.lessonDate,
            'lesson_date': widget.lessonDate,
          },
        );
        _stats = stats;
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = e is FormError ? e.message : friendlyError(e);
        });
        return;
      }

      if (widget.isCopy && widget.copyFromId != null) {
        final plan = await _load(
          api,
          '/lesson-plans/by-id',
          query: {'lesson_planID': widget.copyFromId},
        );
        _applyPlan(plan, keepId: false);
      } else if (_planId != null || widget.lessonPlanId != null) {
        final id = _planId ?? widget.lessonPlanId;
        final plan = await _load(
          api,
          '/lesson-plans/by-id',
          query: {'lesson_planID': id},
        );
        _applyPlan(plan, keepId: !widget.isView ? true : true);
        if (widget.isView) {
          _canSend = false;
        }
      } else if (widget.mode == 'create') {
        // Optional previous prefill for blank create.
        try {
          final prev = await api.page(
            '/lesson-plans/previous',
            query: {
              'session_timetableID': widget.sessionId,
              'before_date': widget.lessonDate,
            },
          );
          final data = asMap(prev['data']);
          if (prev['found'] == true && data.isNotEmpty) {
            _applyPlan(data, keepId: false);
          }
        } catch (_) {}
      } else {
        final exists = await api.page(
          '/lesson-plans/check-exists',
          query: {
            'session_timetableID': widget.sessionId,
            'date': widget.lessonDate,
            'lesson_date': widget.lessonDate,
          },
        );
        final existingId = asInt(
          exists['lesson_planID'] ??
              exists['lesson_plan_id'] ??
              asMap(exists['data'])['lesson_planID'],
        );
        if (exists['exists'] == true || existingId != null) {
          final plan = await _load(
            api,
            '/lesson-plans/get',
            query: {
              'session_timetableID': widget.sessionId,
              'date': widget.lessonDate,
              'lesson_date': widget.lessonDate,
            },
          );
          _applyPlan(plan);
        }
      }

      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Map<String, dynamic> _body() => {
    'main_competence': _mainCompetence.text.trim(),
    'specific_competence': _specificCompetence.text.trim(),
    'main_activity': _mainActivity.text.trim(),
    'specific_activity': _specificActivity.text.trim(),
    'teaching_learning_resources': _resources.text.trim(),
    'references': _references.text.trim(),
    'remarks': _remarks.text.trim(),
    'reflection': _reflection.text.trim(),
    'evaluation': _evaluation.text.trim(),
    'lesson_stages': [
      for (final st in _stages)
        {
          'stage': st.name,
          'time': st.time.text.trim(),
          'teaching_activities': st.teaching.text.trim(),
          'learning_activities': st.learning.text.trim(),
          'assessment_criteria': st.assessment.text.trim(),
        },
    ],
    'teacher_signature': '',
    'supervisor_signature': '',
  };

  Future<void> _save({bool confirm = true}) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    if (confirm &&
        !await confirmAction(
          context,
          sw: 'Hifadhi mpango wa somo?',
          en: 'Save this lesson plan?',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      if (_planId != null) {
        final res = await api.send('/lesson-plans/$_planId/update', _body());
        if (!mounted) return;
        showAppToast(
          context,
          resultMessage(res, l.t('Imesasishwa', 'Updated')),
        );
      } else {
        final res = await api.send('/lesson-plans', {
          'session_timetableID': widget.sessionId,
          'lesson_date': widget.lessonDate,
          ..._body(),
        });
        if (!mounted) return;
        _planId = asInt(
          res['lesson_planID'] ??
              asMap(res['data'])['lesson_planID'] ??
              res['id'],
        );
        showAppToast(
          context,
          resultMessage(res, l.t('Mpango umeundwa', 'Lesson plan created')),
        );
      }
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send() async {
    if (!await confirmAction(
      context,
      sw: 'Tuma mpango huu wa somo?',
      en: 'Send this lesson plan?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    if (_planId == null) {
      await _save(confirm: false);
      if (_planId == null) return;
    }
    try {
      final res = await context.read<TeacherApi>().send(
        '/lesson-plans/send-to-admin',
        {'lesson_planID': _planId},
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imetumwa', 'Sent')));
      setState(() {
        _sent = true;
        _canSend = false;
      });
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  void _pdf() {
    if (_planId == null) return;
    downloadAndOpen(
      context,
      '/lesson-plans/$_planId/pdf',
      filename: 'Lesson_Plan_${_planId}_${widget.lessonDate}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final editing = _planId != null;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Rudi', 'Back'),
        onAction: () => context.pop(),
      );
    } else {
      final subject = s(_stats['subject']).isEmpty
          ? widget.subjectName
          : s(_stats['subject']);
      final className = s(_stats['class_name']).isEmpty
          ? widget.className
          : s(_stats['class_name']);
      final teacher = s(_stats['teacher_name']);
      final start = _fmtTime(
        s(_stats['start_time']).isEmpty
            ? widget.startTime
            : _stats['start_time'],
      );
      final end = _fmtTime(
        s(_stats['end_time']).isEmpty ? widget.endTime : _stats['end_time'],
      );

      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          _hero(
            title: subject,
            subtitle: [
              className,
              widget.lessonDate,
              [start, end].where((e) => e.isNotEmpty).join(' – '),
              if (widget.isCopy) l.t('Nakala mpya', 'New copy'),
            ].where((e) => e.isNotEmpty).join(' · '),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _card(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (teacher.isNotEmpty) Text(teacher, style: _tBody(context)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _statBox(
                        l.t('Waliosajiliwa', 'Registered'),
                        '${_stats['registered_total'] ?? '—'}',
                        '${_stats['registered_girls'] ?? 0}F · ${_stats['registered_boys'] ?? 0}M',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statBox(
                        l.t('Waliopo', 'Present'),
                        '${_stats['present_total'] ?? '—'}',
                        '${_stats['present_girls'] ?? 0}F · ${_stats['present_boys'] ?? 0}M',
                      ),
                    ),
                  ],
                ),
                if (_sent) ...[
                  const SizedBox(height: 8),
                  Text(
                    l.t('Imetumwa kwa admin', 'Sent to admin'),
                    style: _tMuted(context).copyWith(color: AppColors.success),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(
            context,
            l.t('Uwezo na shughuli', 'Competences & activities'),
          ),
          BoardTextField(
            label: l.t('Uwezo mkuu', 'Main competence'),
            controller: _mainCompetence,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Uwezo maalum', 'Specific competence'),
            controller: _specificCompetence,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Shughuli kuu', 'Main activity'),
            controller: _mainActivity,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Shughuli maalum', 'Specific activity'),
            controller: _specificActivity,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Rasilimali', 'Teaching & learning resources'),
            controller: _resources,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Marejeo', 'References'),
            controller: _references,
            maxLines: 3,
            minLines: 2,
          ),
          const SizedBox(height: 16),
          _sectionTitle(context, l.t('Hatua za somo', 'Lesson stages')),
          for (var i = 0; i < _stages.length; i++) ...[
            _StageCard(index: i, stage: _stages[i], l: l),
            const SizedBox(height: 12),
          ],
          _sectionTitle(context, l.t('Mwisho', 'Closing')),
          BoardTextField(
            label: l.t('Maelezo', 'Remarks'),
            controller: _remarks,
            maxLines: 3,
            minLines: 2,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Tafakari', 'Reflection'),
            controller: _reflection,
            maxLines: 3,
            minLines: 2,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Tathmini', 'Evaluation'),
            controller: _evaluation,
            maxLines: 3,
            minLines: 2,
          ),
        ],
      );
    }

    final title = widget.isView
        ? l.t('Angalia mpango', 'View lesson plan')
        : widget.isCopy || !editing
        ? l.t('Unda mpango', 'Create lesson plan')
        : l.t('Hariri mpango', 'Edit lesson plan');

    return AppScreenScaffold(
      title: title,
      subtitle: widget.lessonDate,
      actions: [
        if (_planId != null || widget.isView)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            onSelected: (v) {
              if (v == 'pdf') _pdf();
              if (v == 'send') _send();
            },
            itemBuilder: (_) => [
              if (_canSend && !widget.isView)
                PopupMenuItem(
                  value: 'send',
                  child: Text(l.t('Tuma kwa admin', 'Send to admin')),
                ),
              const PopupMenuItem(value: 'pdf', child: Text('PDF')),
            ],
          ),
      ],
      body: widget.isView ? AbsorbPointer(child: body) : body,
      bottomBar: _error != null || _loading || widget.isView
          ? (widget.isView && _planId != null
                ? SafeArea(
                    top: false,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      decoration: BoxDecoration(
                        color: context.palette.sheet,
                        border: Border(
                          top: BorderSide(color: context.palette.border),
                        ),
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _pdf,
                          icon: const Icon(Icons.picture_as_pdf_rounded),
                          label: const Text('PDF'),
                        ),
                      ),
                    ),
                  )
                : null)
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: context.palette.sheet,
                  border: Border(
                    top: BorderSide(color: context.palette.border),
                  ),
                ),
                child: Row(
                  children: [
                    if (_canSend && _planId != null) ...[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _saving ? null : _send,
                          child: Text(l.t('Tuma', 'Send')),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                editing
                                    ? l.t('Hifadhi', 'Save')
                                    : l.t('Unda', 'Create'),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _statBox(String label, String value, String sub) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.chip,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _tMuted(context).copyWith(fontSize: 11)),
          const SizedBox(height: 4),
          Text(value, style: _tBold(context).copyWith(fontSize: 18)),
          Text(sub, style: _tMuted(context).copyWith(fontSize: 11)),
        ],
      ),
    );
  }
}

class _StageEditors {
  String name;
  final TextEditingController time;
  final TextEditingController teaching;
  final TextEditingController learning;
  final TextEditingController assessment;

  _StageEditors({required this.name, required String time})
    : time = TextEditingController(text: time),
      teaching = TextEditingController(),
      learning = TextEditingController(),
      assessment = TextEditingController();

  void dispose() {
    time.dispose();
    teaching.dispose();
    learning.dispose();
    assessment.dispose();
  }
}

class _StageCard extends StatelessWidget {
  final int index;
  final _StageEditors stage;
  final LocaleProvider l;
  const _StageCard({required this.index, required this.stage, required this.l});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${index + 1}. ${stage.name}', style: _tBold(context)),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Muda', 'Time'),
            controller: stage.time,
            compact: true,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Shughuli za kufundisha', 'Teaching activities'),
            controller: stage.teaching,
            maxLines: 3,
            minLines: 2,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Shughuli za kujifunza', 'Learning activities'),
            controller: stage.learning,
            maxLines: 3,
            minLines: 2,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Vigezo vya tathmini', 'Assessment criteria'),
            controller: stage.assessment,
            maxLines: 3,
            minLines: 2,
          ),
        ],
      ),
    );
  }
}
