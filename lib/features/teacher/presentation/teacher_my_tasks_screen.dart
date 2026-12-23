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
import 'teacher_assign_task_sheet.dart';

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'approved':
      return AppColors.success;
    case 'rejected':
      return AppColors.error;
    case 'pending':
      return AppColors.warning;
    default:
      return AppColors.textHint;
  }
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Teacher My Tasks — session tasks assigned from My Sessions.
class TeacherMyTasksScreen extends StatefulWidget {
  const TeacherMyTasksScreen({super.key});

  @override
  State<TeacherMyTasksScreen> createState() => _TeacherMyTasksScreenState();
}

class _TeacherMyTasksScreenState extends State<TeacherMyTasksScreen> {
  bool _booting = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _tasks = const [];
  String? _status; // null = all
  String? _date;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(boot: true);
    });
  }

  Future<void> _load({bool boot = false}) async {
    if (!mounted) return;
    setState(() {
      if (boot) {
        _booting = true;
        _error = null;
      } else {
        _busy = true;
      }
    });
    final api = context.read<TeacherApi>();
    try {
      if (boot) {
        try {
          final hub = await api.myTasksHub(status: _status, date: _date);
          if (!mounted) return;
          final data = asMap(hub['data'] ?? hub);
          final stats = asMap(data['stats'] ?? hub['stats']);
          if (stats.isNotEmpty) _stats = stats;
          final preview = asMaps(data['preview'] ?? hub['preview']);
          if (preview.isNotEmpty && _tasks.isEmpty) _tasks = preview;
        } catch (_) {}
      }

      final res = await api.myTasksList(status: _status, date: _date);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final stats = asMap(data['stats'] ?? res['stats']);
      setState(() {
        _booting = false;
        _busy = false;
        _error = null;
        if (stats.isNotEmpty) _stats = stats;
        _tasks = asMaps(data['tasks'] ?? res['tasks']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _booting = false;
        _busy = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _pickStatus() async {
    final l = context.read<LocaleProvider>();
    final p = await pickFromSheet(
      context: context,
      title: l.t('Hali', 'Status'),
      options: [
        AppPickerOption(id: '', label: l.t('Zote', 'All')),
        AppPickerOption(
          id: 'pending',
          label: l.t('Inasubiri', 'Pending'),
          icon: Icons.hourglass_top_rounded,
        ),
        AppPickerOption(
          id: 'approved',
          label: l.t('Imeidhinishwa', 'Approved'),
          icon: Icons.check_circle_outline_rounded,
        ),
        AppPickerOption(
          id: 'rejected',
          label: l.t('Imekataliwa', 'Rejected'),
          icon: Icons.cancel_outlined,
        ),
      ],
    );
    if (p == null || !mounted) return;
    setState(() => _status = p.id.isEmpty ? null : p.id);
    await _load();
  }

  Future<void> _pickDate() async {
    final d = await pickDateString(
      context,
      initial: _date ?? _ymd(DateTime.now()),
    );
    if (d == null || !mounted) return;
    setState(() => _date = d);
    await _load();
  }

  Future<void> _clearFilters() async {
    setState(() {
      _status = null;
      _date = null;
    });
    await _load();
  }

  Future<void> _showDetailSheet(Map<String, dynamic> task) async {
    final id = asInt(task['session_taskID'] ?? task['id']);
    if (id == null) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskDetailSheet(taskId: id, preview: task),
    );
    if (mounted) await _load();
  }

  void _goSessions() {
    context.push('/teacher/sessions');
  }

  Widget _stat({
    required String label,
    required dynamic value,
    required Color tint,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              s(value).isEmpty ? '0' : s(value),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: Color(0xFF111111),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _statusChipLabel(LocaleProvider l) {
    switch (_status) {
      case 'pending':
        return l.t('Inasubiri', 'Pending');
      case 'approved':
        return l.t('Imeidhinishwa', 'Approved');
      case 'rejected':
        return l.t('Imekataliwa', 'Rejected');
      default:
        return l.t('Hali', 'Status');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final hasFilter = _status != null || (_date != null && _date!.isNotEmpty);

    final actions = <Widget>[
      IconButton(
        tooltip: l.t('Hali', 'Status'),
        onPressed: _pickStatus,
        icon: Icon(
          Icons.filter_list_rounded,
          color: Colors.white.withValues(alpha: _status != null ? 1 : 0.85),
        ),
      ),
      IconButton(
        tooltip: l.t('Tarehe', 'Date'),
        onPressed: _pickDate,
        icon: Icon(
          Icons.calendar_today_rounded,
          color: Colors.white.withValues(
            alpha: (_date != null && _date!.isNotEmpty) ? 1 : 0.85,
          ),
        ),
      ),
    ];

    final assignFab = FloatingActionButton(
      onPressed: _goSessions,
      tooltip: l.t('Weka kutoka Vipindi', 'Assign from Sessions'),
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 2,
      child: const Icon(Icons.add_task_rounded, color: Colors.white),
    );

    if (_booting && _tasks.isEmpty) {
      return AppScreenScaffold(
        title: l.t('Kazi zangu', 'My Tasks'),
        subtitle: l.t('Kazi za vipindi', 'Session tasks'),
        actions: actions,
        floatingActionButton: assignFab,
        body: const SkeletonList(),
      );
    }

    Widget body;
    if (_error != null && _tasks.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: () => _load(boot: true),
      );
    } else {
      body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    _stat(
                      label: l.t('Jumla', 'Total'),
                      value: _stats['total'],
                      tint: const Color(0xFFD6EAF8),
                    ),
                    const SizedBox(width: 8),
                    _stat(
                      label: l.t('Inasubiri', 'Pending'),
                      value: _stats['pending'],
                      tint: const Color(0xFFFCF3CF),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _stat(
                      label: l.t('Imeidhinishwa', 'Approved'),
                      value: _stats['approved'],
                      tint: const Color(0xFFD5F5E3),
                    ),
                    const SizedBox(width: 8),
                    _stat(
                      label: l.t('Imekataliwa', 'Rejected'),
                      value: _stats['rejected'],
                      tint: const Color(0xFFFADBD8),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (hasFilter)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if (_status != null) _statusChipLabel(l),
                        if (_date != null && _date!.isNotEmpty) _date!,
                      ].join(' · '),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                        color: palette.muted,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _clearFilters,
                    child: Text(
                      l.t('Futa', 'Clear'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _tasks.isEmpty
                ? RefreshIndicator(
                    onRefresh: () => _load(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 24),
                        AppEmptyState(
                          title: l.t('Hakuna kazi', 'No tasks yet'),
                          subtitle: l.t(
                            'Weka kazi kutoka Vipindi vyangu.',
                            'Assign a task from My Sessions.',
                          ),
                          actionLabel: l.t('Fungua Vipindi', 'Open Sessions'),
                          onAction: _goSessions,
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () => _load(),
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      itemCount: _tasks.length,
                      itemBuilder: (_, i) {
                        final m = _tasks[i];
                        final status = s(m['status']);
                        final label = s(m['status_label']).isEmpty
                            ? status
                            : s(m['status_label']);
                        final topic = s(m['topic']);
                        final date = s(m['task_date_formatted']).isEmpty
                            ? s(m['task_date'])
                            : s(m['task_date_formatted']);
                        final subject = [
                          s(m['subject_name']),
                          s(m['class_label']),
                        ].where((e) => e.isNotEmpty).join(' · ');
                        final color = _statusColor(status);
                        final canEdit = m['can_edit'] == true;
                        final meta = [
                          if (date.isNotEmpty) date,
                          if (label.isNotEmpty) label,
                        ].join(' · ');

                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: i == _tasks.length - 1 ? 0 : 8,
                          ),
                          child: _TaskCard(
                            title: topic.isEmpty ? '—' : topic,
                            subjectLine: subject,
                            meta: meta,
                            statusColor: color,
                            canEdit: canEdit,
                            onTap: () => _showDetailSheet(m),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Kazi zangu', 'My Tasks'),
      subtitle: l.t('Kazi za vipindi', 'Session tasks'),
      actions: actions,
      floatingActionButton: assignFab,
      body: body,
    );
  }
}

class _TaskCard extends StatelessWidget {
  final String title;
  final String subjectLine;
  final String meta;
  final Color statusColor;
  final bool canEdit;
  final VoidCallback onTap;

  const _TaskCard({
    required this.title,
    required this.subjectLine,
    required this.meta,
    required this.statusColor,
    required this.canEdit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      animateIn: false,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border, width: 0.8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.task_alt_rounded,
                color: statusColor,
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                      height: 1.2,
                    ),
                  ),
                  if (subjectLine.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subjectLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                        height: 1.2,
                      ),
                    ),
                  ],
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                        height: 1.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (canEdit)
              Padding(
                padding: const EdgeInsets.only(right: 2, top: 8),
                child: Icon(
                  Icons.edit_rounded,
                  size: 16,
                  color: palette.muted,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Icon(
                Icons.chevron_right_rounded,
                color: palette.muted,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskDetailSheet extends StatefulWidget {
  final int taskId;
  final Map<String, dynamic> preview;

  const _TaskDetailSheet({
    required this.taskId,
    this.preview = const {},
  });

  @override
  State<_TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<_TaskDetailSheet> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _item = const {};

  @override
  void initState() {
    super.initState();
    _item = widget.preview;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().myTaskDetail(widget.taskId);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final item = asMap(
        data['task'] ?? data['item'] ?? data['session_task'] ?? data,
      );
      setState(() {
        _loading = false;
        _item = item.isEmpty ? data : item;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _resubmit() async {
    final sessionId = asInt(_item['session_timetableID']);
    if (sessionId == null) return;
    final msg = await showAssignTaskSheet(
      context,
      sessionId: sessionId,
      date: s(_item['task_date']),
      taskId: widget.taskId,
      sessionLabel: s(_item['time_range']),
      initial: _item,
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      await _load();
    }
  }

  Widget _detailTable(
    List<(String, String, Color?)> rows,
    AppPalette palette,
  ) {
    final visible = rows.where((r) => r.$2.isNotEmpty).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border.withValues(alpha: 0.95)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.05),
          1: FlexColumnWidth(1.7),
        },
        border: TableBorder(
          horizontalInside: BorderSide(
            color: palette.border.withValues(alpha: 0.85),
          ),
        ),
        children: [
          for (var i = 0; i < visible.length; i++)
            TableRow(
              decoration: BoxDecoration(
                color: i.isEven
                    ? palette.chip.withValues(alpha: 0.55)
                    : palette.card,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  child: Text(
                    visible[i].$1,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.muted,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  child: Text(
                    visible[i].$2,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      color: visible[i].$3 ?? palette.text,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final pad = MediaQuery.paddingOf(context).bottom;
    final status = s(_item['status']);
    final statusLabel =
        s(_item['status_label']).isEmpty ? status : s(_item['status_label']);
    final topic = s(_item['topic']);
    final subtopic = s(_item['subtopic']);
    final desc = s(_item['task_description']);
    final admin = s(_item['admin_comment']);
    final canEdit = _item['can_edit'] == true || status == 'rejected';
    final date = s(_item['task_date_formatted']).isEmpty
        ? s(_item['task_date'])
        : s(_item['task_date_formatted']);
    final subject = s(_item['subject_name']);
    final classLabel = s(_item['class_label']);
    final timeRange = s(_item['time_range']);
    final reviewedLabel = s(_item['reviewed_label']);
    final approver = s(_item['approver_name']);
    final approvedAt = s(_item['approved_at']);

    final overviewRows = <(String, String, Color?)>[
      (l.t('Mada', 'Topic'), topic.isEmpty ? '—' : topic, null),
      if (subtopic.isNotEmpty) (l.t('Kichwa kidogo', 'Subtopic'), subtopic, null),
      (
        l.t('Hali', 'Status'),
        statusLabel.isEmpty ? '—' : statusLabel,
        statusLabel.isEmpty ? null : _statusColor(status),
      ),
      (l.t('Tarehe', 'Date'), date, null),
      (l.t('Somo', 'Subject'), subject, null),
      (l.t('Darasa', 'Class'), classLabel, null),
      (l.t('Muda', 'Time'), timeRange, null),
    ];

    final reviewRows = <(String, String, Color?)>[
      if (reviewedLabel.isNotEmpty)
        (l.t('Ukaguzi', 'Review'), reviewedLabel, null),
      if (approver.isNotEmpty) (l.t('Mkaguzi', 'Reviewer'), approver, null),
      if (approvedAt.isNotEmpty)
        (l.t('Tarehe ya ukaguzi', 'Reviewed at'), approvedAt, null),
    ];

    final contentRows = <(String, String, Color?)>[
      (
        l.t('Maelezo', 'Description'),
        desc.isEmpty ? '—' : desc,
        null,
      ),
      if (admin.isNotEmpty || _item['has_admin_comment'] == true)
        (
          l.t('Maoni ya admin', 'Admin comment'),
          admin.isEmpty ? '—' : admin,
          null,
        ),
    ];

    return Material(
      color: palette.sheet,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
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
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.t('Maelezo ya kazi', 'Task details'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: palette.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: palette.muted),
                  ),
                ],
              ),
            ),
            if (_loading && topic.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            else if (_error != null && topic.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Column(
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                      ),
                    ),
                    TextButton(
                      onPressed: _load,
                      child: Text(l.t('Jaribu tena', 'Try again')),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _detailTable(overviewRows, palette),
                      if (reviewRows.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          l.t('Ukaguzi', 'Review'),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: palette.text,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _detailTable(reviewRows, palette),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        l.t('Maelezo', 'Details'),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _detailTable(contentRows, palette),
                      if (canEdit) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _resubmit,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.edit_rounded, size: 18),
                            label: Text(
                              l.t(
                                'Hariri na tuma tena',
                                'Edit & resubmit',
                              ),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
