import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import '../data/teacher_provider.dart';
import 'teacher_kit.dart';

const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _teal = Color(0xFF00897B);
const _blue = Color(0xFF1565C0);
const _muted = Color(0xFF757575);

Color _gradeColor(String g) {
  switch (g.toUpperCase()) {
    case 'A':
      return _green;
    case 'B':
      return _teal;
    case 'C':
      return _blue;
    case 'D':
      return _orange;
    case 'E':
    case 'F':
      return AppColors.error;
    default:
      return _muted;
  }
}

Color _remarkColor(String remark) {
  final r = remark.toLowerCase();
  if (r.contains('excellent')) return _green;
  if (r.contains('very good')) return _teal;
  if (r.contains('good')) return _blue;
  if (r.contains('satisfactory')) return _orange;
  if (r.contains('fail')) return AppColors.error;
  return _muted;
}

String _cleanClassLabel(String raw) {
  final cls = raw.trim();
  if (cls.isEmpty) return cls;
  final parts = cls.split(RegExp(r'\s*[-–]\s*'));
  if (parts.length == 2) {
    final a = parts[0].trim();
    final b = parts[1].trim();
    if (b.toLowerCase().startsWith(a.toLowerCase()) ||
        b.toLowerCase().contains(a.toLowerCase())) {
      return b;
    }
  }
  return cls;
}

String _subjectTitle(Map<String, dynamic> sub) {
  final name = s(sub['subject_name']).isNotEmpty
      ? s(sub['subject_name'])
      : s(sub['subject']);
  var cls = s(sub['class_label']);
  if (cls.isEmpty) {
    cls = [
      s(sub['class_name']),
      s(sub['subclass_name']),
    ].where((e) => e.isNotEmpty).join(' ');
  }
  cls = _cleanClassLabel(cls);
  if (name.isNotEmpty && cls.toLowerCase().startsWith(name.toLowerCase())) {
    final rest = cls
        .substring(name.length)
        .replaceFirst(RegExp(r'^[\s·\-–]+'), '');
    if (rest.isEmpty) return name;
    return '$name \u00B7 $rest';
  }
  if (name.isEmpty) return cls;
  if (cls.isEmpty) return name;
  return '$name \u00B7 $cls';
}

int? _classSubjectId(Map<String, dynamic>? m) =>
    asInt(m?['class_subjectID'] ?? m?['class_subject_id']);

String _studentName(Map<String, dynamic> st) {
  final full = s(st['full_name']);
  if (full.isNotEmpty) return full;
  return [
    s(st['first_name']),
    s(st['middle_name']),
    s(st['last_name']),
  ].where((e) => e.isNotEmpty).join(' ');
}

String _initialOf(String name) {
  final t = name.trim();
  if (t.isEmpty) return '?';
  return t[0].toUpperCase();
}

/// Auto grade + remark from marks (percent of max).
({String grade, String remark}) _gradeFor(double marks, double maxMarks) {
  final p = maxMarks <= 0 ? 0.0 : (marks / maxMarks) * 100.0;
  if (p >= 75) return (grade: 'A', remark: 'Excellent');
  if (p >= 65) return (grade: 'B', remark: 'Very good');
  if (p >= 45) return (grade: 'C', remark: 'Good');
  if (p >= 30) return (grade: 'D', remark: 'Satisfactory');
  return (grade: 'F', remark: 'Fail');
}

/// Show whole numbers without `.00`; keep user decimals as typed/needed.
String _formatMarks(Object? raw) {
  if (raw == null) return '';
  final t = '$raw'.trim();
  if (t.isEmpty) return '';
  final v = double.tryParse(t);
  if (v == null) return t;
  if (v == v.roundToDouble()) return v.toInt().toString();
  var s = v.toStringAsFixed(2);
  s = s.replaceFirst(RegExp(r'0+$'), '');
  s = s.replaceFirst(RegExp(r'\.$'), '');
  return s;
}

enum SubjectResultsMode { add, edit, view }

