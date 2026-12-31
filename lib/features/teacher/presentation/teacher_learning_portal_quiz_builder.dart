import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/services/offline_learning_portal_queue.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

const _orange = Color(0xFFEF6C00);

/// Full create / edit quiz form matching the Learning Portal web builder.
class TeacherLearningPortalQuizBuilder extends StatefulWidget {
  final List<Map<String, dynamic>> classes;
  final List<Map<String, dynamic>> subclasses;
  final List<Map<String, dynamic>> subjects;
  final Map<String, dynamic>? editingQuiz;
  final int? quizId;

  const TeacherLearningPortalQuizBuilder({
    super.key,
    required this.classes,
    required this.subclasses,
    required this.subjects,
    this.editingQuiz,
    this.quizId,
  });

  @override
  State<TeacherLearningPortalQuizBuilder> createState() =>
      _TeacherLearningPortalQuizBuilderState();
}

class _TeacherLearningPortalQuizBuilderState
    extends State<TeacherLearningPortalQuizBuilder> {
  final _title = TextEditingController();
  final _instructions = TextEditingController();
  int? _classId;
  int? _subclassId;
  int? _subjectId;
  DateTime? _opensAt;
  DateTime? _closesAt;
  String _pendingType = 'multiple_choice';
  final List<_QuizSectionDraft> _sections = [];
  bool _saving = false;

  TeacherApi get _api => context.read<TeacherApi>();

  static const _types = <({String id, String sw, String en})>[
    (id: 'multiple_choice', sw: 'Chaguo nyingi', en: 'Multiple choice'),
    (id: 'true_false', sw: 'Kweli / Si kweli', en: 'True / False'),
    (id: 'matching', sw: 'Linganisha', en: 'Matching'),
    (id: 'fill_blank', sw: 'Jaza pengo', en: 'Fill blank'),
    (id: 'short_answer', sw: 'Jibu fupi', en: 'Short answer'),
    (id: 'essay', sw: 'Insha', en: 'Essay'),
  ];

  @override
  void initState() {
    super.initState();
    _classId = asInt(
      widget.classes.isEmpty ? null : widget.classes.first['classID'],
    );
    _subjectId = asInt(
      widget.subjects.isEmpty ? null : widget.subjects.first['subjectID'],
    );
    final edit = widget.editingQuiz;
    if (edit != null) {
      _hydrate(edit);
    }
  }

  void _hydrate(Map<String, dynamic> edit) {
    _title.text = s(edit['title']);
    _instructions.text = s(edit['instructions']);
    _classId = asInt(edit['classID'] ?? edit['class_id']) ?? _classId;
    _subclassId = asInt(edit['subclassID'] ?? edit['subclass_id']);
    _subjectId = asInt(edit['subjectID'] ?? edit['subject_id']) ?? _subjectId;
    _opensAt = _parseDt(edit['opens_at']);
    _closesAt = _parseDt(edit['closes_at']);
    final sections = edit['sections'];
    if (sections is List) {
      for (final raw in sections) {
        if (raw is! Map) continue;
        final m = raw.cast<String, dynamic>();
        final type = s(m['question_type']).isEmpty
            ? 'multiple_choice'
            : s(m['question_type']);
        final draft = _QuizSectionDraft(
          type: type,
          title: TextEditingController(text: s(m['section_title'])),
        );
        if (type == 'matching') {
          final left = (m['left'] is List)
              ? (m['left'] as List).map((e) => '$e').toList()
              : <String>[];
          final right = (m['right'] is List)
              ? (m['right'] as List).map((e) => '$e').toList()
              : <String>[];
          final n = left.length > right.length ? left.length : right.length;
          for (var i = 0; i < n; i++) {
            draft.pairs.add(
              _MatchPair(
                left: TextEditingController(
                  text: i < left.length ? left[i] : '',
                ),
                right: TextEditingController(
                  text: i < right.length ? right[i] : '',
                ),
              ),
            );
          }
          if (draft.pairs.isEmpty) draft.pairs.add(_MatchPair());
          draft.points.text = '${m['points'] ?? 2}';
        } else {
          final items = m['items'];
          if (items is List) {
            for (final it in items) {
              if (it is! Map) continue;
              draft.items.add(
                _QuizItemDraft.fromMap(type, it.cast<String, dynamic>()),
              );
            }
          }
          if (draft.items.isEmpty) {
            draft.items.add(_QuizItemDraft(type: type));
          }
        }
        _sections.add(draft);
      }
    }
  }

  DateTime? _parseDt(Object? raw) {
    final t = s(raw).trim();
    if (t.isEmpty) return null;
    return DateTime.tryParse(t.replaceFirst(' ', 'T'));
  }

  String _fmtDt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:00';
  }

  String _displayDt(DateTime? d) {
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  String? _labelOf(
    List<Map<String, dynamic>> items,
    String idKey,
    String labelKey,
    int? id,
  ) {
    if (id == null) return null;
    for (final m in items) {
      if (asInt(m[idKey]) == id) {
        final t = s(m[labelKey]);
        return t.isEmpty ? null : t;
      }
    }
    return null;
  }

  Future<int?> _pickId({
    required String title,
    required List<Map<String, dynamic>> items,
    required String idKey,
    required String labelKey,
    bool optional = false,
  }) async {
    final options = <AppPickerOption>[
      if (optional) const AppPickerOption(id: '', label: '—'),
      for (final m in items)
        AppPickerOption(id: '${asInt(m[idKey]) ?? ''}', label: s(m[labelKey])),
    ];
    final picked = await showAppPickerSheet(
      context: context,
      title: title,
      options: options,
    );
    if (picked == null || picked.id.isEmpty) return null;
    return int.tryParse(picked.id);
  }

  Future<void> _pickDateTime({required bool opens}) async {
    final now = DateTime.now();
    final initial = (opens ? _opensAt : _closesAt) ?? now;
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (t == null || !mounted) return;
    final value = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    setState(() {
      if (opens) {
        _opensAt = value;
      } else {
        _closesAt = value;
      }
    });
  }

  String _typeLabel(LocaleProvider l, String type) {
    for (final t in _types) {
      if (t.id == type) return l.t(t.sw, t.en);
    }
    return type;
  }

  void _addQuestion() {
    final draft = _QuizSectionDraft(
      type: _pendingType,
      title: TextEditingController(),
    );
    if (_pendingType == 'matching') {
      draft.pairs.add(_MatchPair());
      draft.pairs.add(_MatchPair());
      draft.points.text = '2';
    } else {
      draft.items.add(_QuizItemDraft(type: _pendingType));
    }
    setState(() => _sections.add(draft));
  }

  void _removeSection(int index) {
    final s = _sections.removeAt(index);
    s.dispose();
    setState(() {});
  }

  int get _questionRows {
    var n = 0;
    for (final sec in _sections) {
      if (sec.type == 'matching') {
        n += sec.pairs.length;
      } else {
        n += sec.items.length;
      }
    }
    return n;
  }

  Future<bool> _isOffline() async {
    final r = await Connectivity().checkConnectivity();
    return r.every((e) => e == ConnectivityResult.none);
  }

  Map<String, dynamic> _buildBody() {
    final sections = <Map<String, dynamic>>[];
    for (final sec in _sections) {
      if (sec.type == 'matching') {
        final left = <String>[];
        final right = <String>[];
        for (final p in sec.pairs) {
          final l = p.left.text.trim();
          final r = p.right.text.trim();
          if (l.isEmpty && r.isEmpty) continue;
          left.add(l);
          right.add(r);
        }
        if (left.isEmpty) continue;
        sections.add({
          'question_type': 'matching',
          if (sec.title.text.trim().isNotEmpty)
            'section_title': sec.title.text.trim(),
          'left': left,
          'right': right,
          'points': double.tryParse(sec.points.text.trim()) ?? 2,
        });
        continue;
      }
      final items = <Map<String, dynamic>>[];
      for (final it in sec.items) {
        final q = it.question.text.trim();
        if (q.isEmpty) continue;
        items.add(it.toJson());
      }
      if (items.isEmpty) continue;
      sections.add({
        'question_type': sec.type,
        if (sec.title.text.trim().isNotEmpty)
          'section_title': sec.title.text.trim(),
        'items': items,
      });
    }
    return {
      'classID': _classId,
      if (_subclassId != null) 'subclassID': _subclassId,
      'subjectID': _subjectId,
      'title': _title.text.trim(),
      if (_instructions.text.trim().isNotEmpty)
        'instructions': _instructions.text.trim(),
      if (_opensAt != null && _closesAt != null) ...{
        'opens_at': _fmtDt(_opensAt!),
        'closes_at': _fmtDt(_closesAt!),
      },
      'sections': sections,
    };
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    if (_classId == null || _subjectId == null) {
      showAppToast(
        context,
        l.t('Chagua darasa na somo', 'Pick class and subject'),
        error: true,
      );
      return;
    }
    if (_title.text.trim().isEmpty) {
      showAppToast(
        context,
        l.t('Weka kichwa cha jaribio', 'Enter quiz title'),
        error: true,
      );
      return;
    }
    if ((_opensAt == null) != (_closesAt == null)) {
      showAppToast(
        context,
        l.t(
          'Weka muda wa kufungua na kufunga pamoja',
          'Set both opens and closes times',
        ),
        error: true,
      );
      return;
    }
    if (_opensAt != null &&
        _closesAt != null &&
        !_closesAt!.isAfter(_opensAt!)) {
      showAppToast(
        context,
        l.t(
          'Muda wa kufunga lazima uwe baada ya kufungua',
          'Close time must be after open time',
        ),
        error: true,
      );
      return;
    }
    final body = _buildBody();
    final sections = body['sections'] as List;
    if (sections.isEmpty) {
      showAppToast(
        context,
        l.t('Ongeza angalau swali moja', 'Add at least one question'),
        error: true,
      );
      return;
    }
    if (sections.length > 20 || _questionRows > 80) {
      showAppToast(
        context,
        l.t(
          'Idadi ya maswali imezidi kiwango',
          'Too many questions (max 20 sections / 80 rows)',
        ),
        error: true,
      );
      return;
    }

    if (!await confirmAction(
      context,
      sw: 'Hifadhi jaribio hili?',
      en: 'Save this quiz?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      if (await _isOffline()) {
        await OfflineLearningPortalQueue.instance.enqueue({
          'action': widget.quizId == null ? 'create_quiz' : 'update_quiz',
          if (widget.quizId != null) 'id': widget.quizId,
          'body': body,
        });
        if (!mounted) return;
        Navigator.pop(context, l.t('Imewekwa foleni', 'Queued'));
        return;
      }
      final res = widget.quizId == null
          ? await _api.createLearningQuiz(body)
          : await _api.updateLearningQuiz(widget.quizId!, body);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      Navigator.pop(
        context,
        s(res['message']).isEmpty
            ? l.t('Jaribio limehifadhiwa', 'Quiz saved')
            : s(res['message']),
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
  void dispose() {
    _title.dispose();
    _instructions.dispose();
    for (final s in _sections) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final streams = widget.subclasses
        .where((e) => asInt(e['classID']) == _classId)
        .toList();
    final isEdit = widget.quizId != null;

    return AppScreenScaffold(
      title: isEdit
          ? l.t('Hariri jaribio', 'Edit quiz')
          : l.t('Unda jaribio / mtihani', 'Create quiz / exam'),
      subtitle: l.t(
        'Jaza maelezo, kisha ongeza maswali moja baada ya lingine.',
        'Fill details below, then add questions one by one.',
      ),
      actions: [
        TextButton(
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
                  l.t('Hifadhi', 'Save'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          AppSheetField(
            label: '${l.t('Darasa', 'Class')} *',
            placeholder: l.t('Chagua darasa', 'Select class'),
            value: _labelOf(widget.classes, 'classID', 'class_name', _classId),
            onTap: () async {
              final v = await _pickId(
                title: l.t('Chagua darasa', 'Select class'),
                items: widget.classes,
                idKey: 'classID',
                labelKey: 'class_name',
              );
              if (v == null) return;
              setState(() {
                _classId = v;
                _subclassId = null;
              });
            },
          ),
          const SizedBox(height: 12),
          if (streams.isNotEmpty) ...[
            AppSheetField(
              label: l.t('Mkondo', 'Stream'),
              placeholder: l.t('Chagua mkondo', 'Select stream'),
              value: _labelOf(
                streams,
                'subclassID',
                'subclass_name',
                _subclassId,
              ),
              onTap: () async {
                final v = await _pickId(
                  title: l.t('Chagua mkondo', 'Select stream'),
                  items: streams,
                  idKey: 'subclassID',
                  labelKey: 'subclass_name',
                  optional: true,
                );
                setState(() => _subclassId = v);
              },
            ),
            const SizedBox(height: 12),
          ],
          AppSheetField(
            label: '${l.t('Somo', 'Subject')} *',
            placeholder: l.t('Chagua somo', 'Select subject'),
            value: _labelOf(
              widget.subjects,
              'subjectID',
              'subject_name',
              _subjectId,
            ),
            onTap: () async {
              final v = await _pickId(
                title: l.t('Chagua somo', 'Select subject'),
                items: widget.subjects,
                idKey: 'subjectID',
                labelKey: 'subject_name',
              );
              if (v == null) return;
              setState(() => _subjectId = v);
            },
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: '${l.t('Kichwa cha jaribio', 'Quiz title')} *',
            controller: _title,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Maelekezo', 'Instructions'),
            controller: _instructions,
            maxLines: 3,
          ),
          const SizedBox(height: 12),
          AppSheetField(
            label: l.t('Inafunguliwa', 'Opens at'),
            placeholder: l.t('Chagua tarehe na muda', 'Pick date & time'),
            value: _displayDt(_opensAt).isEmpty ? null : _displayDt(_opensAt),
            icon: Icons.schedule_rounded,
            onTap: () => _pickDateTime(opens: true),
          ),
          const SizedBox(height: 12),
          AppSheetField(
            label: l.t('Inafungwa', 'Closes at'),
            placeholder: l.t('Chagua tarehe na muda', 'Pick date & time'),
            value: _displayDt(_closesAt).isEmpty ? null : _displayDt(_closesAt),
            icon: Icons.event_rounded,
            onTap: () => _pickDateTime(opens: false),
          ),
          const SizedBox(height: 22),
          Text(
            l.t('Maswali', 'Questions'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l.t(
              'Chagua aina ya swali, bofya Ongeza swali, kisha jaza maudhui.',
              'Choose a question type, click Add question, then enter the content.',
            ),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              color: palette.muted,
            ),
          ),
          const SizedBox(height: 12),
          AppSheetField(
            label: l.t('Aina ya swali', 'Question type'),
            placeholder: l.t('Chagua aina', 'Choose type'),
            value: _typeLabel(l, _pendingType),
            onTap: () async {
              final picked = await showAppPickerSheet(
                context: context,
                title: l.t('Aina ya swali', 'Question type'),
                options: [
                  for (final t in _types)
                    AppPickerOption(id: t.id, label: l.t(t.sw, t.en)),
                ],
              );
              if (picked == null) return;
              setState(() => _pendingType = picked.id);
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _addQuestion,
              style: FilledButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(
                l.t('Ongeza swali', 'Add question'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _sections.length; i++) ...[
            _SectionCard(
              index: i,
              section: _sections[i],
              typeLabel: _typeLabel(l, _sections[i].type),
              onRemove: () => _removeSection(i),
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _QuizSectionDraft {
  final String type;
  final TextEditingController title;
  final TextEditingController points = TextEditingController(text: '1');
  final List<_QuizItemDraft> items = [];
  final List<_MatchPair> pairs = [];

  _QuizSectionDraft({required this.type, required this.title});

  void dispose() {
    title.dispose();
    points.dispose();
    for (final i in items) {
      i.dispose();
    }
    for (final p in pairs) {
      p.dispose();
    }
  }
}

class _MatchPair {
  final TextEditingController left;
  final TextEditingController right;

  _MatchPair({TextEditingController? left, TextEditingController? right})
    : left = left ?? TextEditingController(),
      right = right ?? TextEditingController();

  void dispose() {
    left.dispose();
    right.dispose();
  }
}

class _QuizItemDraft {
  final String type;
  final TextEditingController question = TextEditingController();
  final TextEditingController optionA = TextEditingController();
  final TextEditingController optionB = TextEditingController();
  final TextEditingController optionC = TextEditingController();
  final TextEditingController optionD = TextEditingController();
  final TextEditingController correctAnswer = TextEditingController();
  final TextEditingController altAnswers = TextEditingController();
  final TextEditingController points = TextEditingController(text: '1');
  String correctOption;

  _QuizItemDraft({required this.type, this.correctOption = 'A'});

  factory _QuizItemDraft.fromMap(String type, Map<String, dynamic> m) {
    final d = _QuizItemDraft(
      type: type,
      correctOption: s(m['correct_option']).isEmpty
          ? (type == 'true_false' ? 'true' : 'A')
          : s(m['correct_option']),
    );
    d.question.text = s(m['question_text']);
    d.optionA.text = s(m['option_a']);
    d.optionB.text = s(m['option_b']);
    d.optionC.text = s(m['option_c']);
    d.optionD.text = s(m['option_d']);
    d.correctAnswer.text = s(m['correct_answer']);
    d.altAnswers.text = s(m['alt_answers']);
    d.points.text = '${m['points'] ?? 1}';
    return d;
  }

  Map<String, dynamic> toJson() {
    final pts = double.tryParse(points.text.trim()) ?? 1;
    switch (type) {
      case 'multiple_choice':
        return {
          'question_text': question.text.trim(),
          'option_a': optionA.text.trim(),
          'option_b': optionB.text.trim(),
          'option_c': optionC.text.trim(),
          'option_d': optionD.text.trim(),
          'correct_option': correctOption,
          'points': pts,
        };
      case 'true_false':
        return {
          'question_text': question.text.trim(),
          'correct_option': correctOption,
          'points': pts,
        };
      case 'fill_blank':
        return {
          'question_text': question.text.trim(),
          'correct_answer': correctAnswer.text.trim(),
          if (altAnswers.text.trim().isNotEmpty)
            'alt_answers': altAnswers.text.trim(),
          'points': pts,
        };
      default:
        return {'question_text': question.text.trim(), 'points': pts};
    }
  }

  void dispose() {
    question.dispose();
    optionA.dispose();
    optionB.dispose();
    optionC.dispose();
    optionD.dispose();
    correctAnswer.dispose();
    altAnswers.dispose();
    points.dispose();
  }
}

class _SectionCard extends StatelessWidget {
  final int index;
  final _QuizSectionDraft section;
  final String typeLabel;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  const _SectionCard({
    required this.index,
    required this.section,
    required this.typeLabel,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l.t('Swali', 'Question')} ${index + 1} · $typeLabel',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: palette.text,
                  ),
                ),
              ),
              IconButton(
                tooltip: l.t('Ondoa', 'Remove'),
                onPressed: onRemove,
                icon: Icon(Icons.close_rounded, color: palette.muted),
              ),
            ],
          ),
          BoardTextField(
            label: l.t(
              'Kichwa cha sehemu (si lazima)',
              'Section title (optional)',
            ),
            controller: section.title,
          ),
          const SizedBox(height: 10),
          if (section.type == 'matching') ...[
            BoardTextField(
              label: l.t('Alama', 'Marks'),
              controller: section.points,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < section.pairs.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.t('Jozi', 'Pair')} ${i + 1}',
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  ),
                  if (section.pairs.length > 1)
                    IconButton(
                      onPressed: () {
                        final p = section.pairs.removeAt(i);
                        p.dispose();
                        onChanged();
                      },
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: palette.muted,
                      ),
                    ),
                ],
              ),
              BoardTextField(
                label: l.t('Kushoto', 'Left'),
                controller: section.pairs[i].left,
              ),
              const SizedBox(height: 8),
              BoardTextField(
                label: l.t('Kulia', 'Right'),
                controller: section.pairs[i].right,
              ),
              const SizedBox(height: 8),
            ],
            TextButton.icon(
              onPressed: () {
                section.pairs.add(_MatchPair());
                onChanged();
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l.t('Ongeza jozi', 'Add pair')),
            ),
          ] else ...[
            for (var i = 0; i < section.items.length; i++)
              _ItemEditor(
                index: i,
                item: section.items[i],
                canRemove: section.items.length > 1,
                onRemove: () {
                  final it = section.items.removeAt(i);
                  it.dispose();
                  onChanged();
                },
                onChanged: onChanged,
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  section.items.add(_QuizItemDraft(type: section.type));
                  onChanged();
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l.t('Ongeza kipengele', 'Add item')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ItemEditor extends StatelessWidget {
  final int index;
  final _QuizItemDraft item;
  final bool canRemove;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  const _ItemEditor({
    required this.index,
    required this.item,
    required this.canRemove,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l.t('Kipengele', 'Item')} ${index + 1}',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: palette.muted,
                  ),
                ),
              ),
              if (canRemove)
                IconButton(
                  onPressed: onRemove,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: palette.muted,
                  ),
                ),
            ],
          ),
          BoardTextField(
            label: l.t('Swali', 'Question'),
            controller: item.question,
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          if (item.type == 'multiple_choice') ...[
            BoardTextField(label: 'A', controller: item.optionA),
            const SizedBox(height: 8),
            BoardTextField(label: 'B', controller: item.optionB),
            const SizedBox(height: 8),
            BoardTextField(label: 'C', controller: item.optionC),
            const SizedBox(height: 8),
            BoardTextField(label: 'D', controller: item.optionD),
            const SizedBox(height: 8),
            AppSheetField(
              label: l.t('Jibu sahihi', 'Correct option'),
              placeholder: 'A / B / C / D',
              value: item.correctOption,
              onTap: () async {
                final picked = await showAppPickerSheet(
                  context: context,
                  title: l.t('Jibu sahihi', 'Correct option'),
                  options: const [
                    AppPickerOption(id: 'A', label: 'A'),
                    AppPickerOption(id: 'B', label: 'B'),
                    AppPickerOption(id: 'C', label: 'C'),
                    AppPickerOption(id: 'D', label: 'D'),
                  ],
                );
                if (picked == null) return;
                item.correctOption = picked.id;
                onChanged();
              },
            ),
            const SizedBox(height: 8),
          ],
          if (item.type == 'true_false') ...[
            AppSheetField(
              label: l.t('Jibu sahihi', 'Correct option'),
              placeholder: l.t('Kweli / Si kweli', 'True / False'),
              value: item.correctOption == 'true'
                  ? l.t('Kweli', 'True')
                  : l.t('Si kweli', 'False'),
              onTap: () async {
                final picked = await showAppPickerSheet(
                  context: context,
                  title: l.t('Jibu sahihi', 'Correct option'),
                  options: [
                    AppPickerOption(id: 'true', label: l.t('Kweli', 'True')),
                    AppPickerOption(
                      id: 'false',
                      label: l.t('Si kweli', 'False'),
                    ),
                  ],
                );
                if (picked == null) return;
                item.correctOption = picked.id;
                onChanged();
              },
            ),
            const SizedBox(height: 8),
          ],
          if (item.type == 'fill_blank') ...[
            BoardTextField(
              label: l.t('Jibu sahihi', 'Correct answer'),
              controller: item.correctAnswer,
            ),
            const SizedBox(height: 8),
            BoardTextField(
              label: l.t('Majibu mbadala (|)', 'Alt answers (|)'),
              controller: item.altAnswers,
            ),
            const SizedBox(height: 8),
          ],
          BoardTextField(
            label: l.t('Alama', 'Marks'),
            controller: item.points,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ),
    );
  }
}
