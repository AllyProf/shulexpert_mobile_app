import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart' show resultMessage;

/// Opens Assign Task (or resubmit) using `GET /sessions/tasks/form` when creating.
/// Returns a success message, or null if cancelled / blocked.
Future<String?> showAssignTaskSheet(
  BuildContext context, {
  required int sessionId,
  required String date,
  String? sessionLabel,
  int? taskId,
  Map<String, dynamic>? initial,
}) async {
  final l = context.read<LocaleProvider>();
  final api = context.read<TeacherApi>();
  final editing = taskId != null;

  var taskDate = date;
  var dateDisplay = date;
  var timeDisplay = (sessionLabel ?? '').trim();
  var subject = '';
  var classLabel = '';
  var title = editing
      ? l.t('Hariri na tuma tena', 'Edit & resubmit')
      : l.t('Weka kazi', 'Assign Task');
  Map<String, dynamic> seed = {...?initial};

  if (!editing) {
    showAppToast(context, l.t('Inapakia…', 'Loading…'), animate: false);
    try {
      final res = await api.sessionTaskForm(sessionId: sessionId, date: date);
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final canAssign =
          data['can_assign'] != false && res['can_assign'] != false;
      final block = s(data['block_reason'] ?? res['block_reason']);
      final existing = asMap(data['existing_task'] ?? res['existing_task']);

      if (!canAssign) {
        if (!context.mounted) return null;
        final msg = block.isNotEmpty
            ? block
            : existing.isNotEmpty
            ? l.t(
                'Kazi tayari ipo kwa kipindi hiki.',
                'A task is already assigned for this session.',
              )
            : l.t(
                'Huwezi kuweka kazi sasa.',
                'Cannot assign a task right now.',
              );
        showAppToast(context, msg, error: true);
        return null;
      }

      title = s(data['title'] ?? res['title']).isEmpty
          ? title
          : s(data['title'] ?? res['title']);
      final session = asMap(data['session'] ?? res['session']);
      subject = s(session['subject_name']);
      classLabel = s(session['class_label']);
      taskDate = s(session['date']).isEmpty ? date : s(session['date']);
      timeDisplay = s(session['time_range']).isEmpty
          ? timeDisplay
          : s(session['time_range']);

      final form = asMap(data['form'] ?? res['form']);
      for (final f in asMaps(form['fields'])) {
        final name = s(f['name']);
        if (name == 'task_date') {
          taskDate = s(f['value']).isEmpty ? taskDate : s(f['value']);
          dateDisplay = s(f['display']).isEmpty ? taskDate : s(f['display']);
        } else if (name == 'time_display') {
          timeDisplay = s(f['value']).isEmpty ? timeDisplay : s(f['value']);
        }
      }
      if (dateDisplay == taskDate && s(session['day']).isNotEmpty) {
        dateDisplay = '${s(session['day'])}, $taskDate';
      }
    } catch (e) {
      if (!context.mounted) return null;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
      return null;
    }
  } else {
    showAppToast(context, l.t('Inapakia…', 'Loading…'), animate: false);
    try {
      final res = await api.myTaskEditForm(taskId);
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final task = asMap(data['task'] ?? data['item'] ?? data);
      seed = {
        ...seed,
        ...task,
        'topic': s(task['topic']).isEmpty ? s(seed['topic']) : s(task['topic']),
        'subtopic': s(task['subtopic']).isEmpty
            ? s(seed['subtopic'])
            : s(task['subtopic']),
        'task_description': s(task['task_description']).isEmpty
            ? s(seed['task_description'])
            : s(task['task_description']),
      };
      taskDate = s(task['task_date']).isEmpty ? date : s(task['task_date']);
      dateDisplay = s(task['task_date_formatted']).isEmpty
          ? taskDate
          : s(task['task_date_formatted']);
      timeDisplay = s(task['time_range']).isEmpty
          ? timeDisplay
          : s(task['time_range']);
      subject = s(task['subject_name']).isEmpty
          ? s(initial?['subject_name'])
          : s(task['subject_name']);
      classLabel = s(task['class_label']).isEmpty
          ? s(initial?['class_label'] ?? initial?['class_name'])
          : s(task['class_label']);
    } catch (e) {
      final msg = e is FormError ? e.message : friendlyError(e);
      final lower = msg.toLowerCase();
      if (lower.contains('not_editable') || lower.contains('not editable')) {
        if (context.mounted) {
          showAppToast(context, msg, error: true);
          return null;
        }
      }
      // Fall back to provided initial values if edit form fails.
      dateDisplay = date;
      if (timeDisplay.isEmpty) {
        timeDisplay = [
          s(initial?['start_time']),
          s(initial?['end_time']),
        ].where((x) => x.isNotEmpty).join(' – ');
      }
      subject = s(initial?['subject_name']);
      classLabel = s(initial?['class_label'] ?? initial?['class_name']);
    }
  }

  if (!context.mounted) return null;

  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AssignTaskSheet(
      title: title,
      sessionId: sessionId,
      taskId: taskId,
      taskDate: taskDate,
      dateDisplay: dateDisplay,
      timeDisplay: timeDisplay.isEmpty ? '—' : timeDisplay,
      subject: subject,
      classLabel: classLabel,
      initialTopic: s(seed['topic']),
      initialSubtopic: s(seed['subtopic']),
      initialDescription: s(seed['task_description']),
    ),
  );
}