class _MarkRow {
  final int id;
  final String name;
  final String indexNo;
  final String photoUrl;
  final bool canEnter;
  String marks;
  String grade;
  String remark;
  late final TextEditingController marksCtrl;

  _MarkRow({
    required this.id,
    required this.name,
    required this.indexNo,
    required this.canEnter,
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
    return '$g \u00B7 $r';
  }

  void dispose() => marksCtrl.dispose();
}

/// My Subjects → Add / Edit / View Results.
class TeacherSubjectResultsScreen extends StatefulWidget {
  final SubjectResultsMode mode;

  const TeacherSubjectResultsScreen({
    super.key,
    this.mode = SubjectResultsMode.add,
  });

  const TeacherSubjectResultsScreen.edit({super.key})
    : mode = SubjectResultsMode.edit;

  const TeacherSubjectResultsScreen.view({super.key})
    : mode = SubjectResultsMode.view;

  @override
  State<TeacherSubjectResultsScreen> createState() =>
      _TeacherSubjectResultsScreenState();
}

class _TeacherSubjectResultsScreenState
    extends State<TeacherSubjectResultsScreen> {
  bool get _editMode => widget.mode == SubjectResultsMode.edit;
  bool get _viewMode => widget.mode == SubjectResultsMode.view;
  bool get _readOnly => _viewMode;

  bool _loadingSubjects = true;
  bool _loadingHub = false;
  bool _loadingRows = false;
  bool _saving = false;
  String? _error;

  List<Map<String, dynamic>> _subjects = const [];
  Map<String, dynamic>? _subject;
  Map<String, dynamic>? _hub;
  Map<String, dynamic>? _paper;
  Map<String, dynamic>? _exam;
  String? _termFilter;
  final List<_MarkRow> _rows = [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  bool get _isDuo =>
      _hub?['is_duo'] == true ||
      _subject?['is_duo_subject'] == true ||
      _papers.isNotEmpty;

  List<Map<String, dynamic>> get _papers {
    final fromHub = asMaps(_hub?['my_papers']);
    if (fromHub.isNotEmpty) return fromHub;
    return asMaps(_subject?['my_papers']);
  }

  List<String> get _terms =>
      (_hub?['terms'] as List?)
          ?.map((e) => '$e')
          .where((e) => e.isNotEmpty)
          .toList() ??
      const [];

  List<Map<String, dynamic>> get _exams {
    var list = asMaps(_hub?['examinations']);
    if (_viewMode) {
      if (_termFilter != null && _termFilter!.isNotEmpty) {
        list = list.where((e) => s(e['term']) == _termFilter).toList();
      }
    } else {
      list = list.where((e) {
        if (e['is_term_closed'] == true) return false;
        if (e['editable'] == false) return false;
        if (e['enter_result'] == false) return false;
        return true;
      }).toList();
    }
    if (_editMode || _viewMode) {
      list = [...list]
        ..sort((a, b) {
          final ah = a['has_results'] == true ? 0 : 1;
          final bh = b['has_results'] == true ? 0 : 1;
          if (ah != bh) return ah.compareTo(bh);
          final ac = asInt(a['results_count']) ?? 0;
          final bc = asInt(b['results_count']) ?? 0;
          return bc.compareTo(ac);
        });
    }
    return list;
  }

  double get _maxMarks {
    final fromPaper = asInt(_paper?['max_marks'] ?? _paper?['maxMarks']);
    if (fromPaper != null && fromPaper > 0) return fromPaper.toDouble();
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  void _disposeRows() {
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
  }

  @override
  void dispose() {
    _disposeRows();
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

  String get _gateMessage => context.read<LocaleProvider>().t(
    _editMode ? 'Kuhariri matokeo kumefungwa.' : 'Kuongeza matokeo kumefungwa.',
    _editMode ? 'Editing results is disabled.' : 'Adding results is disabled.',
  );

  Future<void> _bootstrap() async {
    final teacher = context.read<TeacherProvider>();
    if (!_viewMode && !teacher.can('can_add_results')) {
      setState(() {
        _loadingSubjects = false;
        _error = _gateMessage;
      });
      return;
    }
    await _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    setState(() {
      _loadingSubjects = true;
      _error = null;
    });
    try {
      final api = context.read<TeacherApi>();
      final res = switch (widget.mode) {
        SubjectResultsMode.view => await api.subjectResultsViewSubjects(),
        SubjectResultsMode.edit => await api.subjectResultsEditSubjects(),
        SubjectResultsMode.add => await api.subjectResultsSubjects(),
      };
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      if (!_viewMode && res['can_add_results'] == false) {
        throw FormError(_gateMessage);
      }
      final data = asMap(res['data'] ?? res);
      final list = asMaps(data['subjects']).isNotEmpty
          ? asMaps(data['subjects'])
          : asMaps(res['subjects']);
      setState(() {
        _subjects = list;
        _loadingSubjects = false;
      });
      // View Results: leave subject empty so placeholder shows.
      if (!_viewMode && list.isNotEmpty) {
        await _selectSubject(list.first, autoExam: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loadingSubjects = false;
      });
    }
  }

  Future<void> _selectSubject(
    Map<String, dynamic> sub, {
    bool autoExam = false,
  }) async {
    _disposeRows();
    setState(() {
      _subject = sub;
      _hub = null;
      _paper = null;
      _exam = null;
      _termFilter = null;
      _loadingHub = true;
      _error = null;
    });
    final id = _classSubjectId(sub);
    if (id == null) {
      setState(() => _loadingHub = false);
      return;
    }
    try {
      final api = context.read<TeacherApi>();
      final res = switch (widget.mode) {
        SubjectResultsMode.view => await api.subjectResultsViewHub(id),
        SubjectResultsMode.edit => await api.subjectResultsEditHub(id),
        SubjectResultsMode.add => await api.subjectResultsHub(id),
      };
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      if (!_viewMode && res['can_add_results'] == false) {
        throw FormError(_gateMessage);
      }
      final data = asMap(res['data'] ?? res);
      final hub = data.isNotEmpty ? data : res;
      final papers = asMaps(hub['my_papers']);
      setState(() {
        _hub = hub;
        _loadingHub = false;
        if (papers.length == 1) _paper = papers.first;
      });
      if (autoExam && _exams.isNotEmpty) {
        if (papers.isEmpty || _paper != null || papers.length <= 1) {
          final ordered = [..._exams]
            ..sort((a, b) {
              final ia = asInt(a['exam_id'] ?? a['examID'] ?? a['id']) ?? 0;
              final ib = asInt(b['exam_id'] ?? b['examID'] ?? b['id']) ?? 0;
              return ib.compareTo(ia);
            });
          await _selectExam(ordered.first);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loadingHub = false;
      });
    }
  }

  Future<void> _pickSubject() async {
    final l = context.read<LocaleProvider>();
    if (_subjects.isEmpty) return;
    final p = await pickFromSheet(
      context: context,
      title: l.t('Chagua somo', 'Select subject'),
      options: [
        for (final sub in _subjects)
          AppPickerOption(
            id: '${_classSubjectId(sub) ?? ''}',
            label: _subjectTitle(sub),
            icon: Icons.menu_book_rounded,
            iconColor: _orange,
          ),
      ],
    );
    if (!mounted || p == null || p.id.isEmpty) return;
    final id = int.tryParse(p.id);
    for (final sub in _subjects) {
      if (_classSubjectId(sub) == id) {
        await _selectSubject(sub, autoExam: false);
        return;
      }
    }
  }

  Future<void> _pickExam() async {
    final l = context.read<LocaleProvider>();
    if (_subject == null) {
      showAppToast(
        context,
        l.t('Chagua somo kwanza.', 'Select a subject first.'),
        error: true,
      );
      return;
    }
    if (_loadingHub) return;
    if (_exams.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna mitihani ya kuingizia.', 'No exams open for entry.'),
        error: true,
      );
      return;
    }
    final p = await pickFromSheet(
      context: context,
      title: l.t('Chagua mtihani', 'Select exam'),
      options: [
        for (final e in _exams)
          AppPickerOption(
            id: '${asInt(e['exam_id'] ?? e['examID'] ?? e['id']) ?? ''}',
            label: s(e['exam_name'] ?? e['name']),
            subtitle: [
              if (s(e['year_label']).isNotEmpty) s(e['year_label']),
              if (s(e['term']).isNotEmpty) s(e['term']),
              if ((_editMode || _viewMode) && e['has_results'] == true)
                l.t(
                  'Matokeo ${asInt(e['results_count']) ?? ''}'.trim(),
                  'Results ${asInt(e['results_count']) ?? ''}'.trim(),
                ),
            ].where((x) => x.isNotEmpty).join(' \u00B7 '),
            icon: Icons.quiz_rounded,
            iconColor: _orange,
          ),
      ],
    );
    if (!mounted || p == null || p.id.isEmpty) return;
    final id = int.tryParse(p.id);
    for (final e in _exams) {
      if (asInt(e['exam_id'] ?? e['examID'] ?? e['id']) == id) {
        if (_isDuo && _papers.length > 1 && _paper == null) {
          _disposeRows();
          setState(() => _exam = e);
          showAppToast(
            context,
            l.t(
              'Chagua paper kisha wanafunzi watapakia.',
              'Pick a paper next.',
            ),
            animate: false,
          );
          return;
        }
        await _selectExam(e);
        return;
      }
    }
  }

  Future<void> _pickPaper() async {
    final l = context.read<LocaleProvider>();
    final papers = _papers;
    if (papers.isEmpty) return;
    final p = await pickFromSheet(
      context: context,
      title: l.t('Chagua paper', 'Select paper'),
      options: [
        for (final paper in papers)
          AppPickerOption(
            id: '${asInt(paper['componentID'] ?? paper['id']) ?? ''}',
            label: s(paper['paper_name'] ?? paper['name'] ?? paper['label']),
            subtitle: asInt(paper['max_marks']) == null
                ? null
                : 'Max ${asInt(paper['max_marks'])}',
            icon: Icons.description_rounded,
            iconColor: _orange,
          ),
      ],
    );
    if (!mounted || p == null || p.id.isEmpty) return;
    final id = int.tryParse(p.id);
    for (final paper in papers) {
      if (asInt(paper['componentID'] ?? paper['id']) == id) {
        setState(() => _paper = paper);
        if (_exam != null) await _selectExam(_exam!);
        return;
      }
    }
  }

  Future<void> _selectExam(Map<String, dynamic> exam) async {
    if (_isDuo && _papers.length > 1 && _paper == null) {
      _disposeRows();
      setState(() => _exam = exam);
      return;
    }
    _disposeRows();
    setState(() {
      _exam = exam;
      _loadingRows = true;
      _error = null;
    });
    final csId = _classSubjectId(_subject);
    final examId = asInt(exam['exam_id'] ?? exam['examID'] ?? exam['id']);
    final componentId = asInt(_paper?['componentID'] ?? _paper?['id']);
    if (csId == null || examId == null) {
      setState(() => _loadingRows = false);
      return;
    }
    try {
      final api = context.read<TeacherApi>();
      final studentsRes = await api.subjectStudents(csId);
      Map<String, dynamic> resultData = const {};
      try {
        final resultsRes = switch (widget.mode) {
          SubjectResultsMode.view => await api.subjectResultsViewMarks(
            classSubjectId: csId,
            examId: examId,
            componentId: componentId,
          ),
          SubjectResultsMode.edit => await api.subjectResultsEditMarks(
            classSubjectId: csId,
            examId: examId,
            componentId: componentId,
          ),
          SubjectResultsMode.add => await api.results(
            csId,
            examId: examId,
            componentId: componentId,
          ),
        };
        resultData = asMap(resultsRes['data'] ?? resultsRes);
      } catch (_) {
        // No existing marks yet — fine for first entry / empty edit.
      }
      if (!mounted) return;

      final students = asMaps(
        asMap(studentsRes['data'] ?? studentsRes)['students'] ??
            studentsRes['students'],
      );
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
        final marksText = _formatMarks(m);
        var grade = s(r['grade']);
        var remark = s(r['remark'] ?? r['remarks']);
        if (marksText.isNotEmpty) {
          final v = double.tryParse(marksText);
          if (v != null) {
            final auto = _gradeFor(v, _maxMarks);
            if (grade.isEmpty) grade = auto.grade;
            if (remark.isEmpty) remark = auto.remark;
          }
        }
        byId[id] = {
          'marks': marksText,
          'grade': grade,
          'remark': remark,
          'name': s(r['student_name']),
          'index': s(r['examination_number'] ?? r['admission_number']),
          'photo': s(r['photo'] ?? r['photo_url'] ?? r['image']),
        };
      }

      final rows = <_MarkRow>[];
      if (students.isNotEmpty) {
        for (final st in students) {
          final id = asInt(st['studentID'] ?? st['student_id'] ?? st['id']);
          if (id == null) continue;
          final existing = byId[id];
          final photo = s(st['photo'] ?? st['photo_url'] ?? st['image']);
          rows.add(
            _MarkRow(
              id: id,
              name: _studentName(st),
              indexNo: s(st['examination_number']),
              photoUrl: photo.isNotEmpty ? photo : (existing?['photo'] ?? ''),
              canEnter: !_readOnly && st['can_enter_result'] != false,
              marks: existing?['marks'] ?? '',
              grade: existing?['grade'] ?? '',
              remark: existing?['remark'] ?? '',
            ),
          );
        }
      } else {
        for (final e in byId.entries) {
          rows.add(
            _MarkRow(
              id: e.key,
              name: e.value['name'] ?? '',
              indexNo: e.value['index'] ?? '',
              photoUrl: e.value['photo'] ?? '',
              canEnter: false,
              marks: e.value['marks'] ?? '',
              grade: e.value['grade'] ?? '',
              remark: e.value['remark'] ?? '',
            ),
          );
        }
      }
      if (!mounted) {
        for (final r in rows) {
          r.dispose();
        }
        return;
      }
      setState(() {
        _rows.addAll(rows);
        _loadingRows = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRows = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  void _updateRowMarks(_MarkRow row, String raw) {
    if (!row.canEnter) return;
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

    // Only rewrite the field when clamping; keep user-typed decimals otherwise.
    final needsClamp = marks != v;
    final text = needsClamp ? _formatMarks(marks) : t;
    if (needsClamp && text != row.marksCtrl.text) {
      row.marksCtrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    final auto = _gradeFor(marks, _maxMarks);
    setState(() {
      row.marks = text;
      row.grade = auto.grade;
      row.remark = auto.remark;
    });
  }

  Future<void> _pickTerm() async {
    final l = context.read<LocaleProvider>();
    if (_terms.isEmpty) return;
    final p = await pickFromSheet(
      context: context,
      title: l.t('Chagua muhula', 'Select term'),
      options: [
        AppPickerOption(
          id: '__all__',
          label: l.t('Muhula wote', 'All terms'),
          icon: Icons.filter_list_rounded,
          iconColor: _orange,
        ),
        for (final term in _terms)
          AppPickerOption(
            id: term,
            label: term.replaceAll('_', ' '),
            icon: Icons.event_rounded,
            iconColor: _orange,
          ),
      ],
    );
    if (!mounted || p == null) return;
    _disposeRows();
    setState(() {
      _termFilter = p.id == '__all__' ? null : p.id;
      _exam = null;
    });
  }

  Future<void> _downloadPdf() async {
    final csId = _csId;
    final examId = _examId;
    if (csId == null || examId == null) return;
    await downloadAndOpen(
      context,
      '/subjects/$csId/results/$examId/pdf',
      filename: 'results',
    );
  }

  int? get _csId => _classSubjectId(_subject);
  int? get _examId =>
      asInt(_exam?['exam_id'] ?? _exam?['examID'] ?? _exam?['id']);

  Future<void> _downloadExcelTemplate() async {
    final csId = _csId;
    final examId = _examId;
    if (csId == null || examId == null) return;
    await downloadAndOpen(
      context,
      '/subjects/$csId/results/$examId/template',
      filename: 'template',
    );
  }

  Future<void> _importExcel({required bool save}) async {
    final csId = _csId;
    final examId = _examId;
    final l = context.read<LocaleProvider>();
    if (csId == null || examId == null) return;

    final picker = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
      withData: false,
    );
    final file = picker != null && picker.files.isNotEmpty
        ? picker.files.first
        : null;
    if (file == null || file.path == null) return;
    if (!mounted) return;

    final api = context.read<TeacherApi>();
    try {
      final res = await api.upload(
        save ? '/results/upload-excel' : '/results/parse-excel',
        fields: {'class_subject_id': csId, 'exam_id': examId},
        files: [await http.MultipartFile.fromPath('file', file.path!)],
      );

      if (!mounted) return;
      if (!save) {
        final data = asMap(res['data'] ?? res);
        final rows = asMaps(
          data['rows'] ?? data['results'] ?? res['rows'] ?? res['results'],
        );
        showAppToast(
          context,
          rows.isEmpty
              ? resultMessage(res, l.t('Hakiki imekamilika', 'Preview ready'))
              : l.t(
                  'Safiri ${rows.length} zimepatikana',
                  '${rows.length} row(s) parsed',
                ),
          animate: false,
        );
        if (mounted) {
          await showItemDetail(
            context,
            title: l.t('Hakiki Excel', 'Preview Excel'),
            item: data.isEmpty ? res : data,
            style: const SectionStyle(
              icon: Icons.table_chart_rounded,
              color: AppColors.primary,
            ),
          );
        }
      } else {
        showAppToast(
          context,
          resultMessage(res, l.t('Alama zimepakiwa', 'Marks uploaded')),
          error: res['success'] == false,
        );
        if (_exam != null) await _selectExam(_exam!);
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

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    final csId = _classSubjectId(_subject);
    final examId = asInt(_exam?['exam_id'] ?? _exam?['examID'] ?? _exam?['id']);
    if (csId == null || examId == null) {
      showAppToast(
        context,
        l.t('Chagua somo na mtihani.', 'Select subject and exam.'),
        error: true,
      );
      return;
    }
    if (_isDuo && _papers.length > 1 && _paper == null) {
      showAppToast(
        context,
        l.t('Chagua paper.', 'Select a paper.'),
        error: true,
      );
      return;
    }

    final out = <Map<String, dynamic>>[];
    for (final r in _rows) {
      if (!r.canEnter || !r.hasResult) continue;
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
        'marks': v,
        'grade': r.grade,
        'remark': r.remark,
      });
    }
    if (out.isEmpty) {
      showAppToast(
        context,
        l.t('Ongeza angalau alama moja', 'Add at least one result'),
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
      final res = await context.read<TeacherApi>().saveSubjectResults(
        classSubjectId: csId,
        examId: examId,
        componentId: asInt(_paper?['componentID'] ?? _paper?['id']),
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

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final filtered = _filtered;

    final examLabel = _exam == null
        ? null
        : s(_exam!['exam_name'] ?? _exam!['name']);
    final paperLabel = _paper == null
        ? null
        : s(_paper!['paper_name'] ?? _paper!['name'] ?? _paper!['label']);

    Widget body;
    if (_loadingSubjects) {
      body = const SkeletonList();
    } else if (_error != null && _subjects.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _bootstrap,
      );
    } else if (_subjects.isEmpty) {
      body = AppEmptyState(title: l.t('Hakuna masomo', 'No subjects'));
    } else {
      body = Column(
        children: [
          if (_loadingHub || _loadingRows)
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.primary,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                if (_viewMode)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: AppSheetField(
                          label: l.t('Somo', 'Subject'),
                          value: _subject == null
                              ? null
                              : _subjectTitle(_subject!),
                          placeholder: l.t('Chagua somo', 'Select subject'),
                          onTap: _pickSubject,
                        ),
                      ),
                      if (_terms.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: AppSheetField(
                            label: l.t('Muhula', 'Term'),
                            value: _termFilter == null
                                ? l.t('Muhula wote', 'All terms')
                                : _termFilter!.replaceAll('_', ' '),
                            placeholder: l.t('Chagua muhula', 'Select term'),
                            onTap: _loadingHub ? null : _pickTerm,
                            enabled: !_loadingHub,
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  AppSheetField(
                    label: l.t('Somo', 'Subject'),
                    value: _subject == null ? null : _subjectTitle(_subject!),
                    placeholder: l.t('Chagua somo', 'Select subject'),
                    onTap: _pickSubject,
                  ),
                const SizedBox(height: 10),
                AppSheetField(
                  label: l.t('Mtihani', 'Exam'),
                  value: examLabel,
                  placeholder: l.t('Chagua mtihani', 'Select exam'),
                  onTap: _subject == null || _loadingHub ? null : _pickExam,
                  enabled: _subject != null && !_loadingHub,
                ),
                if (_isDuo && _papers.length > 1) ...[
                  const SizedBox(height: 10),
                  AppSheetField(
                    label: l.t('Paper', 'Paper'),
                    value: paperLabel,
                    placeholder: l.t('Chagua paper', 'Select paper'),
                    onTap: _exam == null ? null : _pickPaper,
                    enabled: _exam != null,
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
                        'Tafuta mwanafunzi\u2026',
                        'Search student\u2026',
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
                      fillColor: palette.chip,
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
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        color: AppColors.error,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _exam == null
                ? AppEmptyState(
                    title: l.t('Chagua mtihani', 'Select an exam'),
                    subtitle: l.t(
                      _viewMode
                          ? 'Baada ya kuchagua, matokeo yataonekana.'
                          : _editMode
                          ? 'Baada ya kuchagua, alama zilizopo zitapakia.'
                          : 'Baada ya kuchagua, wanafunzi watapakia.',
                      _viewMode
                          ? 'Results appear after you pick an exam.'
                          : _editMode
                          ? 'Existing marks load after you pick an exam.'
                          : 'Students load after you pick an exam.',
                    ),
                  )
                : _loadingRows
                ? const SkeletonList()
                : filtered.isEmpty
                ? AppEmptyState(
                    title: _rows.isEmpty
                        ? l.t('Hakuna wanafunzi', 'No students')
                        : l.t('Hakuna matokeo', 'No matches'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                    itemCount: filtered.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Text(
                          _readOnly
                              ? l.t(
                                  'Wanafunzi \u00B7 ${_rows.length}',
                                  'Students \u00B7 ${_rows.length}',
                                )
                              : l.t(
                                  'Wanafunzi \u00B7 $_enteredCount / ${_rows.length}',
                                  'Students \u00B7 $_enteredCount / ${_rows.length}',
                                ),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: palette.muted,
                          ),
                        );
                      }
                      final row = filtered[i - 1];
                      return _StudentResultCard(
                        row: row,
                        readOnly: _readOnly,
                        onMarksChanged: _readOnly
                            ? null
                            : (v) => _updateRowMarks(row, v),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: switch (widget.mode) {
        SubjectResultsMode.view => l.t('Angalia matokeo', 'View Results'),
        SubjectResultsMode.edit => l.t('Hariri matokeo', 'Edit Results'),
        SubjectResultsMode.add => l.t('Ongeza matokeo', 'Add Results'),
      },
      subtitle: () {
        final year = s(_hub?['header_academic_year_label']);
        if (_viewMode && year.isNotEmpty) {
          return l.t('Mwaka $year', 'Year $year');
        }
        if (_subject == null) return l.t('Masomo yangu', 'My subjects');
        return _subjectTitle(_subject!);
      }(),
      actions: [
        if (_subject != null && _exam != null) ...[
          if (_viewMode)
            IconButton(
              tooltip: l.t('PDF', 'PDF'),
              onPressed: _loadingRows ? null : _downloadPdf,
              icon: const Icon(
                Icons.picture_as_pdf_rounded,
                color: Colors.white,
              ),
            )
          else ...[
            IconButton(
              tooltip: l.t('Template', 'Template'),
              onPressed: _saving || _loadingRows
                  ? null
                  : _downloadExcelTemplate,
              icon: const Icon(Icons.download_rounded, color: Colors.white),
            ),
            IconButton(
              tooltip: l.t('Ingiza Excel', 'Import Excel'),
              onPressed: _saving || _loadingRows
                  ? null
                  : () => _importExcel(save: true),
              icon: const Icon(Icons.upload_file_rounded, color: Colors.white),
            ),
          ],
        ],
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _rows.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      bottomBar: _readOnly || _exam == null || _rows.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: palette.card,
                  border: Border(top: BorderSide(color: palette.border)),
                ),
                child: SizedBox(
                  height: 52,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving || _loadingRows || _enteredCount == 0
                        ? null
                        : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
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
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ),
            ),
      body: body,
    );
  }
}

class _StudentResultCard extends StatelessWidget {
  final _MarkRow row;
  final bool readOnly;
  final ValueChanged<String>? onMarksChanged;

  const _StudentResultCard({
    required this.row,
    this.readOnly = false,
    this.onMarksChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final editable = !readOnly && row.canEnter;
    final grade = row.grade.trim();
    final hasGrade = grade.isNotEmpty;
    final statusColor = hasGrade
        ? _gradeColor(grade)
        : (row.remark.isNotEmpty ? _remarkColor(row.remark) : null);
    final cardBg = statusColor?.withValues(alpha: 0.12) ?? palette.card;
    final cardBorder = statusColor?.withValues(alpha: 0.45) ?? palette.border;
    final marksText = _formatMarks(row.marks);
    final gradeStatus = row.gradeStatus;

    return Opacity(
      opacity: editable || readOnly ? 1 : 0.55,
      child: Material(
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _ResultAvatar(
                name: row.name,
                photoUrl: row.photoUrl,
                accent: statusColor,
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
                    if (row.indexNo.isNotEmpty || (!readOnly && !editable)) ...[
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (row.indexNo.isNotEmpty) row.indexNo,
                          if (!readOnly && !editable) 'Inactive',
                        ].join(' \u00B7 '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: editable || readOnly ? palette.muted : _muted,
                        ),
                      ),
                    ],
                    if (gradeStatus.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        gradeStatus,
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
              if (readOnly)
                Container(
                  constraints: const BoxConstraints(minWidth: 56),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.card.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          statusColor?.withValues(alpha: 0.4) ?? palette.border,
                    ),
                  ),
                  child: Text(
                    marksText.isEmpty ? '—' : marksText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: palette.text,
                    ),
                  ),
                )
              else
                SizedBox(
                  width: 72,
                  child: TextField(
                    controller: row.marksCtrl,
                    enabled: editable,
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
                              statusColor?.withValues(alpha: 0.4) ??
                              palette.border,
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
      ),
    );
  }
}

class _ResultAvatar extends StatelessWidget {
  final String name;
  final String photoUrl;
  final Color? accent;

  const _ResultAvatar({
    required this.name,
    required this.photoUrl,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = accent?.withValues(alpha: 0.18) ?? palette.chip;
    final fg = accent ?? AppColors.primary;
    final fallback = Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: accent == null
            ? null
            : Border.all(color: accent!.withValues(alpha: 0.35)),
      ),
      child: Text(
        _initialOf(name),
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
    if (!photoUrl.startsWith('http')) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        photoUrl,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
