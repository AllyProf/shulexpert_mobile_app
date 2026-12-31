import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_form_fields.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/country_dial_codes.dart';
import '../../../core/widgets/school_logo_avatar.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart' show humanize, openDownloadedBytes;

const _green = Color(0xFF2E7D32);

Map<String, dynamic> _asMap(dynamic v) {
  if (v is Map) return v.cast<String, dynamic>();
  return const {};
}

List<Map<String, dynamic>> _asList(dynamic v) {
  if (v is! List) return const [];
  return [
    for (final e in v)
      if (e is Map) e.cast<String, dynamic>(),
  ];
}

String _val(dynamic v) {
  if (v == null) return '';
  if (v is bool) return v ? 'Yes' : 'No';
  if (v is Map) {
    return s(
      v['full_name'] ??
          v['label'] ??
          v['name'] ??
          v['display_name'] ??
          v['title'] ??
          v['year_name'] ??
          v['class_name'],
    );
  }
  return s(v);
}

bool _truthy(dynamic v) {
  if (v == true || v == 1 || v == '1') return true;
  final t = '$v'.trim().toLowerCase();
  return t == 'true' || t == 'yes' || t == 'on';
}

int? _intOf(dynamic v) {
  if (v is int) return v;
  return int.tryParse('$v');
}

Widget _avatar(
  BuildContext context,
  String name,
  String? photo, {
  double size = 64,
}) {
  final palette = context.palette;
  final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
  return SchoolLogoAvatar(
    logoUrl: (photo ?? '').startsWith('http') ? photo : null,
    size: size,
    background: palette.chip,
    fallback: Text(
      initial,
      style: TextStyle(
        fontFamily: 'Century Gothic',
        fontWeight: FontWeight.w800,
        color: AppColors.primary,
        fontSize: size * 0.34,
      ),
    ),
  );
}

/// Compact two-column table row (label | value).
Widget _tableRow(
  BuildContext context,
  String label,
  String value, {
  bool last = false,
}) {
  if (value.isEmpty) return const SizedBox.shrink();
  final palette = context.palette;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      border: last ? null : Border(bottom: BorderSide(color: palette.border)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: palette.muted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: palette.text,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _tableCard(
  BuildContext context, {
  required String title,
  required List<(String, String)> rows,
  Widget? trailing,
}) {
  final visible = [
    for (final r in rows)
      if (r.$2.isNotEmpty) r,
  ];
  if (visible.isEmpty && trailing == null) return const SizedBox.shrink();
  final palette = context.palette;
  return Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: palette.card,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: palette.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: palette.text,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
        Divider(height: 1, color: palette.border),
        for (var i = 0; i < visible.length; i++)
          _tableRow(
            context,
            visible[i].$1,
            visible[i].$2,
            last: i == visible.length - 1,
          ),
      ],
    ),
  );
}

Widget _sectionLabel(BuildContext context, String title) {
  final palette = context.palette;
  return Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 12),
    child: Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
            color: palette.text,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: palette.border)),
      ],
    ),
  );
}

// ---- View Student Details -------------------------------------------------

class TeacherMyClassStudentDetailScreen extends StatefulWidget {
  final int studentId;
  final Map<String, dynamic> preview;

  const TeacherMyClassStudentDetailScreen({
    super.key,
    required this.studentId,
    this.preview = const {},
  });

  @override
  State<TeacherMyClassStudentDetailScreen> createState() =>
      _TeacherMyClassStudentDetailScreenState();
}

