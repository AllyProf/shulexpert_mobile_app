import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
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
import '../data/teacher_provider.dart';
import 'teacher_kit.dart';

const _blue = Color(0xFF1565C0);
const _green = Color(0xFF2E7D32);
const _purple = Color(0xFF7E57C2);
const _orange = Color(0xFFEF6C00);
const _teal = Color(0xFF00897B);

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
  height: 1.3,
);

TextStyle _tMuted(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: AppColors.textSecondary,
);

String _fmtTime(dynamic v) {
  final t = s(v);
  if (t.length >= 5) return t.substring(0, 5);
  return t;
}

Widget _hero({
  required String title,
  required String subtitle,
  IconData icon = Icons.quiz_rounded,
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
                title,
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

BoxDecoration _card(BuildContext context) => BoxDecoration(
  color: context.palette.card,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: context.palette.border, width: 0.8),
);

Future<AppPickerOption?> _pickMap({
  required BuildContext context,
  required String title,
  required List<Map<String, dynamic>> items,
  required String Function(Map<String, dynamic>) labelOf,
}) async {
  if (items.isEmpty) {
    showAppToast(context, 'No options', error: true);
    return null;
  }
  return pickFromSheet(
    context: context,
    title: title,
    options: [
      for (var i = 0; i < items.length; i++)
        AppPickerOption(id: '$i', label: labelOf(items[i])),
    ],
  );
}

Widget _menuRow({
  required BuildContext context,
  required int index,
  required IconData icon,
  required Color color,
  required String title,
  String? subtitle,
  int badge = 0,
  required VoidCallback onTap,
}) {
  return Pressable(
    delay: Duration(milliseconds: 20 * index),
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: _card(context),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _tBold(context).copyWith(fontSize: 14)),
                if ((subtitle ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: _tMuted(context), maxLines: 1),
                ],
              ],
            ),
          ),
          if (badge > 0)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$badge',
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
        ],
      ),
    ),
  );
}

// ===========================================================================
// Hub
// ===========================================================================

class TeacherExamsHubScreen extends StatefulWidget {
  const TeacherExamsHubScreen({super.key});

  @override
  State<TeacherExamsHubScreen> createState() => _TeacherExamsHubScreenState();
}

