import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

int? _csId(Map<String, dynamic> subject) => asInt(
  subject['class_subject_id'] ?? subject['classSubjectID'] ?? subject['id'],
);

/// Teacher's subjects; tap one to enter marks.
class TeacherSubjectsScreen extends StatelessWidget {
  final bool embedded;
  const TeacherSubjectsScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<TeacherApi>();

    return BoardDataScreen(
      title: locale.t('Alama na matokeo', 'Marks & results'),
      subtitle: locale.t('Masomo yangu', 'My subjects'),
      showBack: !embedded,
      loader: api.subjects,
      builder: (ctx, data, reload) {
        final list = asMaps(data['subjects'] ?? data['data']);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Huna masomo bado', 'No subjects yet'),
          itemBuilder: (_, i) {
            final sub = list[i];
            final students = asInt(sub['total_students']);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppListCard(
                icon: Icons.menu_book_rounded,
                iconColor: const Color(0xFF2E7D32),
                title: s(sub['subject_name'] ?? sub['subject']),
                category: s(sub['class_name'] ?? sub['class']),
                meta: students == null
                    ? null
                    : '$students ${locale.t('wanafunzi', 'students')}',
                trailing: locale.t('Alama', 'Marks'),
                onTap: () async {
                  await ctx.push('/teacher/results', extra: sub);
                  await reload();
                },
              ),
            );
          },
        );
      },
    );
  }
}

/// Enter or edit marks for one subject and one exam.
class TeacherResultsScreen extends StatefulWidget {
  final Map<String, dynamic> subject;
  const TeacherResultsScreen({super.key, required this.subject});

  @override
  State<TeacherResultsScreen> createState() => _TeacherResultsScreenState();
}

class _Student {
  final int id;
  final String name;
  final TextEditingController marks;
  final FocusNode focus = FocusNode();
  _Student(this.id, this.name, String initial)
    : marks = TextEditingController(text: initial);
}