class _TeacherMyClassStudentDetailScreenState
    extends State<TeacherMyClassStudentDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _student = const {};
  Map<String, dynamic> _health = const {};
  List<Map<String, dynamic>> _sections = const [];

  // Academic hub
  List<Map<String, dynamic>> _years = const [];
  int? _yearId;
  String _yearLabel = '';
  String _yearStatus = '';
  String? _openWidget; // class | results | attendance | payments | debts
  bool _academicBusy = false;

  List<Map<String, dynamic>> _classes = const [];
  List<Map<String, dynamic>> _streams = const [];
  int? _classId;
  Map<String, dynamic>? _attendance;
  Map<String, dynamic>? _payments;
  Map<String, dynamic>? _debts;

  List<Map<String, dynamic>> _terms = const [];
  String? _termKey;
  String _termLabel = '';
  List<Map<String, dynamic>> _exams = const [];
  int? _examId;
  String _examLabel = '';
  Map<String, dynamic>? _examResults;
  Map<String, dynamic>? _termReport;

  @override
  void initState() {
    super.initState();
    _student = Map<String, dynamic>.from(widget.preview);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().myClassStudentDetail(
        widget.studentId,
      );
      if (!mounted) return;
      final data = _asMap(res['data'] ?? res);
      final student = _asMap(data['student']);
      final academic = _asMap(data['academic']);
      var years = _asList(academic['years']);
      var selected = _intOf(academic['selected_academic_year_id']);

      // Prefer dedicated academic hub when embedded years are empty.
      if (years.isEmpty) {
        try {
          final hub = await context.read<TeacherApi>().myClassStudentAcademic(
            widget.studentId,
          );
          if (!mounted) return;
          final hubData = _asMap(hub['data'] ?? hub);
          final hubAcad = _asMap(hubData['academic'] ?? hubData);
          years = _asList(hubAcad['years']);
          selected ??= _intOf(hubAcad['selected_academic_year_id']);
        } catch (_) {}
      }

      int? yearId = selected;
      String yearLabel = '';
      String yearStatus = '';
      for (final y in years) {
        final id = _intOf(
          y['academic_year_id'] ??
              y['academic_yearID'] ??
              y['id'] ??
              y['year_id'],
        );
        final active =
            y['is_active'] == true ||
            y['active'] == true ||
            y['selected'] == true ||
            (selected != null && id == selected);
        if (active || yearId == null) {
          yearId = id;
          yearLabel = s(y['year_name'] ?? y['label'] ?? y['year'] ?? id);
          yearStatus = s(y['status'] ?? y['year_status']);
          if (active) break;
        }
      }

      setState(() {
        _loading = false;
        _student = student.isNotEmpty ? student : _student;
        _health = _asMap(data['health']);
        _sections = _asList(data['sections']);
        _years = years;
        _yearId = yearId;
        _yearLabel = yearLabel;
        _yearStatus = yearStatus;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _pickYear() async {
    if (_years.isEmpty) return;
    final l = context.read<LocaleProvider>();
    final pick = await pickFromSheet(
      context: context,
      title: l.t('Mwaka wa masomo', 'Academic year'),
      options: [
        for (final y in _years)
          AppPickerOption(
            id: '${y['academic_year_id'] ?? y['academic_yearID'] ?? y['id']}',
            label: [
              s(y['year_name'] ?? y['label'] ?? y['year']),
              if (s(y['status']).isNotEmpty) s(y['status']),
            ].where((e) => e.isNotEmpty).join(' · '),
            icon: Icons.calendar_month_rounded,
          ),
      ],
    );
    if (pick == null || !mounted) return;
    final id = int.tryParse(pick.id);
    if (id == null) return;
    String status = '';
    for (final y in _years) {
      final yid = _intOf(
        y['academic_year_id'] ?? y['academic_yearID'] ?? y['id'],
      );
      if (yid == id) {
        status = s(y['status'] ?? y['year_status']);
        break;
      }
    }
    setState(() {
      _yearId = id;
      _yearLabel = pick.label.split(' · ').first;
      _yearStatus = status;
      _openWidget = null;
      _classes = const [];
      _streams = const [];
      _classId = null;
      _attendance = null;
      _payments = null;
      _debts = null;
      _terms = const [];
      _termKey = null;
      _termLabel = '';
      _exams = const [];
      _examId = null;
      _examLabel = '';
      _examResults = null;
      _termReport = null;
    });
  }

  Future<void> _openAcademicWidget(String key) async {
    if (_yearId == null) return;
    final opening = _openWidget == key ? null : key;
    setState(() {
      _openWidget = opening;
      if (opening == null) return;
      _academicBusy = true;
    });
    if (opening == null) return;

    final api = context.read<TeacherApi>();
    final q = <String, Object?>{
      'academic_year_id': _yearId,
      'academic_yearID': _yearId,
      if (_yearStatus.isNotEmpty) 'year_status': _yearStatus,
    };

    try {
      switch (opening) {
        case 'class':
          final res = await api.myClassStudentAcademic(
            widget.studentId,
            path: 'class',
            query: q,
          );
          if (!mounted) return;
          final data = _asMap(res['data'] ?? res);
          setState(() {
            _classes = _asList(data['classes'] ?? res['classes']);
            _streams = const [];
            _classId = null;
            _academicBusy = false;
          });
          break;
        case 'attendance':
          final res = await api.myClassStudentAcademic(
            widget.studentId,
            path: 'attendance',
            query: q,
          );
          if (!mounted) return;
          setState(() {
            _attendance = _asMap(res['data'] ?? res);
            _academicBusy = false;
          });
          break;
        case 'payments':
          final res = await api.myClassStudentAcademic(
            widget.studentId,
            path: 'payments',
            query: q,
          );
          if (!mounted) return;
          setState(() {
            _payments = _asMap(res['data'] ?? res);
            _academicBusy = false;
          });
          break;
        case 'debts':
        case 'debits':
          final res = await api.myClassStudentAcademic(
            widget.studentId,
            path: 'debts',
            query: q,
          );
          if (!mounted) return;
          setState(() {
            _debts = _asMap(res['data'] ?? res);
            _academicBusy = false;
          });
          break;
        case 'results':
          final res = await api.myClassStudentAcademic(
            widget.studentId,
            path: 'terms',
            query: q,
          );
          if (!mounted) return;
          final data = _asMap(res['data'] ?? res);
          setState(() {
            _terms = _asList(data['terms'] ?? res['terms'] ?? data);
            _termKey = null;
            _termLabel = '';
            _exams = const [];
            _examId = null;
            _examLabel = '';
            _examResults = null;
            _termReport = null;
            _academicBusy = false;
          });
          break;
        default:
          setState(() => _academicBusy = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicBusy = false);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _loadStreams(int classId) async {
    if (_yearId == null) return;
    setState(() {
      _classId = classId;
      _academicBusy = true;
      _streams = const [];
    });
    try {
      final res = await context.read<TeacherApi>().myClassStudentAcademic(
        widget.studentId,
        path: 'subclasses',
        query: {'academic_year_id': _yearId, 'class_id': classId},
      );
      if (!mounted) return;
      final data = _asMap(res['data'] ?? res);
      setState(() {
        _streams = _asList(
          data['subclasses'] ?? data['streams'] ?? res['subclasses'],
        );
        _academicBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicBusy = false);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _pickTerm() async {
    if (_terms.isEmpty || _yearId == null) return;
    final l = context.read<LocaleProvider>();
    final pick = await pickFromSheet(
      context: context,
      title: l.t('Muhula', 'Term'),
      options: [
        for (final t in _terms)
          AppPickerOption(
            id: s(
              t['term'] ??
                  t['term_key'] ??
                  t['term_id'] ??
                  t['id'] ??
                  t['name'],
            ),
            label: s(t['label'] ?? t['name'] ?? t['term']),
            icon: Icons.event_note_rounded,
          ),
      ],
    );
    if (pick == null || !mounted) return;
    setState(() {
      _termKey = pick.id;
      _termLabel = pick.label;
      _academicBusy = true;
      _exams = const [];
      _examId = null;
      _examLabel = '';
      _examResults = null;
      _termReport = null;
    });
    final api = context.read<TeacherApi>();
    try {
      final examsRes = await api.myClassStudentAcademic(
        widget.studentId,
        path: 'exams',
        query: {
          'academic_year_id': _yearId,
          'term': pick.id,
          'term_id': pick.id,
        },
      );
      final reportRes = await api.myClassStudentAcademic(
        widget.studentId,
        path: 'term-report',
        query: {
          'academic_year_id': _yearId,
          'term': pick.id,
          'term_id': pick.id,
        },
      );
      if (!mounted) return;
      final examsData = _asMap(examsRes['data'] ?? examsRes);
      setState(() {
        _exams = _asList(examsData['exams'] ?? examsRes['exams'] ?? examsData);
        _termReport = _asMap(reportRes['data'] ?? reportRes);
        _academicBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicBusy = false);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _pickExam() async {
    if (_exams.isEmpty || _yearId == null || _termKey == null) return;
    final l = context.read<LocaleProvider>();
    final pick = await pickFromSheet(
      context: context,
      title: l.t('Mtihani', 'Exam'),
      options: [
        for (final e in _exams)
          AppPickerOption(
            id: '${e['exam_id'] ?? e['examID'] ?? e['id']}',
            label: s(e['label'] ?? e['name'] ?? e['exam_name']),
            icon: Icons.assessment_rounded,
          ),
      ],
    );
    if (pick == null || !mounted) return;
    final id = int.tryParse(pick.id);
    if (id == null) return;
    setState(() {
      _examId = id;
      _examLabel = pick.label;
      _academicBusy = true;
    });
    try {
      final res = await context.read<TeacherApi>().myClassStudentAcademic(
        widget.studentId,
        path: 'exam-results',
        query: {'academic_year_id': _yearId, 'exam_id': id, 'term': _termKey},
      );
      if (!mounted) return;
      setState(() {
        _examResults = _asMap(res['data'] ?? res);
        _academicBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicBusy = false);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _downloadAcademic(String path, String filename) async {
    if (_yearId == null) return;
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Inapakua…', 'Downloading…'), animate: false);
    try {
      final res = await context
          .read<TeacherApi>()
          .myClassStudentAcademicDownload(
            widget.studentId,
            path,
            query: {
              'academic_year_id': _yearId,
              if (_termKey != null) 'term': _termKey,
              if (_examId != null) 'exam_id': _examId,
            },
          );
      if (!mounted) return;
      await openDownloadedBytes(context, res: res, filename: filename);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  List<(String, String)> _mapRows(
    Map<String, dynamic>? data, {
    List<String> prefer = const [],
    Set<String> skip = const {
      'success',
      'endpoints',
      'widgets',
      'title',
      'widget',
    },
  }) {
    if (data == null || data.isEmpty) return const [];
    final keys = <String>[
      ...prefer.where(data.containsKey),
      for (final k in data.keys)
        if (!prefer.contains(k) &&
            !skip.contains(k) &&
            data[k] is! List &&
            data[k] is! Map)
          k,
    ];
    return [
      for (final k in keys.take(14))
        if (_val(data[k]).isNotEmpty) (humanize(k), _val(data[k])),
    ];
  }

  List<(String, String)> _listTableRows(
    List<Map<String, dynamic>> items, {
    required List<String> cols,
  }) {
    final out = <(String, String)>[];
    for (var i = 0; i < items.length; i++) {
      final m = items[i];
      final parts = [
        for (final c in cols)
          if (_val(m[c]).isNotEmpty) _val(m[c]),
      ];
      if (parts.isEmpty) continue;
      out.add(('${i + 1}', parts.join(' · ')));
    }
    return out;
  }

  bool _widgetLoading(String key) {
    if (!_academicBusy || _openWidget != key) return false;
    return switch (key) {
      'class' => _classes.isEmpty,
      'attendance' => _attendance == null,
      'payments' => _payments == null,
      'debts' || 'debits' => _debts == null,
      'results' => _terms.isEmpty && _examResults == null,
      _ => false,
    };
  }

  Widget _widgetIcon(IconData icon, Color color) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, color: color, size: 19),
    );
  }

  Widget _kvList(List<(String, String)> rows, {Widget? trailing}) {
    final visible = [
      for (final r in rows)
        if (r.$2.isNotEmpty) r,
    ];
    if (visible.isEmpty && trailing == null) {
      return const SizedBox.shrink();
    }
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.chip,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
              child: Align(alignment: Alignment.centerRight, child: trailing),
            ),
          for (var i = 0; i < visible.length; i++)
            _tableRow(
              context,
              visible[i].$1,
              visible[i].$2,
              last: i == visible.length - 1,
            ),
        ],
      ),
    );
  }

  Widget _groupedWidget({
    required String key,
    required String label,
    required IconData icon,
    required Color color,
    required Widget child,
    bool last = false,
  }) {
    final open = _openWidget == key;
    final palette = context.palette;
    final enabled = _yearId != null;
    final loading = _widgetLoading(key);
    final l = context.watch<LocaleProvider>();
    return Column(
      children: [
        ListTile(
          enabled: enabled,
          onTap: enabled ? () => _openAcademicWidget(key) : null,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          minVerticalPadding: 10,
          leading: _widgetIcon(icon, enabled ? color : palette.muted),
          title: Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: enabled ? palette.text : palette.muted,
            ),
          ),
          trailing: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  open
                      ? Icons.expand_less_rounded
                      : Icons.chevron_right_rounded,
                  color: palette.muted,
                ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: loading
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      l.t('Inapakia…', 'Loading…'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        color: palette.muted,
                      ),
                    ),
                  )
                : child,
          ),
        if (!last)
          Divider(height: 1, indent: 60, endIndent: 12, color: palette.border),
      ],
    );
  }

  Widget _particulars() {
    final l = context.watch<LocaleProvider>();
    final name = _val(_student['full_name']);
    final photo = s(_student['photo_url'] ?? _student['photo']);
    final healthAlert = _health['has_alert'] == true;
    final conditions = _asList(_health['conditions']);
    final healthLabel = s(
      _health['label'] ??
          (healthAlert
              ? l.t('Tahadhari ya afya', 'Health alert')
              : l.t('Afya nzuri', 'Good health')),
    );
    final parent = _asMap(_student['parent']);
    final classInfo = _student['class'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.palette.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.palette.border),
          ),
          child: Row(
            children: [
              _avatar(context, name, photo, size: 72),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? '—' : name,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (_val(_student['admission_number']).isNotEmpty)
                          _val(_student['admission_number']),
                        if (_val(_student['gender']).isNotEmpty)
                          _val(_student['gender']),
                        if (_val(
                          _student['status'] ?? _student['enrollment_status'],
                        ).isNotEmpty)
                          _val(
                            _student['status'] ?? _student['enrollment_status'],
                          ),
                      ].join(' · '),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        color: context.palette.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: (healthAlert ? AppColors.error : _green).withValues(
              alpha: 0.1,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (healthAlert ? AppColors.error : _green).withValues(
                alpha: 0.25,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    healthAlert
                        ? Icons.warning_amber_rounded
                        : Icons.favorite_rounded,
                    color: healthAlert ? AppColors.error : _green,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      healthLabel,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        color: healthAlert ? AppColors.error : _green,
                      ),
                    ),
                  ),
                ],
              ),
              if (conditions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in conditions)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: context.palette.border),
                        ),
                        child: Text(
                          _val(c['label'] ?? c['name'] ?? c),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (_sections.isNotEmpty)
          for (final sec in _sections)
            _tableCard(
              context,
              title: s(sec['label'] ?? sec['title'] ?? sec['key']),
              rows: [
                for (final f in _asList(sec['fields']))
                  (
                    s(f['label'] ?? f['title'] ?? humanize(s(f['key']))),
                    _val(
                      f.containsKey('value')
                          ? f['value']
                          : _student[s(f['key'] ?? f['name'])],
                    ),
                  ),
              ],
            )
        else ...[
          _tableCard(
            context,
            title: l.t('Taarifa za msingi', 'Basic information'),
            rows: [
              (l.t('Jina', 'Full name'), _val(_student['full_name'])),
              (l.t('Usajili', 'Admission'), _val(_student['admission_number'])),
              (l.t('Jinsia', 'Gender'), _val(_student['gender'])),
              (
                l.t('Hali', 'Status'),
                _val(_student['status'] ?? _student['enrollment_status']),
              ),
              (
                l.t('Tarehe ya kuzaliwa', 'Date of birth'),
                _val(_student['date_of_birth']),
              ),
              (
                l.t('Tarehe ya kujiunga', 'Admission date'),
                _val(_student['admission_date']),
              ),
              (
                l.t('Darasa', 'Class'),
                _val(
                  classInfo is Map
                      ? classInfo
                      : _student['subclass_display'] ?? classInfo,
                ),
              ),
              (l.t('Anwani', 'Address'), _val(_student['address'])),
            ],
          ),
          _tableCard(
            context,
            title: l.t('Utambulisho', 'Identity'),
            rows: [
              (
                l.t('Cheti cha kuzaliwa', 'Birth certificate'),
                _val(_student['birth_certificate_number']),
              ),
              (l.t('Dini', 'Religion'), _val(_student['religion'])),
              (l.t('Uraia', 'Nationality'), _val(_student['nationality'])),
              (
                l.t('Chanjo', 'Immunization'),
                _val(_student['immunization_details']),
              ),
              (
                l.t('Alama ya kidole', 'Fingerprint'),
                _val(_student['fingerprint_id']),
              ),
            ],
          ),
          _tableCard(
            context,
            title: l.t('Afya', 'Health'),
            rows: [
              (
                l.t('Hali ya afya', 'General health'),
                _val(_student['general_health_condition']),
              ),
              (
                l.t('Ulemavu', 'Disability'),
                _truthy(_student['has_disability']) ||
                        _truthy(_student['is_disabled'])
                    ? (_val(_student['disability_details']).isEmpty
                          ? 'Yes'
                          : _val(_student['disability_details']))
                    : 'No',
              ),
              (
                l.t('Ugonjwa sugu', 'Chronic illness'),
                _truthy(_student['has_chronic_illness'])
                    ? (_val(_student['chronic_illness_details']).isEmpty
                          ? 'Yes'
                          : _val(_student['chronic_illness_details']))
                    : 'No',
              ),
              (
                l.t('Kifafa', 'Epilepsy'),
                _truthy(_student['has_epilepsy']) ? 'Yes' : 'No',
              ),
              (
                l.t('Mzio', 'Allergies'),
                _truthy(_student['has_allergies'])
                    ? (_val(_student['allergies_details']).isEmpty
                          ? 'Yes'
                          : _val(_student['allergies_details']))
                    : 'No',
              ),
            ],
          ),
          _tableCard(
            context,
            title: l.t('Mzazi / Mlezi', 'Parent / Guardian'),
            rows: [
              (
                l.t('Jina', 'Name'),
                _val(parent['full_name'] ?? _student['parent_name']),
              ),
              (l.t('Simu', 'Phone'), _val(parent['phone'])),
              (l.t('Barua pepe', 'Email'), _val(parent['email'])),
              (l.t('Kazi', 'Occupation'), _val(parent['occupation'])),
              (l.t('Uhusiano', 'Relationship'), _val(parent['relationship'])),
            ],
          ),
          _tableCard(
            context,
            title: l.t('Dharura', 'Emergency contact'),
            rows: [
              (l.t('Jina', 'Name'), _val(_student['emergency_contact_name'])),
              (
                l.t('Uhusiano', 'Relationship'),
                _val(_student['emergency_contact_relationship']),
              ),
              (l.t('Simu', 'Phone'), _val(_student['emergency_contact_phone'])),
            ],
          ),
          _tableCard(
            context,
            title: l.t('Ofisi / Ufadhili', 'Official / sponsorship'),
            rows: [
              (
                l.t('Afisa', 'Registering officer'),
                _val(_student['registering_officer_name']),
              ),
              (
                l.t('Cheo', 'Title'),
                _val(_student['registering_officer_title']),
              ),
              (
                l.t('Tarehe ya tamko', 'Declaration date'),
                _val(_student['declaration_date']),
              ),
              (
                l.t('Mfadhili', 'Sponsor'),
                _val(
                  _student['sponsor'] ??
                      _student['sponsor_name'] ??
                      _student['sponsor_id'],
                ),
              ),
              (
                l.t('Asilimia', 'Sponsorship %'),
                _val(_student['sponsorship_percentage']),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _academic() {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final yearValue = _yearLabel.isEmpty
        ? null
        : [_yearLabel, if (_yearStatus.isNotEmpty) _yearStatus].join(' · ');

    Widget classChild() {
      if (_classes.isEmpty) {
        return Text(
          l.t('Hakuna darasa', 'No class data'),
          style: TextStyle(fontFamily: 'Century Gothic', color: palette.muted),
        );
      }
      return Material(
        color: palette.chip,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < _classes.length; i++) ...[
              if (i > 0) Divider(height: 1, color: palette.border),
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                onTap: () {
                  final id = _intOf(
                    _classes[i]['class_id'] ?? _classes[i]['id'],
                  );
                  if (id != null) _loadStreams(id);
                },
                title: Text(
                  s(_classes[i]['class_name'] ?? _classes[i]['name']),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  _classId ==
                              _intOf(
                                _classes[i]['class_id'] ?? _classes[i]['id'],
                              ) &&
                          _streams.isNotEmpty
                      ? _streams
                            .map((e) => s(e['subclass_name'] ?? e['name']))
                            .where((e) => e.isNotEmpty)
                            .join(' · ')
                      : l.t('Gusa kuona mito', 'Tap for streams'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    color: palette.muted,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: palette.muted,
                ),
              ),
            ],
          ],
        ),
      );
    }

    Widget resultsChild() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSheetField(
            label: l.t('Muhula', 'Term'),
            value: _termLabel.isEmpty ? null : _termLabel,
            placeholder: l.t('Chagua muhula', 'Choose term'),
            onTap: _terms.isEmpty ? null : _pickTerm,
            enabled: _terms.isNotEmpty,
          ),
          const SizedBox(height: 10),
          AppSheetField(
            label: l.t('Mtihani', 'Exam'),
            value: _examLabel.isEmpty ? null : _examLabel,
            placeholder: l.t('Chagua mtihani', 'Choose exam'),
            onTap: _exams.isEmpty ? null : _pickExam,
            enabled: _exams.isNotEmpty,
          ),
          if (_examResults != null) ...[
            const SizedBox(height: 10),
            _kvList(
              [
                ..._mapRows(
                  _examResults,
                  prefer: const [
                    'average',
                    'division',
                    'position',
                    'total_marks',
                  ],
                ),
                ..._listTableRows(
                  _asList(_examResults?['subjects'] ?? _examResults?['marks']),
                  cols: const ['subject_name', 'subject', 'marks', 'grade'],
                ),
              ],
              trailing: IconButton(
                tooltip: 'PDF',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    _downloadAcademic('results-pdf', 'results.pdf'),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
              ),
            ),
          ],
          if (_termReport != null) ...[
            const SizedBox(height: 10),
            _kvList(_mapRows(_termReport)),
          ],
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        AppSheetField(
          label: l.t('Mwaka wa masomo', 'Academic year'),
          value: yearValue,
          placeholder: l.t('Chagua mwaka', 'Choose year'),
          onTap: _years.isEmpty ? null : _pickYear,
          enabled: _years.isNotEmpty,
        ),
        if (_yearId == null) ...[
          const SizedBox(height: 14),
          Text(
            l.t(
              'Chagua mwaka ili kuona darasa, matokeo na malipo.',
              'Choose a year to view class, results and payments.',
            ),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              color: palette.muted,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          l.t('Maelezo', 'Details').toUpperCase(),
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w700,
            fontSize: 12,
            letterSpacing: 0.4,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: palette.card,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _groupedWidget(
                key: 'class',
                label: l.t('Darasa', 'Class'),
                icon: Icons.class_rounded,
                color: const Color(0xFF1565C0),
                child: classChild(),
              ),
              _groupedWidget(
                key: 'results',
                label: l.t('Matokeo', 'Results'),
                icon: Icons.assessment_rounded,
                color: const Color(0xFFEF6C00),
                child: resultsChild(),
              ),
              _groupedWidget(
                key: 'attendance',
                label: l.t('Mahudhurio', 'Attendance'),
                icon: Icons.fact_check_rounded,
                color: _green,
                child: _kvList(
                  _mapRows(
                    _attendance,
                    prefer: const [
                      'present',
                      'absent',
                      'late',
                      'percentage',
                      'total_days',
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _downloadAcademic(
                          'attendance-pdf',
                          'attendance.pdf',
                        ),
                        icon: const Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 20,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _downloadAcademic(
                          'attendance-excel',
                          'attendance.csv',
                        ),
                        icon: const Icon(Icons.table_view_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
              _groupedWidget(
                key: 'payments',
                label: l.t('Malipo', 'Payments'),
                icon: Icons.payments_rounded,
                color: const Color(0xFF6A1B9A),
                child: _kvList([
                  ..._mapRows(
                    _payments,
                    prefer: const [
                      'paid',
                      'balance',
                      'total',
                      'amount_paid',
                      'amount_due',
                    ],
                  ),
                  ..._listTableRows(
                    _asList(_payments?['payments'] ?? _payments?['items']),
                    cols: const ['fee_name', 'amount', 'date', 'status'],
                  ),
                ]),
              ),
              _groupedWidget(
                key: 'debts',
                label: l.t('Madeni', 'Debts'),
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.error,
                last: true,
                child: _kvList([
                  ..._mapRows(
                    _debts,
                    prefer: const ['total_debt', 'balance', 'amount', 'status'],
                  ),
                  ..._listTableRows(
                    _asList(_debts?['debts'] ?? _debts?['items']),
                    cols: const ['fee_name', 'amount', 'balance', 'status'],
                  ),
                ]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = _val(_student['full_name']).isEmpty
        ? l.t('Mwanafunzi', 'Student')
        : _val(_student['full_name']);

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _student.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = ColoredBox(
        color: palette.card,
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor: palette.muted,
              indicatorColor: AppColors.primary,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
              ),
              tabs: [
                Tab(text: l.t('Taarifa', 'Particulars')),
                Tab(text: l.t('Kielimu', 'Academic')),
              ],
            ),
            Divider(height: 1, color: palette.border),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  RefreshIndicator(onRefresh: _load, child: _particulars()),
                  RefreshIndicator(onRefresh: _load, child: _academic()),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: title,
      subtitle: _val(_student['admission_number']).isEmpty
          ? l.t('Maelezo ya mwanafunzi', 'Student details')
          : _val(_student['admission_number']),
      body: body,
    );
  }
}

// ---- Edit Student ---------------------------------------------------------

class TeacherMyClassStudentEditScreen extends StatefulWidget {
  final int studentId;

  const TeacherMyClassStudentEditScreen({super.key, required this.studentId});

  @override
  State<TeacherMyClassStudentEditScreen> createState() =>
      _TeacherMyClassStudentEditScreenState();
}

class _TeacherMyClassStudentEditScreenState
    extends State<TeacherMyClassStudentEditScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic> _student = const {};
  List<Map<String, dynamic>> _sections = const [];
  List<Map<String, dynamic>> _parents = const [];
  List<Map<String, dynamic>> _sponsors = const [];
  final Map<String, TextEditingController> _text = {};
  final Map<String, String> _choices = {};
  final Map<String, bool> _checks = {};
  late final TextEditingController _phoneLocalCtrl = TextEditingController();
  DialCountry _phoneCountry = kDefaultDialCountry;
  String? _photoPath;
  String _photoUrl = '';

  static const _checkboxKeys = {
    'has_disability',
    'has_chronic_illness',
    'is_disabled',
    'has_epilepsy',
    'has_allergies',
  };

  static const _pairGroups = <List<String>>[
    ['date_of_birth', 'admission_date'],
    ['first_name', 'middle_name'],
    ['religion', 'nationality'],
    ['emergency_contact_name', 'emergency_contact_relationship'],
    ['registering_officer_name', 'registering_officer_title'],
    ['sponsor_id', 'sponsorship_percentage'],
    ['has_disability', 'has_chronic_illness'],
    ['is_disabled', 'has_epilepsy'],
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    _phoneLocalCtrl.dispose();
    super.dispose();
  }

  void _setEmergencyPhone(String raw) {
    var digits = raw.trim().replaceAll(RegExp(r'\D'), '');
    DialCountry country = kDefaultDialCountry;
    for (final c in kDialCountries) {
      if (digits.startsWith(c.dialCode) && digits.length > c.dialCode.length) {
        country = c;
        digits = digits.substring(c.dialCode.length);
        break;
      }
    }
    if (digits.startsWith('0') && digits.length > 1) {
      digits = digits.substring(1);
    }
    _phoneCountry = country;
    _phoneLocalCtrl.text = digits;
  }

  String _emergencyPhoneValue() {
    final local = _phoneLocalCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (local.isEmpty) return _phoneCountry.dialCode;
    return '${_phoneCountry.dialCode}$local';
  }

  String _fieldKey(Map<String, dynamic> f) =>
      s(f['key'] ?? f['name'] ?? f['id']);

  String _fieldLabel(Map<String, dynamic> f) {
    final key = _fieldKey(f);
    final raw = s(f['label'] ?? f['title']);
    if (raw.isNotEmpty) return raw;
    const nicer = {
      'date_of_birth': 'Date of birth',
      'admission_date': 'Admission date',
      'has_disability': 'Disability',
      'has_chronic_illness': 'Chronic illness',
      'is_disabled': 'Disabled',
      'has_epilepsy': 'Epilepsy',
      'has_allergies': 'Allergies',
      'parentID': 'Parent',
      'sponsor_id': 'Sponsor',
      'admission_number': 'Admission no.',
      'first_name': 'First name',
      'middle_name': 'Middle name',
      'last_name': 'Last name',
    };
    return nicer[key] ?? humanize(key);
  }

  String _fieldType(Map<String, dynamic> f) {
    final t = s(f['type'] ?? f['input_type'] ?? f['field_type']).toLowerCase();
    if (t.isNotEmpty) return t;
    final key = _fieldKey(f);
    if (_checkboxKeys.contains(key)) return 'checkbox';
    if (key == 'gender' || key == 'parentID' || key == 'sponsor_id') {
      return 'select';
    }
    if (key.contains('date')) return 'date';
    if (key == 'photo' || key == 'photo_url') return 'file';
    if (key.contains('details') || key == 'address') return 'textarea';
    return 'text';
  }

  void _seedFromStudent(Map<String, dynamic> student) {
    for (final c in _text.values) {
      c.dispose();
    }
    _text.clear();
    _choices.clear();
    _checks.clear();
    _photoUrl = s(student['photo_url'] ?? student['photo']);

    void seedKey(String key, dynamic raw) {
      if (key.isEmpty || key == 'studentID' || key == 'photo_url') return;
      if (_checkboxKeys.contains(key) || raw is bool) {
        _checks[key] = _truthy(raw);
        return;
      }
      if (key == 'parentID' ||
          key == 'sponsor_id' ||
          key == 'gender' ||
          key == 'status' ||
          key.contains('date')) {
        _choices[key] = s(raw);
        return;
      }
      _text[key] = TextEditingController(text: s(raw));
    }

    for (final e in student.entries) {
      if (e.key == 'emergency_contact_phone') continue;
      seedKey(e.key, e.value);
    }
    _setEmergencyPhone(s(student['emergency_contact_phone']));
  }

  void _ensureField(Map<String, dynamic> f) {
    final key = _fieldKey(f);
    if (key.isEmpty) return;
    final type = _fieldType(f);
    final initial = f.containsKey('value') ? f['value'] : _student[key];
    if (type == 'checkbox' || type == 'bool' || type == 'boolean') {
      _checks.putIfAbsent(key, () => _truthy(initial));
      return;
    }
    if (type == 'select' ||
        type == 'choice' ||
        type == 'dropdown' ||
        type == 'date' ||
        key == 'parentID' ||
        key == 'sponsor_id' ||
        key == 'gender') {
      _choices.putIfAbsent(key, () => s(initial));
      return;
    }
    if (type == 'file' || key == 'photo') return;
    _text.putIfAbsent(key, () => TextEditingController(text: s(initial)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().myClassStudentEdit(
        widget.studentId,
      );
      if (!mounted) return;
      final data = _asMap(res['data'] ?? res);
      final student = _asMap(data['student']);
      final sections = _asList(data['form_sections'] ?? data['sections']);
      _seedFromStudent(student);
      for (final sec in sections) {
        for (final f in _asList(sec['fields'])) {
          _ensureField(f);
        }
      }
      for (final k in const [
        'first_name',
        'middle_name',
        'last_name',
        'gender',
        'admission_number',
        'date_of_birth',
        'admission_date',
        'address',
      ]) {
        if (!_text.containsKey(k) &&
            !_choices.containsKey(k) &&
            !_checks.containsKey(k)) {
          if (k == 'gender' || k.contains('date')) {
            _choices[k] = s(student[k]);
          } else {
            _text[k] = TextEditingController(text: s(student[k]));
          }
        }
      }
      setState(() {
        _loading = false;
        _student = student;
        _sections = sections;
        _parents = _asList(data['parents']);
        _sponsors = _asList(data['sponsors']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  List<AppPickerOption> _optionsFor(String key, Map<String, dynamic> f) {
    final inline = _asList(f['options']);
    if (inline.isNotEmpty) {
      return [
        for (final o in inline)
          AppPickerOption(
            id: s(o['id'] ?? o['value'] ?? o['key']),
            label: s(o['label'] ?? o['name'] ?? o['id']),
          ),
      ];
    }
    if (key == 'gender') {
      return const [
        AppPickerOption(id: 'Male', label: 'Male'),
        AppPickerOption(id: 'Female', label: 'Female'),
      ];
    }
    if (key == 'parentID') {
      return [
        for (final p in _parents)
          AppPickerOption(
            id: '${p['parentID'] ?? p['id']}',
            label: s(p['label'] ?? p['full_name'] ?? p['name']),
          ),
      ];
    }
    if (key == 'sponsor_id') {
      return [
        for (final sp in _sponsors)
          AppPickerOption(
            id: '${sp['sponsor_id'] ?? sp['id']}',
            label: s(sp['sponsor_name'] ?? sp['label'] ?? sp['name']),
          ),
      ];
    }
    return const [];
  }

  Future<void> _pickPhoto() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = r?.files.single.path;
    if (path != null) setState(() => _photoPath = path);
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    for (final key in const [
      'first_name',
      'last_name',
      'gender',
      'admission_number',
    ]) {
      final v = _text[key]?.text.trim() ?? _choices[key] ?? '';
      if (v.isEmpty) {
        showAppToast(
          context,
          l.t('Jaza: ${humanize(key)}', 'Please fill: ${humanize(key)}'),
          error: true,
        );
        return;
      }
    }

    if (!await confirmAction(
      context,
      sw: 'Hifadhi taarifa za mwanafunzi?',
      en: 'Save student details?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final fields = <String, Object?>{
        'studentID': widget.studentId,
        for (final e in _text.entries)
          if (e.key != 'emergency_contact_phone') e.key: e.value.text.trim(),
        'emergency_contact_phone': _emergencyPhoneValue(),
        for (final e in _choices.entries) e.key: e.value,
        for (final e in _checks.entries) e.key: e.value ? '1' : '0',
      };
      final files = <http.MultipartFile>[];
      if (_photoPath != null) {
        files.add(await http.MultipartFile.fromPath('photo', _photoPath!));
      }
      final res = await context.read<TeacherApi>().myClassUpdateStudent(
        fields,
        files: files,
      );
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Imehifadhiwa', 'Saved')
            : s(res['message']),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _dateField(Map<String, dynamic> f) {
    final l = context.watch<LocaleProvider>();
    final key = _fieldKey(f);
    final label = _fieldLabel(f);
    return AppSheetField(
      label: label,
      value: (_choices[key] ?? '').isEmpty ? null : _choices[key],
      placeholder: l.t('Chagua', 'Choose'),
      onTap: () async {
        final now = DateTime.now();
        final initial =
            DateTime.tryParse(_choices[key] ?? '') ?? DateTime(now.year - 10);
        final d = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: DateTime(1980),
          lastDate: DateTime(now.year + 1),
        );
        if (d != null) {
          setState(() {
            _choices[key] =
                '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          });
        }
      },
    );
  }

  Widget _selectField(Map<String, dynamic> f) {
    final l = context.watch<LocaleProvider>();
    final key = _fieldKey(f);
    final label = _fieldLabel(f);
    final opts = _optionsFor(key, f);
    final current = _choices[key] ?? '';
    String? display;
    for (final o in opts) {
      if (o.id == current) {
        display = o.label;
        break;
      }
    }
    display ??= current.isEmpty ? null : current;
    return AppSheetField(
      label: label,
      value: display,
      placeholder: l.t('Chagua', 'Choose'),
      onTap: opts.isEmpty
          ? null
          : () async {
              final p = await pickFromSheet(
                context: context,
                title: label,
                options: opts,
              );
              if (p != null) setState(() => _choices[key] = p.id);
            },
      enabled: opts.isNotEmpty,
    );
  }

  Widget _textField(Map<String, dynamic> f) {
    final key = _fieldKey(f);
    final type = _fieldType(f);
    final ctrl = _text.putIfAbsent(key, () => TextEditingController());
    return BoardTextField(
      label: _fieldLabel(f),
      controller: ctrl,
      maxLines: (type == 'textarea' || type == 'multiline') ? 3 : 1,
    );
  }

  Widget _phoneField(Map<String, dynamic> f) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _fieldLabel(f),
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        AppPhoneField(
          controller: _phoneLocalCtrl,
          country: _phoneCountry,
          onCountryChanged: (c) => setState(() => _phoneCountry = c),
        ),
      ],
    );
  }

  Widget _healthFlagField(Map<String, dynamic> f) {
    final l = context.watch<LocaleProvider>();
    final key = _fieldKey(f);
    final on = _checks[key] ?? false;
    return AppSheetField(
      label: _fieldLabel(f),
      value: on ? l.t('Ndiyo', 'Yes') : l.t('Hapana', 'No'),
      placeholder: l.t('Chagua', 'Choose'),
      onTap: () async {
        final p = await pickFromSheet(
          context: context,
          title: _fieldLabel(f),
          options: [
            AppPickerOption(
              id: '1',
              label: l.t('Ndiyo', 'Yes'),
              icon: Icons.check_circle_outline_rounded,
            ),
            AppPickerOption(
              id: '0',
              label: l.t('Hapana', 'No'),
              icon: Icons.cancel_outlined,
            ),
          ],
        );
        if (p != null) setState(() => _checks[key] = p.id == '1');
      },
    );
  }

  Widget _buildOne(Map<String, dynamic> f) {
    final key = _fieldKey(f);
    if (key.isEmpty ||
        key == 'studentID' ||
        key == 'photo' ||
        key == 'photo_url') {
      return const SizedBox.shrink();
    }
    final type = _fieldType(f);
    if (type == 'checkbox' ||
        type == 'bool' ||
        type == 'boolean' ||
        _checkboxKeys.contains(key)) {
      return _healthFlagField(f);
    }
    if (key == 'emergency_contact_phone') return _phoneField(f);
    if (type == 'date') return _dateField(f);
    if (type == 'select' ||
        type == 'choice' ||
        type == 'dropdown' ||
        key == 'gender' ||
        key == 'parentID' ||
        key == 'sponsor_id') {
      return _selectField(f);
    }
    return _textField(f);
  }

  List<String>? _pairMate(String key, Set<String> available) {
    for (final pair in _pairGroups) {
      if (pair.contains(key) && pair.every(available.contains)) {
        return pair;
      }
    }
    return null;
  }

  Widget _healthFlags(List<Map<String, dynamic>> fields) {
    final flags = [
      for (final f in fields)
        if (_fieldType(f) == 'checkbox' || _checkboxKeys.contains(_fieldKey(f)))
          f,
    ];
    if (flags.isEmpty) return const SizedBox.shrink();
    final widgets = <Widget>[];
    final used = <String>{};
    final byKey = <String, Map<String, dynamic>>{
      for (final f in flags) _fieldKey(f): f,
    };
    for (final f in flags) {
      final key = _fieldKey(f);
      if (used.contains(key)) continue;
      final pair = _pairMate(key, byKey.keys.toSet().difference(used));
      if (pair != null) {
        used.addAll(pair);
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (var i = 0; i < pair.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _healthFlagField(byKey[pair[i]]!)),
                ],
              ],
            ),
          ),
        );
        continue;
      }
      used.add(key);
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _healthFlagField(f),
        ),
      );
    }
    return Column(children: widgets);
  }

  Widget _photoHeader() {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final name = s(
      _student['full_name'] ??
          [
            s(_student['first_name']),
            s(_student['last_name']),
          ].where((e) => e.isNotEmpty).join(' '),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Stack(
            children: [
              _avatar(context, name, _photoUrl, size: 84),
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: AppColors.primary,
                  shape: const CircleBorder(),
                  elevation: 2,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _pickPhoto,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.photo_camera_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? l.t('Mwanafunzi', 'Student') : name,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _photoPath == null
                      ? l.t(
                          'Gusa kamera kubadilisha picha',
                          'Tap camera to change photo',
                        )
                      : l.t('Picha mpya imechaguliwa', 'New photo selected'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    color: _photoPath == null ? palette.muted : _green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> get _effectiveSections {
    if (_sections.isNotEmpty) return _sections;
    return [
      {
        'key': 'basic',
        'label': 'Basic information',
        'fields': [
          {'key': 'first_name', 'label': 'First name', 'type': 'text'},
          {'key': 'middle_name', 'label': 'Middle name', 'type': 'text'},
          {'key': 'last_name', 'label': 'Last name', 'type': 'text'},
          {'key': 'gender', 'label': 'Gender', 'type': 'select'},
          {'key': 'admission_number', 'label': 'Admission no.', 'type': 'text'},
          {'key': 'date_of_birth', 'label': 'Date of birth', 'type': 'date'},
          {'key': 'admission_date', 'label': 'Admission date', 'type': 'date'},
          {'key': 'status', 'label': 'Status', 'type': 'text'},
          {'key': 'address', 'label': 'Address', 'type': 'textarea'},
          {'key': 'parentID', 'label': 'Parent', 'type': 'select'},
        ],
      },
      {
        'key': 'identity',
        'label': 'Identity',
        'fields': [
          {
            'key': 'birth_certificate_number',
            'label': 'Birth certificate',
            'type': 'text',
          },
          {'key': 'religion', 'label': 'Religion', 'type': 'text'},
          {'key': 'nationality', 'label': 'Nationality', 'type': 'text'},
          {
            'key': 'immunization_details',
            'label': 'Immunization',
            'type': 'textarea',
          },
        ],
      },
      {
        'key': 'health_flags',
        'label': 'Health flags',
        'fields': [
          for (final k in _checkboxKeys) {'key': k, 'type': 'checkbox'},
        ],
      },
      {
        'key': 'health_details',
        'label': 'Health details',
        'fields': [
          {
            'key': 'general_health_condition',
            'label': 'General health',
            'type': 'textarea',
          },
          {
            'key': 'disability_details',
            'label': 'Disability details',
            'type': 'textarea',
          },
          {
            'key': 'chronic_illness_details',
            'label': 'Chronic illness details',
            'type': 'textarea',
          },
          {
            'key': 'allergies_details',
            'label': 'Allergies details',
            'type': 'textarea',
          },
        ],
      },
      {
        'key': 'emergency',
        'label': 'Emergency contact',
        'fields': [
          {'key': 'emergency_contact_name', 'label': 'Name', 'type': 'text'},
          {
            'key': 'emergency_contact_relationship',
            'label': 'Relationship',
            'type': 'text',
          },
          {'key': 'emergency_contact_phone', 'label': 'Phone', 'type': 'text'},
        ],
      },
      {
        'key': 'official',
        'label': 'Official / sponsorship',
        'fields': [
          {
            'key': 'registering_officer_name',
            'label': 'Registering officer',
            'type': 'text',
          },
          {
            'key': 'registering_officer_title',
            'label': 'Officer title',
            'type': 'text',
          },
          {
            'key': 'declaration_date',
            'label': 'Declaration date',
            'type': 'date',
          },
          {'key': 'sponsor_id', 'label': 'Sponsor', 'type': 'select'},
          {
            'key': 'sponsorship_percentage',
            'label': 'Sponsorship %',
            'type': 'text',
          },
        ],
      },
    ];
  }

  List<Widget> _sectionFields(List<Map<String, dynamic>> fields) {
    final widgets = <Widget>[];
    final used = <String>{};
    final byKey = <String, Map<String, dynamic>>{
      for (final f in fields)
        if (_fieldKey(f).isNotEmpty) _fieldKey(f): f,
    };
    final available = byKey.keys.toSet();

    // Health flags as chips when section is mostly checkboxes.
    final checkboxOnly = fields.every(
      (f) =>
          _fieldType(f) == 'checkbox' ||
          _checkboxKeys.contains(_fieldKey(f)) ||
          _fieldKey(f).isEmpty,
    );
    if (checkboxOnly) {
      widgets.add(_healthFlags(fields));
      return widgets;
    }

    for (final f in fields) {
      final key = _fieldKey(f);
      if (key.isEmpty || used.contains(key)) continue;
      if (_fieldType(f) == 'checkbox' || _checkboxKeys.contains(key)) {
        continue;
      }

      final pair = _pairMate(key, available.difference(used));
      if (pair != null) {
        used.addAll(pair);
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < pair.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _buildOne(byKey[pair[i]]!)),
                ],
              ],
            ),
          ),
        );
        continue;
      }

      used.add(key);
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildOne(f),
        ),
      );
    }

    // Any leftover health flags in mixed sections.
    final leftoverFlags = [
      for (final f in fields)
        if ((_fieldType(f) == 'checkbox' ||
                _checkboxKeys.contains(_fieldKey(f))) &&
            !used.contains(_fieldKey(f)))
          f,
    ];
    if (leftoverFlags.isNotEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: _healthFlags(leftoverFlags),
        ),
      );
    }

    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _student.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = ColoredBox(
        color: palette.card,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          children: [
            _photoHeader(),
            for (final sec in _effectiveSections) ...[
              _sectionLabel(
                context,
                s(sec['label'] ?? sec['title'] ?? humanize(s(sec['key']))),
              ),
              ..._sectionFields(_asList(sec['fields'])),
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Hariri mwanafunzi', 'Edit student'),
      subtitle: l.t('Jaza taarifa za mwanafunzi', 'Fill in student details'),
      body: body,
      bottomBar: (_loading || _error != null)
          ? null
          : Material(
              color: palette.card,
              elevation: 8,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              l.t('Hifadhi', 'Save'),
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
            ),
    );
  }
}