class _TeacherExamsHubScreenState extends State<TeacherExamsHubScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TeacherProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final t = context.watch<TeacherProvider>();

    final items =
        <
          ({
            IconData icon,
            Color color,
            String title,
            String sub,
            String route,
            int badge,
          })
        >[
          (
            icon: Icons.visibility_rounded,
            color: _blue,
            title: l.t('Angalia matokeo', 'View Results'),
            sub: l.t('Soma matokeo', 'Read-only marks'),
            route: '/teacher/m/view-subject-results',
            badge: 0,
          ),
          if (t.can('can_add_results')) ...[
            (
              icon: Icons.playlist_add_check_rounded,
              color: _green,
              title: l.t('Ongeza matokeo', 'Add Results'),
              sub: l.t('Weka alama', 'Enter marks'),
              route: '/teacher/exams/add-results',
              badge: 0,
            ),
            (
              icon: Icons.edit_note_rounded,
              color: _orange,
              title: l.t('Hariri matokeo', 'Edit Results'),
              sub: l.t('Badilisha alama', 'Update marks'),
              route: '/teacher/m/edit-subject-results',
              badge: 0,
            ),
          ],
          (
            icon: Icons.visibility_rounded,
            color: _blue,
            title: l.t('Simamia', 'Supervise'),
            sub: l.t('Mahudhurio ya ukumbi', 'Hall attendance'),
            route: '/teacher/exams/supervise',
            badge: 0,
          ),
          (
            icon: Icons.description_rounded,
            color: _purple,
            title: l.t('Karatasi', 'Exam Papers'),
            sub: l.t('Pakia na simamia', 'Upload & manage'),
            route: '/teacher/exams/papers',
            badge: 0,
          ),
          if (t.badge('pending_paper_approvals') > 0 ||
              t.can('can_approve_papers'))
            (
              icon: Icons.rule_rounded,
              color: _orange,
              title: l.t('Idhini za karatasi', 'Paper Approvals'),
              sub: l.t('Idhinisha karatasi', 'Approve papers'),
              route: '/teacher/exams/approvals',
              badge: t.badge('pending_paper_approvals'),
            ),
          // Academic marks approvals — separate from Paper Approvals above.
          if (t.badge('pending_result_approvals') > 0 ||
              t.can('can_approve_results'))
            (
              icon: Icons.verified_rounded,
              color: _teal,
              title: l.t('Idhini za matokeo', 'Result Approvals'),
              sub: l.t('Idhinisha alama', 'Approve marks'),
              route: '/teacher/exams/result-approvals',
              badge: t.badge('pending_result_approvals'),
            ),
          if (t.can('can_collect_exam_attendance'))
            (
              icon: Icons.how_to_reg_rounded,
              color: _teal,
              title: l.t('Mahudhurio', 'Attendance'),
              sub: l.t('Mgawo wa usimamizi', 'Invigilator duty'),
              route: '/teacher/exams/attendance',
              badge: 0,
            ),
        ];

    return AppScreenScaffold(
      title: l.t('Mitihani', 'Exams'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _hero(
            title: l.t('Mitihani', 'Exams'),
            subtitle: l.t(
              'Matokeo, karatasi na usimamizi',
              'Results, papers & supervision',
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < items.length; i++)
            _menuRow(
              context: context,
              index: i,
              icon: items[i].icon,
              color: items[i].color,
              title: items[i].title,
              subtitle: items[i].sub,
              badge: items[i].badge,
              onTap: () => context.push(items[i].route),
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Add Results — all filters + marks on one screen
// ===========================================================================

class TeacherAddResultsScreen extends StatefulWidget {
  const TeacherAddResultsScreen({super.key});

  @override
  State<TeacherAddResultsScreen> createState() =>
      _TeacherAddResultsScreenState();
}

Color _arGradeColor(String g) {
  switch (g.toUpperCase()) {
    case 'A':
      return _green;
    case 'B':
      return const Color(0xFF00897B);
    case 'C':
      return _blue;
    case 'D':
      return const Color(0xFFEF6C00);
    case 'E':
    case 'F':
      return AppColors.error;
    default:
      return const Color(0xFF757575);
  }
}

({String grade, String remark}) _arGradeFor(double marks, double maxMarks) {
  final p = maxMarks <= 0 ? 0.0 : (marks / maxMarks) * 100.0;
  if (p >= 75) return (grade: 'A', remark: 'Excellent');
  if (p >= 65) return (grade: 'B', remark: 'Very good');
  if (p >= 45) return (grade: 'C', remark: 'Good');
  if (p >= 30) return (grade: 'D', remark: 'Satisfactory');
  return (grade: 'F', remark: 'Fail');
}

String _arFormatMarks(Object? raw) {
  if (raw == null) return '';
  final t = '$raw'.trim();
  if (t.isEmpty) return '';
  final v = double.tryParse(t);
  if (v == null) return t;
  if (v == v.roundToDouble()) return v.toInt().toString();
  var out = v.toStringAsFixed(2);
  out = out.replaceFirst(RegExp(r'0+$'), '');
  out = out.replaceFirst(RegExp(r'\.$'), '');
  return out;
}

class _MarkRow {
  final int id;
  final String name;
  final String indexNo;
  final String photoUrl;
  String marks;
  String grade;
  String remark;
  late final TextEditingController marksCtrl;

  _MarkRow({
    required this.id,
    required this.name,
    required this.indexNo,
    this.photoUrl = '',
    this.marks = '',
    this.grade = '',
    this.remark = '',
  }) {
    marksCtrl = TextEditingController(text: marks);
  }

  bool get hasResult => marks.trim().isNotEmpty;

  String get gradeStatus {
    final g = grade.trim();
    final r = remark.trim();
    if (g.isEmpty && r.isEmpty) return '';
    if (g.isEmpty) return r;
    if (r.isEmpty) return g;
    return '$g · $r';
  }

  void dispose() => marksCtrl.dispose();
}

class _TeacherAddResultsScreenState extends State<TeacherAddResultsScreen> {
  Map<String, dynamic>? _hub;
  bool _loading = true;
  bool _loadingRows = false;
  bool _saving = false;
  String? _error;

  int? _year;
  Map<String, dynamic>? _exam;
  Map<String, dynamic>? _klass;
  Map<String, dynamic>? _subclass;
  Map<String, dynamic>? _subject;
  Map<String, dynamic>? _component;
  int? _classSubjectId;
  Map<String, dynamic>? _preset;
  final List<_MarkRow> _rows = [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  List<Map<String, dynamic>> get _years => asMaps(_hub?['years']);
  List<Map<String, dynamic>> get _exams =>
      asMaps(_hub?['exams'] ?? _hub?['examinations']);
  List<Map<String, dynamic>> get _classes => asMaps(_hub?['classes']);
  List<Map<String, dynamic>> get _subjects => asMaps(_hub?['subjects']);
  List<Map<String, dynamic>> get _subclasses {
    final classId = asInt(_klass?['classID'] ?? _klass?['id']);
    final all = asMaps(_hub?['subclasses']);
    if (classId == null) return all;
    final f = all
        .where((e) => asInt(e['classID'] ?? e['class_id']) == classId)
        .toList();
    return f.isEmpty ? all : f;
  }

  List<Map<String, dynamic>> get _components => asMaps(
    _subject?['components'] ??
        _subject?['duo_components'] ??
        _subject?['duo_papers'],
  );

  bool get _isDuo =>
      _subject?['is_duo'] == true ||
      _subject?['is_duo_subject'] == true ||
      _components.isNotEmpty;

  bool get _canLoad =>
      _exam != null &&
      _klass != null &&
      _subject != null &&
      (!_isDuo || _component != null);

  double get _maxMarks {
    final fromExam = asInt(
      _exam?['max_marks'] ?? _exam?['maxMarks'] ?? _hub?['max_marks'],
    );
    if (fromExam != null && fromExam > 0) return fromExam.toDouble();
    return 100;
  }

  List<_MarkRow> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _rows;
    return _rows.where((r) {
      final hay = '${r.name} ${r.indexNo} ${r.marks} ${r.grade} ${r.remark}'
          .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  int get _enteredCount => _rows.where((r) => r.hasResult).length;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final extra = GoRouterState.of(context).extra;
      if (extra is Map) {
        _preset = extra.cast<String, dynamic>();
      }
      _loadHub();
    });
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _query = '';
        _searchCtrl.clear();
      }
    });
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  void _updateRowMarks(_MarkRow row, String raw) {
    final t = raw.trim();
    if (t.isEmpty) {
      setState(() {
        row.marks = '';
        row.grade = '';
        row.remark = '';
      });
      return;
    }
    final v = double.tryParse(t);
    if (v == null) return;
    var marks = v;
    if (marks < 0) marks = 0;
    if (marks > _maxMarks) marks = _maxMarks;
    final needsClamp = marks != v;
    final text = needsClamp ? _arFormatMarks(marks) : t;
    if (needsClamp && text != row.marksCtrl.text) {
      row.marksCtrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    final auto = _arGradeFor(marks, _maxMarks);
    setState(() {
      row.marks = text;
      row.grade = auto.grade;
      row.remark = auto.remark;
    });
  }

  Future<void> _loadHub() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().addResultsHub();
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      setState(() {
        _hub = data;
        _year = asInt(data['current_year']) ?? DateTime.now().year;
        _loading = false;
        _error = null;
      });
      _applyPreset();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  void _applyPreset() {
    final open = _preset;
    if (open == null || open.isEmpty) return;
    final examId = asInt(open['exam'] ?? open['examID'] ?? open['exam_id']);
    final classId = asInt(open['classID'] ?? open['class_id']);
    final subclassId = asInt(open['subclassID'] ?? open['subclass_id']);
    final subjectId = asInt(open['subjectID'] ?? open['subject_id']);

    Map<String, dynamic>? match(
      List<Map<String, dynamic>> list,
      int? id,
      List<String> keys,
    ) {
      if (id == null) return null;
      for (final e in list) {
        for (final k in keys) {
          if (asInt(e[k]) == id) return e;
        }
      }
      return null;
    }

    final exam = match(_exams, examId, const ['examID', 'id']);
    final klass = match(_classes, classId, const ['classID', 'id']);
    final subclass = match(_subclasses, subclassId, const ['subclassID', 'id']);
    final subject = match(_subjects, subjectId, const [
      'subjectID',
      'subject_id',
      'id',
    ]);
    if (exam == null && klass == null && subject == null) return;
    setState(() {
      if (exam != null) _exam = exam;
      if (klass != null) _klass = klass;
      if (subclass != null) _subclass = subclass;
      if (subject != null) _subject = subject;
    });
    _afterFilterChange();
  }

  String _examL(Map<String, dynamic> e) =>
      s(e['exam_name'] ?? e['name'] ?? e['title']);
  String _classL(Map<String, dynamic> e) =>
      s(e['class_name'] ?? e['name'] ?? e['label']);
  String _subL(Map<String, dynamic> e) =>
      s(e['subclass_name'] ?? e['stream_name'] ?? e['name'] ?? e['label']);
  String _subjL(Map<String, dynamic> e) =>
      s(e['label'] ?? e['subject_name'] ?? e['subject'] ?? e['name']);

  Future<void> _afterFilterChange() async {
    _clearRows();
    if (_canLoad) await _loadRows();
  }

  void _clearRows() {
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
    _classSubjectId = null;
  }

  Future<void> _loadRows() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final classId = asInt(_klass?['classID'] ?? _klass?['id']);
    final subjectId = asInt(
      _subject?['subjectID'] ?? _subject?['subject_id'] ?? _subject?['id'],
    );
    final examId = asInt(_exam?['examID'] ?? _exam?['id']);
    if (classId == null || subjectId == null || examId == null) return;

    setState(() => _loadingRows = true);
    try {
      final csRes = await api.resolveClassSubject(
        classId: classId,
        subjectId: subjectId,
        subclassId:
            asInt(_subclass?['subclassID'] ?? _subclass?['id']) ?? 'all',
      );
      final csData = asMap(csRes['data'] ?? csRes);
      final csId = asInt(
        csData['class_subjectID'] ??
            csData['class_subject_id'] ??
            csRes['class_subjectID'],
      );
      if (csId == null) {
        throw FormError(l.t('Haijapata somo', 'Could not resolve subject'));
      }

      final studentsRes = await api.page(
        '/subjects/$csId/students',
        query: {'all_subclasses': 1},
      );
      final resultsRes = await api.results(csId, examId: examId);
      final students = asMaps(
        asMap(studentsRes['data'] ?? studentsRes)['students'] ??
            studentsRes['students'],
      );
      final resultData = asMap(resultsRes['data'] ?? resultsRes);
      final marksRows = asMaps(resultData['results'] ?? resultData['students']);
      final byId = <int, Map<String, String>>{};
      for (final r in marksRows) {
        final id = asInt(r['studentID'] ?? r['student_id'] ?? r['id']);
        if (id == null) continue;
        final m =
            r['marks'] ??
            r['total_marks'] ??
            r['exam_marks'] ??
            r['score'] ??
            r['mark'];
        final marksText = _arFormatMarks(m);
        var grade = s(r['grade']);
        var remark = s(r['remark'] ?? r['remarks']);
        if (marksText.isNotEmpty) {
          final v = double.tryParse(marksText);
          if (v != null) {
            final auto = _arGradeFor(v, _maxMarks);
            if (grade.isEmpty) grade = auto.grade;
            if (remark.isEmpty) remark = auto.remark;
          }
        }
        byId[id] = {
          'marks': marksText,
          'grade': grade,
          'remark': remark,
          'index': s(
            r['examination_number'] ??
                r['exam_number'] ??
                r['index_number'] ??
                r['admission_number'],
          ),
          'photo': s(r['photo'] ?? r['photo_url'] ?? r['image']),
        };
      }

      _clearRows();
      for (final st in students) {
        final id = asInt(st['studentID'] ?? st['student_id'] ?? st['id']);
        if (id == null) continue;
        final existing = byId[id];
        final name = [
          s(st['full_name']),
          s(st['name']),
          s(st['student_name']),
          [
            s(st['first_name']),
            s(st['middle_name']),
            s(st['last_name']),
          ].where((e) => e.isNotEmpty).join(' '),
        ].firstWhere((e) => e.isNotEmpty, orElse: () => '—');
        final indexNo = s(
          st['examination_number'] ??
              st['exam_number'] ??
              st['index_number'] ??
              existing?['index'] ??
              st['admission_number'],
        );
        _rows.add(
          _MarkRow(
            id: id,
            name: name,
            indexNo: indexNo,
            photoUrl: s(st['photo'] ?? st['photo_url'] ?? existing?['photo']),
            marks: existing?['marks'] ?? '',
            grade: existing?['grade'] ?? '',
            remark: existing?['remark'] ?? '',
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _classSubjectId = csId;
        _loadingRows = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingRows = false);
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    final csId = _classSubjectId;
    final examId = asInt(_exam?['examID'] ?? _exam?['id']);
    if (csId == null || examId == null) return;
    final out = <Map<String, dynamic>>[];
    for (final r in _rows) {
      if (!r.hasResult) continue;
      final v = double.tryParse(r.marks.trim());
      if (v == null || v < 0 || v > _maxMarks) {
        showAppToast(
          context,
          l.t('Alama za ${r.name} si sahihi', 'Invalid mark for ${r.name}'),
          error: true,
        );
        return;
      }
      out.add({
        'studentID': r.id,
        'student_id': r.id,
        'marks': v,
        'grade': r.grade,
        'remark': r.remark,
      });
    }
    if (out.isEmpty) {
      showAppToast(
        context,
        l.t('Weka angalau alama moja', 'Enter at least one mark'),
        error: true,
      );
      return;
    }
    if (!await confirmAction(
      context,
      sw: 'Hifadhi matokeo haya?',
      en: 'Save these results?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final res = await context.read<TeacherApi>().saveResults(
        classSubjectId: csId,
        examId: examId,
        componentId: asInt(_component?['componentID'] ?? _component?['id']),
        results: out,
      );
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Alama zimehifadhiwa', 'Marks saved')),
      );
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

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    Widget body;
    if (_loading && _hub == null) {
      body = const SkeletonList();
    } else if (_hub == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _loadHub,
      );
    } else {
      body = Column(
        children: [
          if (_loadingRows)
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.primary,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _hero(
                  title: l.t('Ongeza matokeo', 'Add Results'),
                  subtitle: l.t(
                    'Chuja kisha weka alama',
                    'Filter then enter marks',
                  ),
                  icon: Icons.playlist_add_check_rounded,
                ),
                const SizedBox(height: 12),
                _pair(
                  AppSheetField(
                    label: l.t('Mwaka', 'Year'),
                    value: '$_year',
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final years = _years.isEmpty
                          ? [
                              for (
                                var y = DateTime.now().year + 1;
                                y >= DateTime.now().year - 3;
                                y--
                              )
                                {'year': y},
                            ]
                          : _years;
                      final p = await _pickMap(
                        context: context,
                        title: l.t('Mwaka', 'Year'),
                        items: years,
                        labelOf: (e) => '${asInt(e['year'] ?? e['id']) ?? e}',
                      );
                      if (p == null) return;
                      setState(
                        () => _year = asInt(
                          years[int.parse(p.id)]['year'] ??
                              years[int.parse(p.id)]['id'],
                        ),
                      );
                      await _afterFilterChange();
                    },
                  ),
                  AppSheetField(
                    label: l.t('Mtihani', 'Exam'),
                    value: _exam == null ? null : _examL(_exam!),
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final p = await _pickMap(
                        context: context,
                        title: l.t('Mtihani', 'Exam'),
                        items: _exams,
                        labelOf: _examL,
                      );
                      if (p == null) return;
                      setState(() => _exam = _exams[int.parse(p.id)]);
                      await _afterFilterChange();
                    },
                  ),
                ),
                const SizedBox(height: 10),
                _pair(
                  AppSheetField(
                    label: l.t('Darasa', 'Class'),
                    value: _klass == null ? null : _classL(_klass!),
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final p = await _pickMap(
                        context: context,
                        title: l.t('Darasa', 'Class'),
                        items: _classes,
                        labelOf: _classL,
                      );
                      if (p == null) return;
                      setState(() {
                        _klass = _classes[int.parse(p.id)];
                        _subclass = null;
                      });
                      await _afterFilterChange();
                    },
                  ),
                  AppSheetField(
                    label: l.t('Mto', 'Stream'),
                    value: _subclass == null
                        ? l.t('Yote', 'All')
                        : _subL(_subclass!),
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final items = [
                        {
                          'subclassID': 'all',
                          'subclass_name': l.t('Yote', 'All'),
                        },
                        ..._subclasses,
                      ];
                      final p = await _pickMap(
                        context: context,
                        title: l.t('Mto', 'Stream'),
                        items: items,
                        labelOf: _subL,
                      );
                      if (p == null) return;
                      final row = items[int.parse(p.id)];
                      setState(() {
                        _subclass = s(row['subclassID']) == 'all' ? null : row;
                      });
                      await _afterFilterChange();
                    },
                  ),
                ),
                const SizedBox(height: 10),
                AppSheetField(
                  label: l.t('Somo', 'Subject'),
                  value: _subject == null ? null : _subjL(_subject!),
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: () async {
                    final p = await _pickMap(
                      context: context,
                      title: l.t('Somo', 'Subject'),
                      items: _subjects,
                      labelOf: _subjL,
                    );
                    if (p == null) return;
                    setState(() {
                      _subject = _subjects[int.parse(p.id)];
                      _component = null;
                    });
                    await _afterFilterChange();
                  },
                ),
                if (_isDuo) ...[
                  const SizedBox(height: 10),
                  AppSheetField(
                    label: l.t('Sehemu', 'Component'),
                    value: _component == null
                        ? null
                        : s(
                            _component!['component_name'] ??
                                _component!['name'] ??
                                _component!['label'],
                          ),
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final p = await _pickMap(
                        context: context,
                        title: l.t('Sehemu', 'Component'),
                        items: _components,
                        labelOf: (e) =>
                            s(e['component_name'] ?? e['name'] ?? e['label']),
                      );
                      if (p == null) return;
                      setState(() => _component = _components[int.parse(p.id)]);
                      await _afterFilterChange();
                    },
                  ),
                ],
                if (_searchOpen) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    focusNode: _searchFocus,
                    onChanged: (v) => setState(() => _query = v),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: l.t(
                        'Tafuta jina au namba ya mtihani…',
                        'Search name or index number…',
                      ),
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.clear_rounded),
                            ),
                      filled: true,
                      fillColor: context.palette.chip,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (_rows.isEmpty && !_loadingRows)
                  Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: Text(
                      _canLoad
                          ? l.t('Hakuna wanafunzi', 'No students')
                          : l.t(
                              'Chagua mtihani, darasa na somo',
                              'Choose exam, class and subject',
                            ),
                      textAlign: TextAlign.center,
                      style: _tMuted(context),
                    ),
                  )
                else ...[
                  Text(
                    l.t(
                      'Wanafunzi · $_enteredCount / ${_rows.length}',
                      'Students · $_enteredCount / ${_rows.length}',
                    ),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: context.palette.muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final r in _filtered) ...[
                    _AddResultStudentCard(
                      row: r,
                      onMarksChanged: (v) => _updateRowMarks(r, v),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_filtered.isEmpty && _query.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text(
                        l.t('Hakuna matokeo', 'No matches'),
                        textAlign: TextAlign.center,
                        style: _tMuted(context),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Ongeza matokeo', 'Add Results'),
      actions: [
        if (_classSubjectId != null)
          IconButton(
            tooltip: 'PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
            onPressed: () => downloadAndOpen(
              context,
              '/subjects/$_classSubjectId/results/${asInt(_exam?['examID'] ?? _exam?['id'])}/pdf',
              filename: 'results',
            ),
          ),
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _rows.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: body,
      bottomBar: _rows.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: context.palette.card,
                  border: Border(
                    top: BorderSide(color: context.palette.border),
                  ),
                ),
                child: SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _saving || _enteredCount == 0 ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            l.t(
                              'Hifadhi ($_enteredCount)',
                              'Save ($_enteredCount)',
                            ),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _AddResultStudentCard extends StatelessWidget {
  final _MarkRow row;
  final ValueChanged<String> onMarksChanged;

  const _AddResultStudentCard({
    required this.row,
    required this.onMarksChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final grade = row.grade.trim();
    final hasGrade = grade.isNotEmpty;
    final statusColor = hasGrade ? _arGradeColor(grade) : null;
    final cardBg = statusColor?.withValues(alpha: 0.12) ?? palette.card;
    final cardBorder = statusColor?.withValues(alpha: 0.45) ?? palette.border;
    final initial = row.name.trim().isEmpty
        ? '?'
        : row.name.trim()[0].toUpperCase();

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: cardBorder,
            width: statusColor != null ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: statusColor?.withValues(alpha: 0.18) ?? palette.chip,
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: row.photoUrl.startsWith('http')
                  ? Image.network(
                      row.photoUrl,
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Text(
                        initial,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: statusColor ?? AppColors.primary,
                        ),
                      ),
                    )
                  : Text(
                      initial,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: statusColor ?? AppColors.primary,
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  if (row.indexNo.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      row.indexNo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                      ),
                    ),
                  ],
                  if (row.gradeStatus.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      row.gradeStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: statusColor ?? palette.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: TextField(
                controller: row.marksCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                textAlign: TextAlign.center,
                onChanged: onMarksChanged,
                decoration: InputDecoration(
                  hintText: '0',
                  isDense: true,
                  filled: true,
                  fillColor: palette.card.withValues(alpha: 0.92),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color:
                          statusColor?.withValues(alpha: 0.4) ?? palette.border,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: statusColor ?? AppColors.primary,
                      width: 1.4,
                    ),
                  ),
                ),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Supervise — filters + list on ONE screen
// ===========================================================================

class TeacherSuperviseExamsScreen extends StatefulWidget {
  const TeacherSuperviseExamsScreen({super.key});

  @override
  State<TeacherSuperviseExamsScreen> createState() =>
      _TeacherSuperviseExamsScreenState();
}

class _TeacherSuperviseExamsScreenState
    extends State<TeacherSuperviseExamsScreen> {
  List<Map<String, dynamic>> _assignments = [];
  bool _loading = true;
  String? _error;
  String _category = 'all';
  late int _year;

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    if (_assignments.isEmpty) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().superviseExams(
        category: _category,
        year: _year,
      );
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      setState(() {
        _assignments = asMaps(
          data['assignments'] ?? data['items'] ?? res['assignments'],
        );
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

  String get _catLabel {
    final l = context.read<LocaleProvider>();
    return switch (_category) {
      'school_exams' => l.t('Mitihani ya shule', 'School exams'),
      'test' => l.t('Majaribio', 'Tests'),
      _ => l.t('Zote', 'All'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    Widget body;
    if (_loading && _assignments.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && _assignments.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            _hero(
              title: l.t('Simamia', 'Supervise'),
              subtitle: l.t(
                'Chagua mgawo kuchukua mahudhurio',
                'Tap an assignment to take attendance',
              ),
              icon: Icons.visibility_rounded,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppSheetField(
                    label: l.t('Aina', 'Category'),
                    value: _catLabel,
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final p = await pickFromSheet(
                        context: context,
                        title: l.t('Aina', 'Category'),
                        options: [
                          AppPickerOption(id: 'all', label: l.t('Zote', 'All')),
                          AppPickerOption(
                            id: 'school_exams',
                            label: l.t('Mitihani ya shule', 'School exams'),
                          ),
                          AppPickerOption(
                            id: 'test',
                            label: l.t('Majaribio', 'Tests'),
                          ),
                        ],
                      );
                      if (p == null) return;
                      setState(() => _category = p.id);
                      await _fetch();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppSheetField(
                    label: l.t('Mwaka', 'Year'),
                    value: '$_year',
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: () async {
                      final years = [
                        for (
                          var y = DateTime.now().year + 1;
                          y >= DateTime.now().year - 3;
                          y--
                        )
                          {'year': y},
                      ];
                      final p = await _pickMap(
                        context: context,
                        title: l.t('Mwaka', 'Year'),
                        items: years,
                        labelOf: (e) => '${e['year']}',
                      );
                      if (p == null) return;
                      setState(
                        () => _year = years[int.parse(p.id)]['year'] as int,
                      );
                      await _fetch();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_assignments.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 36),
                child: Text(
                  l.t('Hakuna mgawo', 'No assignments'),
                  textAlign: TextAlign.center,
                  style: _tMuted(context),
                ),
              )
            else
              for (var i = 0; i < _assignments.length; i++)
                Pressable(
                  delay: Duration(milliseconds: 12 * i),
                  onTap: () async {
                    await context.push(
                      '/teacher/exams/supervise/attendance',
                      extra: _assignments[i],
                    );
                    if (mounted) _fetch();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: _card(context),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _blue.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.meeting_room_rounded,
                            color: _blue,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                [
                                  s(_assignments[i]['subject_name']),
                                  s(_assignments[i]['exam_name']),
                                ].where((e) => e.isNotEmpty).join(' · '),
                                style: _tBold(context).copyWith(fontSize: 14),
                                maxLines: 2,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  s(
                                    _assignments[i]['hall_name'] ??
                                        _assignments[i]['room'],
                                  ),
                                  s(_assignments[i]['exam_date']),
                                  [
                                    _fmtTime(_assignments[i]['start_time']),
                                    _fmtTime(_assignments[i]['end_time']),
                                  ].where((e) => e.isNotEmpty).join('–'),
                                  if (_assignments[i]['students_count'] != null)
                                    '${_assignments[i]['students_count']}',
                                ].where((e) => '$e'.isNotEmpty).join(' · '),
                                style: _tMuted(context),
                              ),
                            ],
                          ),
                        ),
                        if (_assignments[i]['is_active'] == true)
                          Container(
                            margin: const EdgeInsets.only(right: 4),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: _green,
                              shape: BoxShape.circle,
                            ),
                          ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textHint,
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      );
    }

    return AppScreenScaffold(title: l.t('Simamia', 'Supervise'), body: body);
  }
}

class TeacherSuperviseAttendanceScreen extends StatefulWidget {
  final Map<String, dynamic> assignment;
  const TeacherSuperviseAttendanceScreen({super.key, required this.assignment});

  @override
  State<TeacherSuperviseAttendanceScreen> createState() =>
      _TeacherSuperviseAttendanceScreenState();
}

class _TeacherSuperviseAttendanceScreenState
    extends State<TeacherSuperviseAttendanceScreen> {
  List<Map<String, dynamic>> _students = [];
  final Map<int, String> _status = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  Map<String, Object?> get _query => {
    'hall_id': widget.assignment['hall_id'] ?? widget.assignment['hallID'],
    'subject_id':
        widget.assignment['subject_id'] ?? widget.assignment['subjectID'],
    'examID': widget.assignment['examID'] ?? widget.assignment['exam_id'],
    'exam_category': widget.assignment['exam_category'],
    'timetable_id':
        widget.assignment['timetable_id'] ?? widget.assignment['timetableID'],
    'classID': widget.assignment['classID'] ?? widget.assignment['class_id'],
    'scope': widget.assignment['scope'],
    'date': widget.assignment['exam_date'] ?? widget.assignment['date'],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final api = context.read<TeacherApi>();
      Map<String, dynamic> res;
      try {
        res = await api.superviseTakeAttendance(_query);
      } catch (_) {
        res = await api.superviseStudents(_query);
      }
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final list = asMaps(data['students'] ?? data['items'] ?? res['students']);
      _status.clear();
      for (final st in list) {
        final id = asInt(st['studentID'] ?? st['student_id'] ?? st['id']);
        if (id == null) continue;
        final raw = s(st['status'] ?? st['attendance_status']).toLowerCase();
        _status[id] = raw.startsWith('a') ? 'Absent' : 'Present';
      }
      setState(() {
        _students = list;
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

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    final examId = asInt(
      widget.assignment['examID'] ?? widget.assignment['exam_id'],
    );
    final subjectId = asInt(
      widget.assignment['subjectID'] ??
          widget.assignment['subject_id'] ??
          _query['subject_id'],
    );
    final date = s(
      widget.assignment['exam_date'] ??
          widget.assignment['date'] ??
          _query['date'],
    );
    if (examId == null || subjectId == null || date.isEmpty) return;
    if (!await confirmAction(
      context,
      sw: 'Hifadhi mahudhurio ya mtihani?',
      en: 'Save exam attendance?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final res = await context.read<TeacherApi>().saveExamAttendance(
        examId: examId,
        subjectId: subjectId,
        date: date,
        attendance: [
          for (final e in _status.entries)
            {'studentID': e.key, 'status': e.value},
        ],
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imehifadhiwa', 'Saved')));
      Navigator.pop(context);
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

  void _setAll(String status) {
    setState(() {
      for (final id in _status.keys.toList()) {
        _status[id] = status;
      }
      for (final st in _students) {
        final id = asInt(st['studentID'] ?? st['student_id'] ?? st['id']);
        if (id != null) _status[id] = status;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final title = [
      s(widget.assignment['subject_name']),
      s(widget.assignment['hall_name']),
    ].where((e) => e.isNotEmpty).join(' · ');

    Widget body;
    if (_loading && _students.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && _students.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => _setAll('Present'),
                  child: Text(l.t('Wote wapo', 'All present')),
                ),
                TextButton(
                  onPressed: () => _setAll('Absent'),
                  child: Text(l.t('Wote hawapo', 'All absent')),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: _students.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final st = _students[i];
                final id = asInt(
                  st['studentID'] ?? st['student_id'] ?? st['id'],
                );
                final name = s(
                  st['full_name'] ?? st['name'] ?? st['student_name'],
                );
                final present = (_status[id] ?? 'Present') == 'Present';
                return Pressable(
                  onTap: id == null
                      ? null
                      : () => setState(
                          () => _status[id] = present ? 'Absent' : 'Present',
                        ),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    decoration: _card(context).copyWith(
                      border: Border.all(
                        color: present
                            ? _green.withValues(alpha: 0.45)
                            : context.palette.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          present
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded,
                          color: present ? _green : AppColors.error,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(name, style: _tBody(context))),
                        Text(
                          present
                              ? l.t('Yupo', 'Present')
                              : l.t('Hayupo', 'Absent'),
                          style: _tMuted(context).copyWith(
                            color: present ? _green : AppColors.error,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: title.isEmpty ? l.t('Mahudhurio', 'Attendance') : title,
      subtitle: s(widget.assignment['exam_date']),
      body: body,
      bottomBar: _students.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                color: context.palette.card,
                child: SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving
                          ? l.t('Inahifadhi…', 'Saving…')
                          : l.t('Hifadhi', 'Save'),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

// ===========================================================================
// Exam Papers — all uploaded list + FAB upload
// ===========================================================================

class TeacherExamPapersScreen extends StatefulWidget {
  const TeacherExamPapersScreen({super.key});

  @override
  State<TeacherExamPapersScreen> createState() =>
      _TeacherExamPapersScreenState();
}

class _TeacherExamPapersScreenState extends State<TeacherExamPapersScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  @override
  void dispose() {
    final tabs = _tabs;
    super.dispose();
    tabs.dispose();
  }

  List<Map<String, dynamic>> _papersByStatus(Set<String> statuses) {
    return _papers.where((p) {
      final st = s(p['status']).toLowerCase();
      return statuses.contains(st);
    }).toList();
  }

  List<Map<String, dynamic>> _extractPapers(dynamic raw) {
    if (raw is List) return asMaps(raw);
    final m = asMap(raw);
    for (final key in const [
      'my_papers',
      'papers',
      'exam_papers',
      'uploaded_papers',
      'items',
      'data',
    ]) {
      final list = asMaps(m[key]);
      if (list.isNotEmpty) return list;
    }
    // Fall back: first non-empty list of maps that looks like papers.
    for (final e in m.entries) {
      final list = asMaps(e.value);
      if (list.isEmpty) continue;
      final sample = list.first;
      if (sample.containsKey('examPaperID') ||
          sample.containsKey('exam_paper_id') ||
          sample.containsKey('status') ||
          sample.containsKey('subject_name')) {
        return list;
      }
    }
    return const [];
  }

  Future<void> _fetch() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final api = context.read<TeacherApi>();
      final hubRes = await api.examPapers();
      if (hubRes['success'] == false) {
        throw FormError(
          s(hubRes['message']).isEmpty
              ? s(hubRes['error'])
              : s(hubRes['message']),
        );
      }
      final hub = asMap(hubRes['data'] ?? hubRes);
      var papers = _extractPapers(hub);

      // Doc: refresh with GET /exam-papers/mine (same papers).
      try {
        final mineRes = await api.examPapersMine();
        final mineRaw = mineRes.containsKey('data') ? mineRes['data'] : mineRes;
        final fromMine = _extractPapers(mineRaw);
        if (fromMine.isNotEmpty) papers = fromMine;
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _data = {...hub, 'my_papers': papers};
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

  List<Map<String, dynamic>> get _papers =>
      asMaps(_data?['my_papers']).isNotEmpty
      ? asMaps(_data?['my_papers'])
      : _extractPapers(_data);
  List<Map<String, dynamic>> get _pendingSlots =>
      asMaps(_data?['pending_slots']);
  List<Map<String, dynamic>> get _subjects => asMaps(_data?['subjects']);
  List<Map<String, dynamic>> get _exams =>
      asMaps(_data?['examinations'] ?? _data?['exams']);

  int? _paperId(Map<String, dynamic> paper) => asInt(
    paper['examPaperID'] ??
        paper['exam_paper_id'] ??
        paper['exam_paperID'] ??
        paper['paperID'] ??
        paper['paper_id'] ??
        paper['id'],
  );

  /// View/download whenever a real paper id exists, unless API explicitly
  /// says there is no file (`has_file: false` and `can_download: false`).
  bool _canDownload(Map<String, dynamic> paper) {
    final id = _paperId(paper);
    if (id == null) return false;
    if (paper['has_file'] == false && paper['can_download'] == false) {
      return false;
    }
    if (paper['can_download'] == true || paper['has_file'] == true) return true;
    // Uploaded papers in the approval chain always have a file.
    final status = s(paper['status']).toLowerCase();
    if (status == 'pending' ||
        status == 'wait_approval' ||
        status == 'approved' ||
        status == 'rejected') {
      return true;
    }
    return paper['can_download'] != false;
  }

  bool _canEdit(Map<String, dynamic> paper) {
    if (paper['can_edit'] == true) return true;
    if (paper['can_edit'] == false) return false;
    final status = s(paper['status']).toLowerCase();
    return status == 'pending' ||
        status == 'wait_approval' ||
        status == 'rejected';
  }

  String _paperTitle(Map<String, dynamic> paper) {
    final direct = [
      s(paper['subject_name'] ?? paper['subject'] ?? paper['subject_label']),
      s(paper['exam_name'] ?? paper['examination_name'] ?? paper['exam']),
      s(paper['class_name'] ?? paper['class']),
    ].where((e) => e.isNotEmpty).join(' · ');
    if (direct.isNotEmpty) return direct;

    final examId = asInt(paper['examID'] ?? paper['exam_id']);
    final csId = asInt(paper['class_subjectID'] ?? paper['class_subject_id']);
    String examName = '';
    String subjectName = '';
    for (final e in _exams) {
      if (asInt(e['examID'] ?? e['id']) == examId) {
        examName = s(e['exam_name'] ?? e['name']);
        break;
      }
    }
    for (final e in _subjects) {
      if (asInt(e['class_subjectID'] ?? e['class_subject_id'] ?? e['id']) ==
          csId) {
        subjectName = s(e['label'] ?? e['subject_name'] ?? e['subject']);
        break;
      }
      if (asInt(e['subjectID'] ?? e['subject_id']) ==
          asInt(paper['subjectID'] ?? paper['subject_id'])) {
        subjectName = s(e['label'] ?? e['subject_name'] ?? e['subject']);
      }
    }
    final resolved = [
      subjectName,
      examName,
    ].where((e) => e.isNotEmpty).join(' · ');
    if (resolved.isNotEmpty) return resolved;
    final id = asInt(
      paper['examPaperID'] ?? paper['exam_paper_id'] ?? paper['id'],
    );
    return id == null ? 'Paper' : 'Paper #$id';
  }

  String _statusLabel(LocaleProvider l, String raw) {
    switch (raw.toLowerCase()) {
      case 'wait_approval':
      case 'pending':
        return l.t('Inasubiri idhini', 'Waiting approval');
      case 'approved':
        return l.t('Imeidhinishwa', 'Approved');
      case 'rejected':
        return l.t('Imekataliwa', 'Rejected');
      default:
        return raw.isEmpty ? '—' : raw;
    }
  }

  Future<void> _viewPaper(
    int id, {
    Map<String, dynamic>? paper,
    bool inline = true,
  }) async {
    final path = '/exam-papers/$id/download';
    final name = 'exam_paper_$id';
    if (inline) {
      await viewFileInApp(
        context,
        path,
        query: const {'inline': 1},
        title: paper == null ? name : _paperTitle(paper),
        filename: name,
      );
      return;
    }
    await downloadAndOpen(context, path, filename: name);
  }

  Future<void> _openEditSheet(Map<String, dynamic> paper) async {
    final l = context.read<LocaleProvider>();
    final id = _paperId(paper);
    if (id == null) {
      showAppToast(
        context,
        l.t('Karatasi haina kitambulisho', 'Paper id missing'),
        error: true,
      );
      return;
    }
    final status = s(paper['status']).toLowerCase();
    final rejected = status == 'rejected';

    var examId = asInt(paper['examID'] ?? paper['exam_id']);
    var classSubjectId = asInt(
      paper['class_subjectID'] ?? paper['class_subject_id'],
    );
    PlatformFile? file;
    var saving = false;

    // Prefill exam / subject labels from catalogs when possible.
    Map<String, dynamic>? exam;
    for (final e in _exams) {
      if (asInt(e['examID'] ?? e['id']) == examId) {
        exam = e;
        break;
      }
    }
    Map<String, dynamic>? subject;
    for (final e in _subjects) {
      if (asInt(e['class_subjectID'] ?? e['class_subject_id'] ?? e['id']) ==
          classSubjectId) {
        subject = e;
        break;
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final media = MediaQuery.of(ctx);

            Future<void> submit() async {
              if (examId == null) {
                showAppToast(
                  ctx,
                  l.t('Chagua mtihani', 'Pick an exam'),
                  error: true,
                );
                return;
              }
              setSheet(() => saving = true);
              try {
                final api = context.read<TeacherApi>();
                final files = <http.MultipartFile>[];
                if (file?.path != null) {
                  files.add(
                    await http.MultipartFile.fromPath('file', file!.path!),
                  );
                }
                final res = await api.updateExamPaper(
                  id,
                  fields: {
                    'examID': examId,
                    if (classSubjectId != null)
                      'class_subjectID': classSubjectId,
                  },
                  files: files,
                );
                if (rejected) {
                  await api.resubmitExamPaper(id);
                }
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                showAppToast(
                  context,
                  resultMessage(
                    res,
                    rejected
                        ? l.t('Imehaririwa na kutumwa', 'Edited & resent')
                        : l.t('Imehaririwa', 'Updated'),
                  ),
                );
                await _fetch();
              } catch (e) {
                if (!ctx.mounted) return;
                showAppToast(
                  ctx,
                  e is FormError ? e.message : friendlyError(e),
                  error: true,
                );
                setSheet(() => saving = false);
              }
            }

            final sheetPalette = ctx.palette;
            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: media.size.height * 0.92,
                ),
                decoration: BoxDecoration(
                  color: sheetPalette.sheet,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.divider,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              rejected
                                  ? l.t('Hariri na tuma', 'Edit & resend')
                                  : l.t('Hariri karatasi', 'Edit paper'),
                              style: _tBold(context),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Column(
                          children: [
                            AppSheetField(
                              label: l.t('Mtihani', 'Examination'),
                              value: exam == null
                                  ? (examId?.toString())
                                  : s(exam!['exam_name'] ?? exam!['name']),
                              placeholder: l.t('Chagua', 'Choose'),
                              onTap: () async {
                                final p = await _pickMap(
                                  context: ctx,
                                  title: l.t('Mtihani', 'Examination'),
                                  items: _exams,
                                  labelOf: (e) =>
                                      s(e['exam_name'] ?? e['name']),
                                );
                                if (p == null) return;
                                setSheet(() {
                                  exam = _exams[int.parse(p.id)];
                                  examId = asInt(
                                    exam!['examID'] ?? exam!['id'],
                                  );
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            AppSheetField(
                              label: l.t('Somo', 'Subject'),
                              value: subject == null
                                  ? null
                                  : s(
                                      subject!['label'] ??
                                          subject!['subject_name'] ??
                                          subject!['subject'],
                                    ),
                              placeholder: l.t(
                                'Weka kama ilivyo (hiari)',
                                'Keep current (optional)',
                              ),
                              onTap: () async {
                                final p = await _pickMap(
                                  context: ctx,
                                  title: l.t('Somo', 'Subject'),
                                  items: _subjects,
                                  labelOf: (e) => s(
                                    e['label'] ??
                                        e['subject_name'] ??
                                        e['subject'],
                                  ),
                                );
                                if (p == null) return;
                                setSheet(() {
                                  subject = _subjects[int.parse(p.id)];
                                  classSubjectId = asInt(
                                    subject!['class_subjectID'] ??
                                        subject!['class_subject_id'] ??
                                        subject!['id'],
                                  );
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            AppSheetField(
                              label: l.t(
                                'Faili jipya (hiari)',
                                'New file (optional)',
                              ),
                              value: file?.name,
                              placeholder: l.t(
                                'Badilisha PDF / DOC',
                                'Replace PDF / DOC',
                              ),
                              icon: Icons.attach_file_rounded,
                              onTap: () async {
                                final picked = await FilePicker.platform
                                    .pickFiles(
                                      type: FileType.custom,
                                      allowedExtensions: const [
                                        'pdf',
                                        'doc',
                                        'docx',
                                      ],
                                    );
                                if (picked == null || picked.files.isEmpty) {
                                  return;
                                }
                                setSheet(() => file = picked.files.first);
                              },
                            ),
                            if (_canDownload(paper)) ...[
                              const SizedBox(height: 10),
                              TextButton.icon(
                                onPressed: () =>
                                    _viewPaper(id, paper: paper, inline: true),
                                icon: const Icon(Icons.visibility_rounded),
                                label: Text(
                                  l.t(
                                    'Angalia faili la sasa',
                                    'View current file',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        10,
                        16,
                        10 +
                            (media.viewInsets.bottom > 0
                                ? 0
                                : media.padding.bottom),
                      ),
                      decoration: BoxDecoration(
                        color: sheetPalette.card,
                        border: Border(
                          top: BorderSide(color: sheetPalette.border),
                        ),
                      ),
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: saving ? null : submit,
                          child: Text(
                            saving
                                ? l.t('Inahifadhi…', 'Saving…')
                                : rejected
                                ? l.t('Hifadhi na tuma', 'Save & resend')
                                : l.t('Hifadhi', 'Save'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _paperActions(Map<String, dynamic> paper) async {
    final l = context.read<LocaleProvider>();
    final id = _paperId(paper);
    if (id == null) {
      showAppToast(
        context,
        l.t('Karatasi haina kitambulisho', 'Paper id missing'),
        error: true,
      );
      return;
    }
    final status = s(paper['status']).toLowerCase();
    final examId = asInt(paper['examID'] ?? paper['exam_id']);
    final canDl = _canDownload(paper);
    final canEd = _canEdit(paper);
    final p = await pickFromSheet(
      context: context,
      title: _paperTitle(paper),
      options: [
        AppPickerOption(
          id: 'view',
          label: l.t('Angalia', 'View'),
          icon: Icons.visibility_rounded,
        ),
        if (canDl)
          AppPickerOption(
            id: 'download',
            label: l.t('Pakua', 'Download'),
            icon: Icons.download_rounded,
          ),
        if (status == 'approved')
          AppPickerOption(
            id: 'questions',
            label: l.t('Maswali', 'Questions'),
            icon: Icons.help_outline_rounded,
          ),
        if (canEd)
          AppPickerOption(
            id: 'edit',
            label: status == 'rejected'
                ? l.t('Hariri na tuma', 'Edit & resend')
                : l.t('Hariri', 'Edit'),
            icon: Icons.edit_rounded,
          ),
        if (examId != null)
          AppPickerOption(
            id: 'chain',
            label: l.t('Mnyororo', 'Approval chain'),
            icon: Icons.account_tree_rounded,
          ),
      ],
    );
    if (p == null || !mounted) return;
    try {
      if (p.id == 'view') {
        await _viewPaper(id, paper: paper, inline: true);
      } else if (p.id == 'download') {
        await _viewPaper(id, paper: paper, inline: false);
      } else if (p.id == 'questions') {
        await context.push(
          '/teacher/view',
          extra: {
            'title': l.t('Maswali', 'Questions'),
            'path': '/exam-papers/$id/questions',
          },
        );
      } else if (p.id == 'edit') {
        await _openEditSheet(paper);
      } else if (p.id == 'chain' && examId != null) {
        await context.push(
          '/teacher/view',
          extra: {
            'title': l.t('Mnyororo', 'Chain'),
            'path': '/exam-papers/$examId/approval-chain',
          },
        );
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _openUploadSheet({int? placeholderId}) async {
    final l = context.read<LocaleProvider>();
    if (_exams.isEmpty || _subjects.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna mtihani au somo', 'No exam or subject available'),
        error: true,
      );
      return;
    }

    Map<String, dynamic>? exam;
    Map<String, dynamic>? subject;
    Map<String, dynamic>? component;
    PlatformFile? file;
    var uploading = false;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final comps = asMaps(
              subject?['duo_papers'] ?? subject?['components'],
            );
            final isDuo =
                subject?['is_duo_subject'] == true ||
                subject?['is_duo'] == true ||
                comps.isNotEmpty;
            final media = MediaQuery.of(ctx);

            Future<void> submit() async {
              if (exam == null || subject == null) {
                showAppToast(
                  ctx,
                  l.t('Chagua mtihani na somo', 'Pick exam and subject'),
                  error: true,
                );
                return;
              }
              if (isDuo && component == null) {
                showAppToast(
                  ctx,
                  l.t('Chagua sehemu ya duo', 'Pick duo paper'),
                  error: true,
                );
                return;
              }
              if (file?.path == null) {
                showAppToast(
                  ctx,
                  l.t('Chagua faili', 'Choose a file'),
                  error: true,
                );
                return;
              }
              setSheet(() => uploading = true);
              try {
                final mp = await http.MultipartFile.fromPath(
                  'file',
                  file!.path!,
                );
                final res = await context.read<TeacherApi>().upload(
                  '/exam-papers',
                  fields: {
                    'examID': asInt(exam!['examID'] ?? exam!['id']),
                    'class_subjectID': asInt(
                      subject!['class_subjectID'] ??
                          subject!['class_subject_id'] ??
                          subject!['id'],
                    ),
                    'upload_type': 'upload',
                    if (component != null)
                      'componentID': asInt(
                        component!['componentID'] ?? component!['id'],
                      ),
                    if (placeholderId != null) 'placeholder_id': placeholderId,
                  },
                  files: [mp],
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                showAppToast(
                  context,
                  resultMessage(res, l.t('Imepakiwa', 'Uploaded')),
                );
                final data = asMap(res['data']);
                final newId = asInt(
                  res['examPaperID'] ??
                      res['exam_paper_id'] ??
                      data['examPaperID'] ??
                      data['exam_paper_id'] ??
                      res['id'] ??
                      data['id'],
                );
                await _fetch();
                // If API hub still lags, keep an optimistic row so the paper is visible.
                if (mounted &&
                    newId != null &&
                    _papers.every(
                      (p) =>
                          asInt(
                            p['examPaperID'] ?? p['exam_paper_id'] ?? p['id'],
                          ) !=
                          newId,
                    )) {
                  final row = <String, dynamic>{
                    'examPaperID': newId,
                    'examID': asInt(exam!['examID'] ?? exam!['id']),
                    'subject_name': s(
                      subject!['label'] ??
                          subject!['subject_name'] ??
                          subject!['subject'],
                    ),
                    'exam_name': s(exam!['exam_name'] ?? exam!['name']),
                    'status': 'wait_approval',
                    ...data,
                  };
                  setState(() {
                    final cur = List<Map<String, dynamic>>.from(_papers);
                    cur.insert(0, row);
                    _data = {...?_data, 'my_papers': cur};
                  });
                }
                if (newId != null && mounted) {
                  final view = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text(l.t('Imepakiwa', 'Uploaded')),
                      content: Text(
                        l.t(
                          'Unataka kuona karatasi sasa?',
                          'Do you want to view the paper now?',
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d, false),
                          child: Text(l.t('Baadaye', 'Later')),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(d, true),
                          child: Text(l.t('Angalia', 'View')),
                        ),
                      ],
                    ),
                  );
                  if (view == true && mounted) await _viewPaper(newId);
                }
              } catch (e) {
                if (!ctx.mounted) return;
                showAppToast(
                  ctx,
                  e is FormError ? e.message : friendlyError(e),
                  error: true,
                );
                setSheet(() => uploading = false);
              }
            }

            final sheetPalette = ctx.palette;
            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: media.size.height * 0.92,
                ),
                decoration: BoxDecoration(
                  color: sheetPalette.sheet,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.divider,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l.t('Pakia karatasi', 'Upload paper'),
                              style: _tBold(context),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (placeholderId != null) ...[
                              Text(
                                '${l.t('Slot', 'Slot')} #$placeholderId',
                                style: _tMuted(context),
                              ),
                              const SizedBox(height: 10),
                            ],
                            AppSheetField(
                              label: l.t('Mtihani', 'Examination'),
                              value: exam == null
                                  ? null
                                  : s(exam!['exam_name'] ?? exam!['name']),
                              placeholder: l.t('Chagua', 'Choose'),
                              onTap: () async {
                                final p = await _pickMap(
                                  context: ctx,
                                  title: l.t('Mtihani', 'Examination'),
                                  items: _exams,
                                  labelOf: (e) =>
                                      s(e['exam_name'] ?? e['name']),
                                );
                                if (p == null) return;
                                setSheet(() {
                                  exam = _exams[int.parse(p.id)];
                                  component = null;
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            AppSheetField(
                              label: l.t('Somo', 'Subject'),
                              value: subject == null
                                  ? null
                                  : s(
                                      subject!['label'] ??
                                          subject!['subject_name'] ??
                                          subject!['subject'],
                                    ),
                              placeholder: l.t('Chagua', 'Choose'),
                              onTap: () async {
                                final p = await _pickMap(
                                  context: ctx,
                                  title: l.t('Somo', 'Subject'),
                                  items: _subjects,
                                  labelOf: (e) => s(
                                    e['label'] ??
                                        e['subject_name'] ??
                                        e['subject'],
                                  ),
                                );
                                if (p == null) return;
                                setSheet(() {
                                  subject = _subjects[int.parse(p.id)];
                                  component = null;
                                });
                              },
                            ),
                            if (isDuo) ...[
                              const SizedBox(height: 10),
                              AppSheetField(
                                label: l.t('Karatasi ya duo', 'Duo paper'),
                                value: component == null
                                    ? null
                                    : s(
                                        component!['component_name'] ??
                                            component!['name'] ??
                                            component!['label'],
                                      ),
                                placeholder: l.t('Chagua', 'Choose'),
                                onTap: () async {
                                  final p = await _pickMap(
                                    context: ctx,
                                    title: l.t('Karatasi ya duo', 'Duo paper'),
                                    items: comps,
                                    labelOf: (e) => s(
                                      e['component_name'] ??
                                          e['name'] ??
                                          e['label'],
                                    ),
                                  );
                                  if (p == null) return;
                                  setSheet(
                                    () => component = comps[int.parse(p.id)],
                                  );
                                },
                              ),
                            ],
                            const SizedBox(height: 10),
                            AppSheetField(
                              label: l.t('Faili', 'Exam paper file'),
                              value: file?.name,
                              placeholder: l.t(
                                'PDF / DOC ≤10MB',
                                'PDF / DOC ≤10MB',
                              ),
                              icon: Icons.attach_file_rounded,
                              onTap: () async {
                                final picked = await FilePicker.platform
                                    .pickFiles(
                                      type: FileType.custom,
                                      allowedExtensions: const [
                                        'pdf',
                                        'doc',
                                        'docx',
                                      ],
                                    );
                                if (picked == null || picked.files.isEmpty) {
                                  return;
                                }
                                setSheet(() => file = picked.files.first);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        10,
                        16,
                        10 +
                            (media.viewInsets.bottom > 0
                                ? 0
                                : media.padding.bottom),
                      ),
                      decoration: BoxDecoration(
                        color: sheetPalette.card,
                        border: Border(
                          top: BorderSide(color: sheetPalette.border),
                        ),
                      ),
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: uploading ? null : submit,
                          icon: const Icon(Icons.upload_file_rounded),
                          label: Text(
                            uploading
                                ? l.t('Inapakia…', 'Uploading…')
                                : l.t('Pakia', 'Upload'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Color _statusColor(String status) {
    final t = status.toLowerCase();
    if (t == 'approved') return _green;
    if (t == 'rejected') return AppColors.error;
    if (t.contains('wait') || t == 'pending') return _orange;
    return AppColors.textSecondary;
  }

  Widget _paperList(
    LocaleProvider l,
    List<Map<String, dynamic>> papers, {
    required String empty,
  }) {
    if (papers.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [AppEmptyState(title: empty, imageHeight: 180)],
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _fetch,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: papers.length,
        itemBuilder: (_, i) => _PaperRow(
          title: _paperTitle(papers[i]),
          status: _statusLabel(l, s(papers[i]['status'])),
          statusColor: _statusColor(s(papers[i]['status'])),
          canEdit: _canEdit(papers[i]),
          viewLabel: l.t('Angalia', 'View'),
          editLabel: l.t('Hariri', 'Edit'),
          onOpen: () => _paperActions(papers[i]),
          onView: () async {
            final id = _paperId(papers[i]);
            if (id == null) {
              showAppToast(
                context,
                l.t('Karatasi haina kitambulisho', 'Paper id missing'),
                error: true,
              );
              return;
            }
            try {
              await _viewPaper(id, paper: papers[i], inline: true);
            } catch (e) {
              if (!mounted) return;
              showAppToast(context, friendlyError(e), error: true);
            }
          },
          onEdit: () async {
            try {
              await _openEditSheet(papers[i]);
            } catch (e) {
              if (!mounted) return;
              showAppToast(context, friendlyError(e), error: true);
            }
          },
        ),
      ),
    );
  }

  Widget _pendingSlotsList(LocaleProvider l, List<Map<String, dynamic>> slots) {
    if (slots.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            AppEmptyState(
              title: l.t('Hakuna slot zinazosubiri', 'No pending slots'),
              imageHeight: 180,
              actionLabel: l.t('Pakia', 'Upload'),
              onAction: () => _openUploadSheet(),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _fetch,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: slots.length,
        itemBuilder: (_, i) {
          final p = slots[i];
          return Pressable(
            onTap: () => _openUploadSheet(
              placeholderId: asInt(
                p['exam_paperID'] ??
                    p['examPaperID'] ??
                    p['placeholder_id'] ??
                    p['id'],
              ),
            ),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: _card(context),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s(p['subject_name'] ?? p['exam_name']),
                          style: _tBody(context),
                        ),
                        if (s(p['exam_name']).isNotEmpty &&
                            s(p['subject_name']).isNotEmpty)
                          Text(s(p['exam_name']), style: _tMuted(context)),
                      ],
                    ),
                  ),
                  Text(
                    l.t('Pakia sasa', 'Upload now'),
                    style: _tMuted(context).copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final tabsMeta = asMap(_data?['tabs']);
    final pendingSlots = _pendingSlots;
    final waiting = _papersByStatus({'wait_approval', 'pending'});
    final approved = _papersByStatus({'approved'});
    final rejected = _papersByStatus({'rejected'});

    int tabCount(String key, int fallback) {
      final n = asInt(asMap(tabsMeta[key])['count']);
      return n ?? fallback;
    }

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = Column(
        children: [
          Material(
            color: context.palette.card,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.primary,
              unselectedLabelColor: context.palette.muted,
              indicatorColor: AppColors.primary,
              labelStyle: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
              tabs: [
                Tab(
                  text:
                      '${l.t('Zinasubiri', 'Pending')} (${tabCount('pending', pendingSlots.length)})',
                ),
                Tab(
                  text:
                      '${l.t('Zinangoja', 'Waiting')} (${tabCount('waiting', waiting.length)})',
                ),
                Tab(
                  text:
                      '${l.t('Zimeidhinishwa', 'Approved')} (${tabCount('approved', approved.length)})',
                ),
                Tab(
                  text:
                      '${l.t('Zimekataliwa', 'Rejected')} (${tabCount('rejected', rejected.length)})',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _pendingSlotsList(l, pendingSlots),
                _paperList(
                  l,
                  waiting,
                  empty: l.t(
                    'Hakuna karatasi zinazosubiri idhini',
                    'No papers waiting approval',
                  ),
                ),
                _paperList(
                  l,
                  approved,
                  empty: l.t(
                    'Hakuna karatasi zilizoidhinishwa',
                    'No approved papers',
                  ),
                ),
                _paperList(
                  l,
                  rejected,
                  empty: l.t(
                    'Hakuna karatasi zilizokataliwa',
                    'No rejected papers',
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Karatasi', 'Exam Papers'),
      subtitle: l.t('Pakia na simamia', 'Upload & manage'),
      body: body,
      floatingActionButton: _data == null
          ? null
          : boardFab(context, l.t('Pakia', 'Upload'), () => _openUploadSheet()),
    );
  }
}

/// Paper list row with View/Edit that are not inside a parent gesture arena.
class _PaperRow extends StatelessWidget {
  final String title;
  final String status;
  final Color statusColor;
  final bool canEdit;
  final String viewLabel;
  final String editLabel;
  final VoidCallback onOpen;
  final VoidCallback onView;
  final VoidCallback onEdit;

  const _PaperRow({
    required this.title,
    required this.status,
    required this.statusColor,
    required this.canEdit,
    required this.viewLabel,
    required this.editLabel,
    required this.onOpen,
    required this.onView,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 2, 6),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onOpen();
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _purple.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.description_rounded,
                            color: _purple,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: _tBody(context).copyWith(fontSize: 13),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                status,
                                style: _tMuted(context).copyWith(
                                  fontSize: 11,
                                  color: statusColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: viewLabel,
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onView();
                },
                icon: const Icon(
                  Icons.visibility_rounded,
                  color: AppColors.primary,
                ),
              ),
              if (canEdit)
                IconButton(
                  tooltip: editLabel,
                  visualDensity: VisualDensity.compact,
                  iconSize: 20,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onEdit();
                  },
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Approvals — filters + Pending/History on one screen
// ===========================================================================

class TeacherExamPaperApprovalsScreen extends StatefulWidget {
  const TeacherExamPaperApprovalsScreen({super.key});

  @override
  State<TeacherExamPaperApprovalsScreen> createState() =>
      _TeacherExamPaperApprovalsScreenState();
}

class _TeacherExamPaperApprovalsScreenState
    extends State<TeacherExamPaperApprovalsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  /// `null` / omitted = all years (matches badge `pending_paper_approvals`).
  Object? _year = 'all';
  String? _term;
  Map<String, dynamic>? _exam;
  Map<String, dynamic>? _klass;
  Map<String, dynamic>? _subclass;
  Map<String, dynamic>? _subject;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  @override
  void dispose() {
    final tabs = _tabs;
    super.dispose();
    tabs.dispose();
  }

  Future<void> _fetch() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().examPaperApprovals(
        query: {
          // Omit year or pass `all` so pending matches the capabilities badge.
          'year': _year ?? 'all',
          'term': _term,
          'examID': asInt(_exam?['examID'] ?? _exam?['id']),
          'classID': asInt(_klass?['classID'] ?? _klass?['id']),
          'subclassID': asInt(_subclass?['subclassID'] ?? _subclass?['id']),
          'subjectID': asInt(_subject?['subjectID'] ?? _subject?['id']),
        },
      );
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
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

  Future<void> _decide(
    Map<String, dynamic> row, {
    required bool approve,
  }) async {
    final l = context.read<LocaleProvider>();
    final paperId = asInt(
      row['examPaperID'] ?? row['exam_paper_id'] ?? row['id'],
    );
    final logId = asInt(
      row['paper_approval_logID'] ??
          row['paper_approval_log_id'] ??
          row['log_id'],
    );
    if (paperId == null || logId == null) return;

    final ctrl = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            approve ? l.t('Idhinisha', 'Approve') : l.t('Kataa', 'Reject'),
          ),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: approve
                  ? l.t('Maoni (hiari)', 'Comment (optional)')
                  : l.t('Sababu', 'Reason'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.t('Ghairi', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                approve ? l.t('Idhinisha', 'Approve') : l.t('Kataa', 'Reject'),
              ),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      if (!approve && ctrl.text.trim().length < 3) {
        showAppToast(
          context,
          l.t('Andika sababu', 'Enter a reason'),
          error: true,
        );
        return;
      }
      final res = await context.read<TeacherApi>().submitPaperApproval(
        examPaperId: paperId,
        action: approve ? 'approve' : 'reject',
        logId: logId,
        comment: approve ? ctrl.text.trim() : null,
        rejectionReason: approve ? null : ctrl.text.trim(),
      );
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(
          res,
          approve
              ? l.t('Imeidhinishwa', 'Approved')
              : l.t('Imekataliwa', 'Rejected'),
        ),
      );
      await _fetch();
      await context.read<TeacherProvider>().load();
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(row['examPaperID'] ?? row['exam_paper_id'] ?? row['id']);
    if (id == null) return;
    final can = row['can_approve'] == true;
    final p = await pickFromSheet(
      context: context,
      title: s(row['subject_name']).isEmpty
          ? l.t('Karatasi', 'Paper')
          : s(row['subject_name']),
      options: [
        AppPickerOption(
          id: 'download',
          label: l.t('Pakua', 'Download'),
          icon: Icons.download_rounded,
        ),
        AppPickerOption(
          id: 'review',
          label: l.t('Kagua', 'Review'),
          icon: Icons.visibility_rounded,
        ),
        if (can) ...[
          AppPickerOption(
            id: 'approve',
            label: l.t('Idhinisha', 'Approve'),
            icon: Icons.check_circle_outline_rounded,
          ),
          AppPickerOption(
            id: 'reject',
            label: l.t('Kataa', 'Reject'),
            icon: Icons.cancel_outlined,
          ),
        ],
      ],
    );
    if (p == null || !mounted) return;
    if (p.id == 'download') {
      await downloadAndOpen(
        context,
        '/exam-papers/$id/download',
        filename: 'exam_paper_$id',
      );
    } else if (p.id == 'review') {
      await context.push(
        '/teacher/view',
        extra: {
          'title': l.t('Ukaguzi', 'Review'),
          'path': '/exam-paper-approvals/$id/review',
        },
      );
    } else if (p.id == 'approve') {
      await _decide(row, approve: true);
    } else if (p.id == 'reject') {
      await _decide(row, approve: false);
    }
  }

  Widget _list(List<Map<String, dynamic>> rows, String empty) {
    if (rows.isEmpty) {
      return Center(child: Text(empty, style: _tMuted(context)));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      itemCount: rows.length,
      itemBuilder: (_, i) {
        final p = rows[i];
        return Pressable(
          onTap: () => _open(p),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: _card(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    s(p['exam_name']),
                    s(p['subject_name']),
                  ].where((e) => e.isNotEmpty).join(' · '),
                  style: _tBold(context).copyWith(fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    s(p['class_name']),
                    s(p['teacher_name']),
                    s(p['step'] ?? p['approval_step']),
                    s(p['uploaded_at'] ?? p['created_at']),
                  ].where((e) => e.isNotEmpty).join(' · '),
                  style: _tMuted(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openFilters() async {
    final l = context.read<LocaleProvider>();
    final years = asMaps(_data?['available_years'] ?? _data?['years']);
    final exams = asMaps(_data?['examinations'] ?? _data?['exams']);
    final classes = asMaps(_data?['classes']);
    final subclasses = asMaps(_data?['subclasses']);
    final subjects = asMaps(_data?['subjects']);

    var year = _year;
    var term = _term;
    var exam = _exam;
    var klass = _klass;
    var subclass = _subclass;
    var subject = _subject;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final termLabel = switch (term) {
              'first_term' => l.t('Muhula 1', 'First term'),
              'second_term' => l.t('Muhula 2', 'Second term'),
              _ => l.t('Yote', 'All'),
            };
            return Container(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                16 + MediaQuery.of(ctx).padding.bottom,
              ),
              decoration: BoxDecoration(
                color: ctx.palette.sheet,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.divider,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(l.t('Chuja', 'Filter'), style: _tBold(context)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AppSheetField(
                            label: l.t('Mwaka', 'Year'),
                            value:
                                year == null ||
                                    year == 'all' ||
                                    '$year' == 'all'
                                ? l.t('Yote', 'All')
                                : '$year',
                            placeholder: l.t('Chagua', 'Choose'),
                            onTap: () async {
                              final items = <Map<String, dynamic>>[
                                {'year': 'all', 'label': l.t('Yote', 'All')},
                                if (years.isEmpty)
                                  for (
                                    var y = DateTime.now().year + 1;
                                    y >= DateTime.now().year - 3;
                                    y--
                                  )
                                    {'year': y}
                                else
                                  ...years,
                              ];
                              final p = await _pickMap(
                                context: ctx,
                                title: l.t('Mwaka', 'Year'),
                                items: items,
                                labelOf: (e) {
                                  final y = e['year'] ?? e['id'];
                                  if (y == null ||
                                      y == 'all' ||
                                      '$y' == 'all') {
                                    return l.t('Yote', 'All');
                                  }
                                  return s(e['label']).isNotEmpty
                                      ? s(e['label'])
                                      : '$y';
                                },
                              );
                              if (p == null) return;
                              setSheet(() {
                                final raw =
                                    items[int.parse(p.id)]['year'] ??
                                    items[int.parse(p.id)]['id'];
                                if (raw == null ||
                                    raw == 'all' ||
                                    '$raw' == 'all') {
                                  year = 'all';
                                } else {
                                  year = asInt(raw) ?? raw;
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppSheetField(
                            label: l.t('Muhula', 'Term'),
                            value: termLabel,
                            placeholder: l.t('Chagua', 'Choose'),
                            onTap: () async {
                              final p = await pickFromSheet(
                                context: ctx,
                                title: l.t('Muhula', 'Term'),
                                options: [
                                  AppPickerOption(
                                    id: '',
                                    label: l.t('Yote', 'All'),
                                  ),
                                  AppPickerOption(
                                    id: 'first_term',
                                    label: l.t('Muhula 1', 'First term'),
                                  ),
                                  AppPickerOption(
                                    id: 'second_term',
                                    label: l.t('Muhula 2', 'Second term'),
                                  ),
                                ],
                              );
                              if (p == null) return;
                              setSheet(() => term = p.id.isEmpty ? null : p.id);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    AppSheetField(
                      label: l.t('Mtihani', 'Exam'),
                      value: exam == null
                          ? l.t('Yote', 'All')
                          : s(exam!['exam_name'] ?? exam!['name']),
                      placeholder: l.t('Chagua', 'Choose'),
                      onTap: () async {
                        final items = [
                          {'examID': '', 'exam_name': l.t('Yote', 'All')},
                          ...exams,
                        ];
                        final p = await _pickMap(
                          context: ctx,
                          title: l.t('Mtihani', 'Exam'),
                          items: items,
                          labelOf: (e) => s(e['exam_name'] ?? e['name']),
                        );
                        if (p == null) return;
                        final row = items[int.parse(p.id)];
                        setSheet(() {
                          exam = s(row['examID']).isEmpty ? null : row;
                        });
                      },
                    ),
                    if (classes.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: AppSheetField(
                              label: l.t('Darasa', 'Class'),
                              value: klass == null
                                  ? l.t('Yote', 'All')
                                  : s(klass!['class_name'] ?? klass!['name']),
                              placeholder: l.t('Chagua', 'Choose'),
                              onTap: () async {
                                final items = [
                                  {
                                    'classID': '',
                                    'class_name': l.t('Yote', 'All'),
                                  },
                                  ...classes,
                                ];
                                final p = await _pickMap(
                                  context: ctx,
                                  title: l.t('Darasa', 'Class'),
                                  items: items,
                                  labelOf: (e) =>
                                      s(e['class_name'] ?? e['name']),
                                );
                                if (p == null) return;
                                final row = items[int.parse(p.id)];
                                setSheet(() {
                                  klass = s(row['classID']).isEmpty
                                      ? null
                                      : row;
                                  subclass = null;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppSheetField(
                              label: l.t('Mto', 'Stream'),
                              value: subclass == null
                                  ? l.t('Yote', 'All')
                                  : s(
                                      subclass!['subclass_name'] ??
                                          subclass!['name'],
                                    ),
                              placeholder: l.t('Chagua', 'Choose'),
                              onTap: () async {
                                final items = [
                                  {
                                    'subclassID': '',
                                    'subclass_name': l.t('Yote', 'All'),
                                  },
                                  ...subclasses,
                                ];
                                final p = await _pickMap(
                                  context: ctx,
                                  title: l.t('Mto', 'Stream'),
                                  items: items,
                                  labelOf: (e) =>
                                      s(e['subclass_name'] ?? e['name']),
                                );
                                if (p == null) return;
                                final row = items[int.parse(p.id)];
                                setSheet(() {
                                  subclass = s(row['subclassID']).isEmpty
                                      ? null
                                      : row;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (subjects.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      AppSheetField(
                        label: l.t('Somo', 'Subject'),
                        value: subject == null
                            ? l.t('Yote', 'All')
                            : s(subject!['subject_name'] ?? subject!['name']),
                        placeholder: l.t('Chagua', 'Choose'),
                        onTap: () async {
                          final items = [
                            {
                              'subjectID': '',
                              'subject_name': l.t('Yote', 'All'),
                            },
                            ...subjects,
                          ];
                          final p = await _pickMap(
                            context: ctx,
                            title: l.t('Somo', 'Subject'),
                            items: items,
                            labelOf: (e) =>
                                s(e['subject_name'] ?? e['name'] ?? e['label']),
                          );
                          if (p == null) return;
                          final row = items[int.parse(p.id)];
                          setSheet(() {
                            subject = s(row['subjectID']).isEmpty ? null : row;
                          });
                        },
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 48,
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          setState(() {
                            _year = year;
                            _term = term;
                            _exam = exam;
                            _klass = klass;
                            _subclass = subclass;
                            _subject = subject;
                          });
                          Navigator.pop(ctx);
                          _fetch();
                        },
                        child: Text(l.t('Tekeleza', 'Apply')),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final pending = asMaps(_data?['pending']);
    final history = asMaps(_data?['history']);
    final pendingCount = asInt(_data?['pending_count']) ?? pending.length;

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = Column(
        children: [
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
              Tab(text: '${l.t('Zinazosubiri', 'Pending')} ($pendingCount)'),
              Tab(text: '${l.t('Historia', 'History')} (${history.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _list(
                  pending,
                  l.t(
                    'Hakuna zinazosubiri idhini',
                    'No pending approvals found.',
                  ),
                ),
                _list(history, l.t('Hakuna historia', 'No history')),
              ],
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Idhini za karatasi', 'Paper Approvals'),
      body: body,
      floatingActionButton: _data == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _openFilters,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.filter_list_rounded),
              label: Text(
                l.t('Chuja', 'Filter'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }
}

// ===========================================================================
// Invigilator Attendance
// ===========================================================================

class TeacherExamAttendanceScreen extends StatefulWidget {
  const TeacherExamAttendanceScreen({super.key});

  @override
  State<TeacherExamAttendanceScreen> createState() =>
      _TeacherExamAttendanceScreenState();
}

class _TeacherExamAttendanceScreenState
    extends State<TeacherExamAttendanceScreen> {
  List<Map<String, dynamic>> _assignments = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    if (_assignments.isEmpty) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().examAttendanceHub();
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      setState(() {
        _assignments = asMaps(
          data['assignments'] ?? data['items'] ?? res['assignments'],
        );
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

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    Widget body;
    if (_loading && _assignments.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && _assignments.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            _hero(
              title: l.t('Mahudhurio', 'Attendance'),
              subtitle: l.t(
                'Gusa mgawo kuchukua mahudhurio',
                'Tap an assignment to mark attendance',
              ),
              icon: Icons.how_to_reg_rounded,
            ),
            const SizedBox(height: 14),
            if (_assignments.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 36),
                child: Text(
                  l.t('Hakuna mgawo', 'No assignments'),
                  textAlign: TextAlign.center,
                  style: _tMuted(context),
                ),
              )
            else
              for (var i = 0; i < _assignments.length; i++)
                Pressable(
                  delay: Duration(milliseconds: 12 * i),
                  onTap: () async {
                    final id = asInt(
                      _assignments[i]['id'] ??
                          _assignments[i]['examID'] ??
                          _assignments[i]['exam_id'],
                    );
                    if (id == null) return;
                    await context.push(
                      '/teacher/exams/attendance/$id',
                      extra: _assignments[i],
                    );
                    if (mounted) _fetch();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: _card(context),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _teal.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.how_to_reg_rounded,
                            color: _teal,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                [
                                  s(_assignments[i]['exam_name']),
                                  s(_assignments[i]['subject_name']),
                                ].where((e) => e.isNotEmpty).join(' · '),
                                style: _tBold(context).copyWith(fontSize: 14),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  s(_assignments[i]['class_name']),
                                  s(_assignments[i]['exam_date']),
                                ].where((e) => e.isNotEmpty).join(' · '),
                                style: _tMuted(context),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textHint,
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Mahudhurio ya mtihani', 'Exam Attendance'),
      body: body,
    );
  }
}

class TeacherExamAttendanceDetailScreen extends StatefulWidget {
  final int id;
  final Map<String, dynamic> assignment;
  const TeacherExamAttendanceDetailScreen({
    super.key,
    required this.id,
    required this.assignment,
  });

  @override
  State<TeacherExamAttendanceDetailScreen> createState() =>
      _TeacherExamAttendanceDetailScreenState();
}

class _TeacherExamAttendanceDetailScreenState
    extends State<TeacherExamAttendanceDetailScreen> {
  Map<String, dynamic>? _data;
  final Map<int, String> _status = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int? _subjectId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().examAttendanceDetails(
        widget.id,
      );
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final subjects = asMaps(data['subjects']);
      final subject = subjects.isEmpty ? null : subjects.first;
      final sid = asInt(
        subject?['subjectID'] ??
            subject?['subject_id'] ??
            data['subjectID'] ??
            widget.assignment['subjectID'],
      );
      final students = asMaps(
        subject?['students'] ?? data['students'] ?? data['items'],
      ).where((st) => st['can_enter_result'] != false).toList();
      _status.clear();
      for (final st in students) {
        final id = asInt(st['studentID'] ?? st['student_id'] ?? st['id']);
        if (id == null) continue;
        final raw = s(st['status'] ?? st['attendance_status']).toLowerCase();
        _status[id] = raw.startsWith('a') ? 'Absent' : 'Present';
      }
      setState(() {
        _data = {...data, '_students': students};
        _subjectId = sid;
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

  List<Map<String, dynamic>> get _students => asMaps(_data?['_students']);

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    final examId = asInt(
      _data?['examID'] ??
          widget.assignment['examID'] ??
          widget.assignment['exam_id'] ??
          widget.id,
    );
    final subjectId =
        _subjectId ??
        asInt(
          widget.assignment['subjectID'] ?? widget.assignment['subject_id'],
        );
    if (examId == null || subjectId == null) return;
    if (!await confirmAction(
      context,
      sw: 'Hifadhi mahudhurio ya mtihani?',
      en: 'Save exam attendance?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final res = await context.read<TeacherApi>().saveInvigilatorAttendance(
        examId: examId,
        subjectId: subjectId,
        attendance: [
          for (final e in _status.entries)
            {'studentID': e.key, 'status': e.value},
        ],
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imehifadhiwa', 'Saved')));
      Navigator.pop(context);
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

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final students = _students;

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else if (students.isEmpty) {
      body = AppEmptyState(
        title: l.t('Hakuna wanafunzi', 'No students'),
        imageHeight: 140,
      );
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: students.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final st = students[i];
          final id = asInt(st['studentID'] ?? st['student_id'] ?? st['id']);
          final name = s(st['full_name'] ?? st['name'] ?? st['student_name']);
          final present = (_status[id] ?? 'Present') == 'Present';
          return Pressable(
            onTap: id == null
                ? null
                : () => setState(
                    () => _status[id] = present ? 'Absent' : 'Present',
                  ),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: _card(context).copyWith(
                border: Border.all(
                  color: present
                      ? _green.withValues(alpha: 0.45)
                      : context.palette.border,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    present ? Icons.check_circle_rounded : Icons.cancel_rounded,
                    color: present ? _green : AppColors.error,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(name, style: _tBody(context))),
                  Text(
                    present ? l.t('Yupo', 'Present') : l.t('Hayupo', 'Absent'),
                    style: _tMuted(context).copyWith(
                      color: present ? _green : AppColors.error,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return AppScreenScaffold(
      title: s(widget.assignment['exam_name']).isEmpty
          ? l.t('Mahudhurio', 'Attendance')
          : s(widget.assignment['exam_name']),
      subtitle: s(widget.assignment['subject_name']),
      body: body,
      bottomBar: students.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                color: context.palette.card,
                child: SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving
                          ? l.t('Inahifadhi…', 'Saving…')
                          : l.t('Hifadhi', 'Save'),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