class _TeacherResultsScreenState extends State<TeacherResultsScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _exams = const [];
  Map<String, dynamic>? _exam;
  final List<_Student> _students = [];

  int? get _classSubjectId => _csId(widget.subject);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadExams());
  }

  @override
  void dispose() {
    for (final st in _students) {
      st.marks.dispose();
      st.focus.dispose();
    }
    super.dispose();
  }

  int? _examId(Map<String, dynamic> e) => asInt(e['examID'] ?? e['id']);

  String _examName(Map<String, dynamic> e) =>
      s(e['exam_name'] ?? e['name'] ?? e['title']);

  Future<void> _loadExams() async {
    final id = _classSubjectId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'Missing subject';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().examinations(id);
      final data = asMap(res['data'] ?? res);
      final exams = asMaps(data['examinations'] ?? data['exams']);
      if (!mounted) return;
      final ordered = [...exams]
        ..sort((a, b) {
          DateTime? stamp(Map<String, dynamic> e) {
            for (final key in const [
              'published_at',
              'exam_date',
              'created_at',
              'updated_at',
              'date',
            ]) {
              final t = DateTime.tryParse('${e[key] ?? ''}');
              if (t != null) return t;
            }
            return null;
          }

          final da = stamp(a);
          final db = stamp(b);
          if (da != null || db != null) {
            return (db ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
              da ?? DateTime.fromMillisecondsSinceEpoch(0),
            );
          }
          final ia = asInt(a['examID'] ?? a['id']) ?? 0;
          final ib = asInt(b['examID'] ?? b['id']) ?? 0;
          return ib.compareTo(ia);
        });
      setState(() {
        _exams = ordered;
        _exam = ordered.isEmpty ? null : ordered.first;
      });
      if (_exam == null) {
        setState(() => _loading = false);
      } else {
        await _loadResults();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _menu(String action) async {
    final id = _classSubjectId;
    final exam = _exam;
    if (id == null || exam == null) return;
    final examId = _examId(exam);
    final base = '/subjects/$id/results/$examId';
    final view = {
      'students': '/subjects/$id/students',
      'papers': '/subjects/$id/papers',
      'examatt':
          '/subjects/$id/exam-attendance?examID=$examId&subjectID=${asInt(widget.subject['subjectID'] ?? widget.subject['subject_id']) ?? ''}',
      'sessatt': '/subjects/$id/session-attendance',
    }[action];
    if (view != null) {
      context.push('/teacher/view', extra: {'title': action, 'path': view});
      return;
    }
    if (action == 'pdf') {
      await downloadAndOpen(context, '$base/pdf', filename: 'results');
    } else if (action == 'template') {
      await downloadAndOpen(context, '$base/template', filename: 'template');
    } else if (action == 'upload' || action == 'preview') {
      final l = context.read<LocaleProvider>();
      final api = context.read<TeacherApi>();
      final r = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'xls', 'csv'],
      );
      final file = r?.files.single;
      if (file?.path == null || !mounted) return;
      try {
        final res = await api.upload(
          action == 'preview'
              ? '/results/parse-excel'
              : '/results/upload-excel',
          fields: {'class_subject_id': id, 'exam_id': examId},
          files: [await http.MultipartFile.fromPath('file', file!.path!)],
        );
        if (!mounted) return;
        if (action == 'preview') {
          final data = asMap(res['data'] ?? res);
          final rows = asMaps(data['rows'] ?? data['results'] ?? res['rows']);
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
          );
          await _loadResults();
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
  }

  Future<void> _loadResults() async {
    final id = _classSubjectId;
    final exam = _exam;
    if (id == null || exam == null) return;
    final examId = _examId(exam);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().results(id, examId: examId);
      final data = asMap(res['data'] ?? res);
      final rows = asMaps(data['students'] ?? data['results']);
      for (final st in _students) {
        st.marks.dispose();
        st.focus.dispose();
      }
      _students.clear();
      for (final r in rows) {
        final sid = asInt(r['studentID'] ?? r['student_id'] ?? r['id']);
        if (sid == null) continue;
        final name = s(r['full_name']).isNotEmpty
            ? s(r['full_name'])
            : '${s(r['first_name'])} ${s(r['last_name'])}'.trim();
        final marks = r['marks'] ?? r['mark'] ?? r['score'];
        _students.add(_Student(sid, name, marks == null ? '' : '$marks'));
      }
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  /// Valid marks only (0–100). Empty or invalid entries are ignored in stats.
  List<double> get _valid {
    final out = <double>[];
    for (final st in _students) {
      final v = double.tryParse(st.marks.text.trim());
      if (v != null && v >= 0 && v <= 100) out.add(v);
    }
    return out;
  }

  bool _invalid(_Student st) {
    final t = st.marks.text.trim();
    if (t.isEmpty) return false;
    final v = double.tryParse(t);
    return v == null || v < 0 || v > 100;
  }

  Future<void> _save() async {
    final locale = context.read<LocaleProvider>();
    final id = _classSubjectId;
    final exam = _exam;
    if (id == null || exam == null) return;
    final rows = <Map<String, dynamic>>[];
    for (final st in _students) {
      final t = st.marks.text.trim();
      if (t.isEmpty) continue;
      if (_invalid(st)) {
        showAppToast(
          context,
          locale.t(
            'Alama za ${st.name} si sahihi (0–100)',
            "${st.name}'s mark is invalid (0–100)",
          ),
          error: true,
        );
        return;
      }
      rows.add({
        'studentID': st.id,
        'student_id': st.id,
        'marks': double.parse(t),
      });
    }
    if (rows.isEmpty) {
      showAppToast(
        context,
        locale.t('Weka angalau alama moja', 'Enter at least one mark'),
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
        classSubjectId: id,
        examId: _examId(exam) ?? 0,
        results: rows,
      );
      if (!mounted) return;
      final msg = s(res['message']);
      showAppToast(
        context,
        msg.isEmpty ? locale.t('Alama zimehifadhiwa', 'Marks saved') : msg,
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final valid = _valid;
    final avg = valid.isEmpty
        ? null
        : valid.reduce((a, b) => a + b) / valid.length;
    final entered = _students
        .where((st) => st.marks.text.trim().isNotEmpty)
        .length;
    final subject = s(
      widget.subject['subject_name'] ?? widget.subject['subject'],
    );
    final klass = s(widget.subject['class_name'] ?? widget.subject['class']);

    Widget body;
    if (_loading && _students.isEmpty) {
      body = const SkeletonList(count: 6);
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        imageHeight: 200,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _loadExams,
      );
    } else if (_exam == null) {
      body = AppEmptyState(
        title: locale.t('Hakuna mitihani', 'No exams yet'),
        subtitle: locale.t(
          'Mitihani itaonekana hapa ikiundwa.',
          'Exams will appear here once created.',
        ),
      );
    } else {
      body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: AppSheetField(
              label: locale.t('Mtihani', 'Exam'),
              value: _examName(_exam!),
              placeholder: locale.t('Chagua mtihani', 'Choose exam'),
              icon: Icons.expand_more_rounded,
              onTap: () async {
                final p = await pickFromSheet(
                  context: context,
                  title: locale.t('Chagua mtihani', 'Choose exam'),
                  options: [
                    for (final e in _exams)
                      AppPickerOption(id: '${_examId(e)}', label: _examName(e)),
                  ],
                );
                if (p == null) return;
                setState(() {
                  _exam = _exams.firstWhere((e) => '${_examId(e)}' == p.id);
                });
                await _loadResults();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.palette.border, width: 0.8),
              ),
              child: Row(
                children: [
                  _Stat(
                    label: locale.t('Zimeingizwa', 'Entered'),
                    value: '$entered/${_students.length}',
                  ),
                  _Stat(
                    label: locale.t('Wastani', 'Average'),
                    value: avg == null ? '—' : avg.toStringAsFixed(1),
                  ),
                  _Stat(
                    label: locale.t('Bado', 'Remaining'),
                    value: '${_students.length - entered}',
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _students.isEmpty
                ? AppEmptyState(
                    title: locale.t('Hakuna wanafunzi', 'No students'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 110),
                    itemCount: _students.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final st = _students[i];
                      final next = i + 1 < _students.length
                          ? _students[i + 1].focus
                          : null;
                      final bad = _invalid(st);
                      return Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: context.palette.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: bad
                                ? AppColors.error
                                : context.palette.border,
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                st.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 92,
                              child: TextField(
                                controller: st.marks,
                                focusNode: st.focus,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                textAlign: TextAlign.center,
                                textInputAction: next == null
                                    ? TextInputAction.done
                                    : TextInputAction.next,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => next?.requestFocus(),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: '0–100',
                                  filled: true,
                                  fillColor: context.palette.chip,
                                  errorText: bad ? '0–100' : null,
                                  errorStyle: const TextStyle(fontSize: 0),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: subject.isEmpty ? locale.t('Alama', 'Marks') : subject,
      subtitle: klass,
      actions: [
        if (_exam != null && _classSubjectId != null)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            onSelected: _menu,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pdf',
                child: Text(locale.t('Pakua PDF', 'Download PDF')),
              ),
              PopupMenuItem(
                value: 'template',
                child: Text(
                  locale.t('Pakua Excel template', 'Download Excel template'),
                ),
              ),
              PopupMenuItem(
                value: 'students',
                child: Text(locale.t('Wanafunzi', 'Students')),
              ),
              PopupMenuItem(
                value: 'papers',
                child: Text(locale.t('Karatasi za mitihani', 'Exam papers')),
              ),
              PopupMenuItem(
                value: 'examatt',
                child: Text(
                  locale.t('Mahudhurio ya mtihani', 'Exam attendance'),
                ),
              ),
              PopupMenuItem(
                value: 'sessatt',
                child: Text(
                  locale.t('Mahudhurio ya vipindi', 'Session attendance'),
                ),
              ),
              PopupMenuItem(
                value: 'preview',
                child: Text(locale.t('Hakiki Excel', 'Preview Excel')),
              ),
              PopupMenuItem(
                value: 'upload',
                child: Text(locale.t('Pakia Excel', 'Upload Excel')),
              ),
            ],
          ),
      ],
      bottomBar: _students.isEmpty || _exam == null
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: context.palette.card,
                border: Border(top: BorderSide(color: context.palette.border)),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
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
                            '${locale.t('Hifadhi alama', 'Save marks')} · $entered',
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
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

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11,
              color: context.palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}