class _AssignTaskSheet extends StatefulWidget {
  final String title;
  final int sessionId;
  final int? taskId;
  final String taskDate;
  final String dateDisplay;
  final String timeDisplay;
  final String subject;
  final String classLabel;
  final String initialTopic;
  final String initialSubtopic;
  final String initialDescription;

  const _AssignTaskSheet({
    required this.title,
    required this.sessionId,
    required this.taskId,
    required this.taskDate,
    required this.dateDisplay,
    required this.timeDisplay,
    required this.subject,
    required this.classLabel,
    required this.initialTopic,
    required this.initialSubtopic,
    required this.initialDescription,
  });

  @override
  State<_AssignTaskSheet> createState() => _AssignTaskSheetState();
}

class _AssignTaskSheetState extends State<_AssignTaskSheet> {
  late final TextEditingController _topic;
  late final TextEditingController _subtopic;
  late final TextEditingController _description;
  bool _submitting = false;

  bool get _editing => widget.taskId != null;

  @override
  void initState() {
    super.initState();
    _topic = TextEditingController(text: widget.initialTopic);
    _subtopic = TextEditingController(text: widget.initialSubtopic);
    _description = TextEditingController(text: widget.initialDescription);
  }

  @override
  void dispose() {
    final a = _topic;
    final b = _subtopic;
    final c = _description;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      a.dispose();
      b.dispose();
      c.dispose();
    });
    super.dispose();
  }

  Future<void> _submit() async {
    final l = context.read<LocaleProvider>();
    final topic = _topic.text.trim();
    final desc = _description.text.trim();
    final sub = _subtopic.text.trim();

    if (topic.isEmpty) {
      showAppToast(context, l.t('Weka mada', 'Enter a topic'), error: true);
      return;
    }
    if (desc.length < 10) {
      showAppToast(
        context,
        l.t(
          'Maelezo yawe angalau herufi 10',
          'Description must be at least 10 characters',
        ),
        error: true,
      );
      return;
    }

    if (!await confirmAction(
      context,
      sw: 'Kabidhi kazi hii?',
      en: 'Assign this task?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _submitting = true);
    try {
      final api = context.read<TeacherApi>();
      final Map<String, dynamic> res;
      if (_editing) {
        res = await api.resubmitSessionTask(
          taskId: widget.taskId!,
          topic: topic,
          taskDescription: desc,
          subtopic: sub.isEmpty ? null : sub,
        );
      } else {
        res = await api.assignSessionTask(
          sessionId: widget.sessionId,
          date: widget.taskDate,
          topic: topic,
          taskDescription: desc,
          subtopic: sub.isEmpty ? null : sub,
        );
      }
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      if (!mounted) return;
      Navigator.pop(
        context,
        resultMessage(
          res,
          _editing
              ? l.t('Kazi imetumwa tena', 'Task resubmitted')
              : l.t('Kazi imetolewa', 'Task assigned successfully'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
      setState(() => _submitting = false);
    }
  }

  Widget _fieldLabel(String text, AppPalette palette) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: palette.muted,
        ),
      ),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required String hint,
    required AppPalette palette,
    int minLines = 1,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      minLines: minLines,
      maxLines: maxLines,
      style: TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: palette.text,
      ),
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: palette.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final pad = MediaQuery.paddingOf(context).bottom;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final sessionLine = [
      if (widget.subject.isNotEmpty) widget.subject,
      if (widget.classLabel.isNotEmpty) widget.classLabel,
    ].join(' · ');

    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Material(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.92,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          color: palette.text,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: palette.muted),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (sessionLine.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.class_rounded,
                                color: AppColors.primary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  sessionLine,
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: AppSheetField(
                              label: l.t('Tarehe', 'Date'),
                              value: widget.dateDisplay,
                              placeholder: '—',
                              icon: Icons.calendar_today_rounded,
                              enabled: false,
                              onTap: null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppSheetField(
                              label: l.t('Muda', 'Time'),
                              value: widget.timeDisplay,
                              placeholder: '—',
                              icon: Icons.schedule_rounded,
                              enabled: false,
                              onTap: null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _fieldLabel(l.t('Mada', 'Topic'), palette),
                      _input(
                        controller: _topic,
                        hint: l.t('Mf. Algebra', 'e.g. Algebra'),
                        palette: palette,
                      ),
                      const SizedBox(height: 12),
                      _fieldLabel(
                        '${l.t('Mada ndogo', 'Subtopic')} (${l.t('si lazima', 'optional')})',
                        palette,
                      ),
                      _input(
                        controller: _subtopic,
                        hint: l.t(
                          'Mf. Linear equations',
                          'e.g. Linear equations',
                        ),
                        palette: palette,
                      ),
                      const SizedBox(height: 12),
                      _fieldLabel(
                        l.t('Maelezo ya kazi', 'Task description'),
                        palette,
                      ),
                      _input(
                        controller: _description,
                        hint: l.t(
                          'Angalau herufi 10…',
                          'At least 10 characters…',
                        ),
                        palette: palette,
                        minLines: 4,
                        maxLines: 6,
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: _submitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _submitting
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _editing
                                      ? l.t('Tuma tena', 'Resubmit')
                                      : l.t('Weka kazi', 'Assign task'),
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
            ],
          ),
        ),
      ),
    );
  }
}
