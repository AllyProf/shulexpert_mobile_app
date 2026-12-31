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
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import '../data/teacher_provider.dart';
import 'teacher_kit.dart';

const _teal = Color(0xFF00897B);
const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _blue = Color(0xFF1565C0);

/// Formats API dates like `2027-06-14` → `14 Jun, 2027` (web Team Goals style).
String _formatGoalDeadline(String raw, LocaleProvider l) {
  final t = raw.trim();
  if (t.isEmpty) return '';
  final parsed = DateTime.tryParse(t);
  if (parsed == null) return t;
  const monthsEn = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  const monthsSw = [
    'Jan',
    'Feb',
    'Mac',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final m = l.isSwahili
      ? monthsSw[parsed.month - 1]
      : monthsEn[parsed.month - 1];
  return '${parsed.day} $m, ${parsed.year}';
}

Widget _compactRow({
  required BuildContext context,
  required String title,
  String? subtitle,
  IconData icon = Icons.flag_rounded,
  Color color = _teal,
  VoidCallback? onTap,
  Widget? trailing,
}) {
  return InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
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
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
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
          ?trailing,
          if (onTap != null)
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textHint,
            ),
        ],
      ),
    ),
  );
}

/// Goals hub with tabs (Direct / Assigned / Team / SGPM / Scorecard).
class TeacherGoalsHubScreen extends StatefulWidget {
  const TeacherGoalsHubScreen({super.key});

  @override
  State<TeacherGoalsHubScreen> createState() => _TeacherGoalsHubScreenState();
}

class _TeacherGoalsHubScreenState extends State<TeacherGoalsHubScreen>
    with SingleTickerProviderStateMixin {
  TabController? _tabs;
  List<({String key, String label, Widget page})> _pages = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _setup());
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  Future<void> _setup() async {
    final l = context.read<LocaleProvider>();
    final teacher = context.read<TeacherProvider>();
    if (teacher.goalsMenu.isEmpty) {
      await teacher.load();
    }
    if (!mounted) return;
    final isHod = teacher.can('is_hod') || teacher.goalsMenu['is_hod'] == true;
    final pages = <({String key, String label, Widget page})>[
      if (teacher.hasDirectGoals)
        (
          key: 'direct',
          label: l.t('Moja kwa moja', 'Direct'),
          page: TeacherGoalsListScreen(
            path: '/goals/direct',
            fallbackTitle: l.t('Direct Goals', 'Direct Goals'),
            embedded: true,
          ),
        ),
      if (teacher.hasAssignedTasks)
        (
          key: 'assigned',
          label: l.t('Zilizowekwa', 'Assigned'),
          page: TeacherGoalsListScreen(
            path: '/goals/assigned',
            fallbackTitle: l.t('Assigned Tasks', 'Assigned Tasks'),
            embedded: true,
          ),
        ),
      if (isHod)
        (
          key: 'team',
          label: l.t('Idara', 'Team'),
          page: TeacherGoalsListScreen(
            path: '/goals/hod/assigned',
            fallbackTitle: l.t('Team Goals', 'Team Goals'),
            isTeam: true,
            embedded: true,
          ),
        ),
      (
        key: 'sgpm',
        label: l.t('SGPM', 'SGPM'),
        page: const TeacherSgpmScreen(embedded: true),
      ),
      if (teacher.hasScorecard)
        (
          key: 'score',
          label: l.t('Alama', 'Score'),
          page: const TeacherScorecardScreen(embedded: true),
        ),
    ];
    _tabs?.dispose();
    _tabs = TabController(length: pages.length, vsync: this);
    setState(() => _pages = pages);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final tabs = _tabs;
    if (tabs == null) {
      return AppScreenScaffold(
        title: l.t('Malengo', 'Goals'),
        body: const SkeletonList(),
      );
    }
    return AppScreenScaffold(
      title: l.t('Malengo', 'Goals'),
      body: Column(
        children: [
          Material(
            color: context.palette.card,
            child: TabBar(
              controller: tabs,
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
              tabs: [for (final p in _pages) Tab(text: p.label)],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: tabs,
              children: [for (final p in _pages) p.page],
            ),
          ),
        ],
      ),
    );
  }
}

/// Team / Direct / Assigned task lists.
class TeacherGoalsListScreen extends StatefulWidget {
  final String path;
  final String fallbackTitle;
  final bool isTeam;
  final bool embedded;

  const TeacherGoalsListScreen({
    super.key,
    required this.path,
    required this.fallbackTitle,
    this.isTeam = false,
    this.embedded = false,
  });

  @override
  State<TeacherGoalsListScreen> createState() => _TeacherGoalsListScreenState();
}

class _TeacherGoalsListScreenState extends State<TeacherGoalsListScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  bool get _isDirectPath =>
      widget.path.contains('/goals/direct') ||
      widget.path.contains('type=direct');

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(widget.path);
      if (!mounted) return;
      if (res['success'] == false) {
        final code = s(res['error_code'] ?? res['code']);
        final msg = s(res['message']).isEmpty
            ? s(res['error'])
            : s(res['message']);
        if (code == 'no_direct_goals') {
          setState(() {
            _data = {'tasks': <dynamic>[], 'title': widget.fallbackTitle};
            _loading = false;
            _error = msg.isEmpty
                ? context.read<LocaleProvider>().t(
                    'Hujawekewa malengo ya moja kwa moja.',
                    'No direct goals assigned to you.',
                  )
                : msg;
          });
          return;
        }
        throw FormError(msg);
      }
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final code = e is ApiException ? e.code : null;
      final msg = e is FormError ? e.message : friendlyError(e);
      final noDirect =
          code == 'no_direct_goals' ||
          msg.toLowerCase().contains('no direct goals');
      setState(() {
        _loading = false;
        _error = noDirect
            ? context.read<LocaleProvider>().t(
                'Hujawekewa malengo ya moja kwa moja.',
                'No direct goals assigned to you.',
              )
            : msg;
        if (noDirect) {
          _data = {'tasks': <dynamic>[], 'title': widget.fallbackTitle};
        }
      });
    }
  }

  Future<void> _delegate(Map<String, dynamic> task) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final parentId = asInt(task['id']);
    if (parentId == null) return;
    try {
      final membersRes = await api.page('/goals/hod/department-members');
      final existingRes = await api.page('/goals/hod/member-tasks/$parentId');
      if (!mounted) return;
      final membersData = asMap(membersRes['data'] ?? membersRes);
      final members = asMaps(membersData['members'] ?? membersRes['members']);
      if (members.isEmpty) {
        showAppToast(
          context,
          l.t('Hakuna wanachama', 'No department members'),
          error: true,
        );
        return;
      }
      final existingData = asMap(existingRes['data'] ?? existingRes);
      final existingTasks = asMaps(existingData['member_tasks']);
      final parentWeight =
          asInt(
            existingData['parent_task'] is Map
                ? asMap(existingData['parent_task'])['weight']
                : null,
          ) ??
          asInt(task['weight']) ??
          0;
      final used =
          asInt(existingData['total_assigned_weight']) ??
          existingTasks.fold<int>(
            0,
            (sum, e) => sum + (asInt(e['weight']) ?? 0),
          );
      final remaining =
          asInt(existingData['remaining_weight']) ??
          (parentWeight - used).clamp(0, parentWeight);
      if (remaining <= 0) {
        showAppToast(
          context,
          l.t(
            'Uzito wote umetumika ($used/$parentWeight)',
            'All weight already assigned ($used/$parentWeight)',
          ),
          error: true,
        );
        return;
      }

      final member = await pickFromSheet(
        context: context,
        title: l.t('Chagua mwanachama', 'Choose member'),
        options: [
          for (final m in members)
            AppPickerOption(
              id: '${asInt(m['id']) ?? ''}',
              label: s(m['name']),
              subtitle: s(m['type']),
            ),
        ],
      );
      if (member == null || !mounted) return;
      final picked = members.firstWhere(
        (m) => '${asInt(m['id'])}' == member.id,
        orElse: () => members.first,
      );

      final existingHint = existingTasks.isEmpty
          ? l.t(
              'Uzito uliobaki: $remaining / $parentWeight',
              'Remaining weight: $remaining / $parentWeight',
            )
          : l.t(
              'Tayari: ${existingTasks.length} · uliobaki $remaining / $parentWeight',
              'Assigned: ${existingTasks.length} · remaining $remaining / $parentWeight',
            );

      final msg = await showSpecForm(
        context,
        title: l.t('Weka kazi', 'Delegate task'),
        submit: l.t('Weka', 'Assign'),
        fields: [
          FSpec(
            'task_name',
            l.t('Jina la kazi', 'Task name'),
            initial: s(task['task_name']),
          ),
          FSpec(
            'weight',
            l.t('Uzito (max $remaining)', 'Weight (max $remaining)'),
            type: FType.number,
            initial: '$remaining',
            hint: existingHint,
          ),
          FSpec(
            'description',
            l.t('Maelezo', 'Description'),
            required: false,
            type: FType.multiline,
          ),
        ],
        onSubmit: (v, _) async {
          final w = int.tryParse(s(v['weight'])) ?? 0;
          if (w <= 0 || w > remaining) {
            throw FormError(
              l.t(
                'Uzito usizidi $remaining',
                'Weight must not exceed $remaining',
              ),
            );
          }
          final res = await api.send('/goals/hod/assign-member', {
            'parent_task_id': parentId,
            'tasks': [
              {
                'task_name': s(v['task_name']),
                'member_id': asInt(picked['id']),
                'member_type': s(picked['type']).isEmpty
                    ? 'Teacher'
                    : s(picked['type']),
                'weight': w,
                if (s(v['description']).isNotEmpty)
                  'description': s(v['description']),
              },
            ],
          });
          return resultMessage(
            res,
            l.t(
              'Kazi zimewekwa kwa wanachama',
              'Tasks assigned to members successfully',
            ),
          );
        },
      );
      if (msg != null && mounted) {
        showAppToast(context, msg);
        _load();
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  void _openTask(Map<String, dynamic> task) {
    if (widget.isTeam) {
      final id = asInt(task['id']);
      if (id == null) return;
      context.push('/teacher/goals/team/$id', extra: task);
      return;
    }
    context.push('/teacher/goals/task', extra: task);
  }

  /// Simple action chooser (no search) — only permitted actions.
  Future<void> _pickTeamAction(Map<String, dynamic> task) async {
    final l = context.read<LocaleProvider>();
    final canDelegate = task['can_delegate'] != false;
    final canProgress =
        task['can_view_progress'] != false && task['can_progress'] != false;
    final actions = <({String id, String label, IconData icon, Color color})>[
      if (canDelegate)
        (
          id: 'delegate',
          label: l.t('Weka kwa wanachama', 'Delegate'),
          icon: Icons.person_add_alt_1_rounded,
          color: AppColors.primary,
        ),
      if (canProgress)
        (
          id: 'progress',
          label: l.t('Maendeleo', 'Progress'),
          icon: Icons.show_chart_rounded,
          color: const Color(0xFF00897B),
        ),
    ];
    if (actions.isEmpty) return;
    if (actions.length == 1) {
      if (actions.first.id == 'delegate') {
        await _delegate(task);
      } else {
        _openTask(task);
      }
      return;
    }
    final pick = await _goalsActionChooser(
      context: context,
      title: s(task['task_name']).isEmpty
          ? l.t('Chagua kitendo', 'Choose action')
          : s(task['task_name']),
      actions: actions,
    );
    if (!mounted || pick == null) return;
    if (pick == 'delegate') {
      await _delegate(task);
    } else if (pick == 'progress') {
      _openTask(task);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final title = s(_data?['title']).isEmpty
        ? widget.fallbackTitle
        : s(_data?['title']);
    final dept = asMap(_data?['department']);
    final tasks = asMaps(_data?['tasks']).where((t) {
      if (!widget.isTeam) return true;
      // Hide team cards the user cannot act on at all.
      final canDelegate = t['can_delegate'] != false;
      final canProgress =
          t['can_view_progress'] != false && t['can_progress'] != false;
      return canDelegate || canProgress;
    }).toList();
    final palette = context.palette;
    final deptName = s(dept['department_name']);
    // Unique goal names for the header (not repeated on every card).
    final goalNames = <String>{
      for (final t in tasks)
        if (s(t['goal_name']).isNotEmpty) s(t['goal_name']),
    }.toList();
    final showHeader =
        widget.isTeam && (deptName.isNotEmpty || goalNames.isNotEmpty);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = ColoredBox(
        color: palette.page,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: tasks.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    AppEmptyState(
                      title: _error ?? l.t('Hakuna kazi', 'No tasks'),
                      subtitle: _error != null
                          ? null
                          : widget.isTeam
                          ? l.t(
                              'Malengo ya idara yataonekana hapa.',
                              'Department team goals will appear here.',
                            )
                          : _isDirectPath
                          ? l.t(
                              'Malengo yatakayoekwa kwako yataonekana hapa.',
                              'Tasks assigned to you will appear here.',
                            )
                          : null,
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  itemCount: tasks.length + (showHeader ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (showHeader && i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (deptName.isNotEmpty)
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.apartment_rounded,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        deptName,
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              for (final g in goalNames) ...[
                                SizedBox(height: deptName.isEmpty ? 0 : 8),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.track_changes_rounded,
                                      size: 16,
                                      color: palette.muted,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        g,
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: palette.text,
                                          height: 1.25,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    final t = tasks[showHeader ? i - 1 : i];
                    final isDirect =
                        t['is_direct'] == true || s(t['source']) == 'direct';
                    final status = s(t['status']).isEmpty
                        ? l.t('Inasubiri', 'Pending')
                        : s(t['status']);
                    final statusColor = _sgpmStatusColor(status);
                    final progressVal = double.tryParse(
                      '${t['progress'] ?? ''}',
                    );
                    final showProgress =
                        widget.isTeam || _isDirectPath || isDirect;
                    final meta = widget.isTeam
                        ? [
                            if (t['weight'] != null)
                              l.t(
                                'Uzito ${t['weight']}',
                                'Weight ${t['weight']}',
                              ),
                            if (t['member_task_count'] != null)
                              l.t(
                                '${t['member_task_count']} wanachama',
                                '${t['member_task_count']} members',
                              ),
                            if (t['remaining_weight'] != null)
                              l.t(
                                'Imebaki ${t['remaining_weight']}',
                                'Left ${t['remaining_weight']}',
                              ),
                          ].join(' · ')
                        : [
                            if (s(t['goal_name']).isNotEmpty) s(t['goal_name']),
                            if (t['weight'] != null)
                              l.t(
                                'Uzito ${t['weight']}',
                                'Weight ${t['weight']}',
                              ),
                            if (t['subtask_count'] != null)
                              l.t(
                                '${t['subtask_count']} kazi ndogo',
                                '${t['subtask_count']} subtasks',
                              ),
                            if (!showProgress &&
                                _formatGoalDeadline(
                                  s(t['deadline']),
                                  l,
                                ).isNotEmpty)
                              _formatGoalDeadline(s(t['deadline']), l),
                          ].join(' · ');

                    return _SgpmListCard(
                      leadingIcon: widget.isTeam
                          ? Icons.groups_rounded
                          : (isDirect
                                ? Icons.flag_circle_rounded
                                : Icons.flag_rounded),
                      leadingColor: widget.isTeam
                          ? _blue
                          : (isDirect ? _teal : AppColors.primary),
                      title: s(t['task_name']).isEmpty
                          ? s(t['kpi'])
                          : s(t['task_name']),
                      subtitle: meta,
                      statusText: showProgress ? '' : status,
                      statusColor: statusColor,
                      statusIcon: _sgpmStatusIcon(status),
                      progress: showProgress ? progressVal : null,
                      onTap: () =>
                          widget.isTeam ? _pickTeamAction(t) : _openTask(t),
                      trailing: widget.isTeam
                          ? IconButton(
                              onPressed: () => _pickTeamAction(t),
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.more_vert_rounded,
                                color: palette.muted,
                                size: 22,
                              ),
                            )
                          : Icon(
                              Icons.chevron_right_rounded,
                              color: palette.muted,
                              size: 22,
                            ),
                    );
                  },
                ),
        ),
      );
    }

    if (widget.embedded) return body;
    return AppScreenScaffold(
      title: title,
      subtitle: deptName.isEmpty ? null : deptName,
      body: body,
    );
  }
}

/// Direct / assigned task detail: subtasks, steps, submit.
class TeacherGoalTaskScreen extends StatefulWidget {
  final Map<String, dynamic> task;
  const TeacherGoalTaskScreen({super.key, required this.task});

  @override
  State<TeacherGoalTaskScreen> createState() => _TeacherGoalTaskScreenState();
}

class _TeacherGoalTaskScreenState extends State<TeacherGoalTaskScreen> {
  List<Map<String, dynamic>> _subtasks = const [];
  bool _loading = true;
  String? _error;

  bool get _isDirect =>
      widget.task['is_direct'] == true || s(widget.task['source']) == 'direct';

  int? get _taskId {
    if (_isDirect) {
      return asInt(widget.task['direct_task_id'] ?? widget.task['id']);
    }
    return asInt(widget.task['member_task_id'] ?? widget.task['id']);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final id = _taskId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'Missing task id';
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final rawPath = s(widget.task['subtasks_path']);
      late final Map<String, dynamic> res;
      if (rawPath.isNotEmpty) {
        final qIdx = rawPath.indexOf('?');
        var path = qIdx >= 0 ? rawPath.substring(0, qIdx) : rawPath;
        if (!path.startsWith('/')) path = '/$path';
        final query = <String, Object?>{'is_direct': _isDirect ? 1 : 0};
        if (qIdx >= 0) {
          for (final part in rawPath.substring(qIdx + 1).split('&')) {
            final kv = part.split('=');
            if (kv.length == 2 && kv[0].isNotEmpty) {
              query[kv[0]] = kv[1];
            }
          }
        }
        res = await context.read<TeacherApi>().page(path, query: query);
      } else {
        res = await context.read<TeacherApi>().page(
          '/goals/subtasks/$id',
          query: {'is_direct': _isDirect ? 1 : 0},
        );
      }
      if (!mounted) return;
      final data = res['data'] ?? res;
      setState(() {
        _subtasks = asMaps(
          data is Map ? (data['subtasks'] ?? data['items'] ?? data) : data,
        );
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _addSubtask() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final id = _taskId;
    if (id == null) return;
    final remaining = asInt(widget.task['remaining_subtask_weight']) ?? 100;
    final msg = await showSpecForm(
      context,
      title: l.t('Ongeza kazi ndogo', 'Add subtask'),
      submit: l.t('Hifadhi', 'Save'),
      fields: [
        FSpec('subtask_name', l.t('Jina', 'Name')),
        FSpec(
          'weight',
          l.t('Uzito (max $remaining)', 'Weight (max $remaining)'),
          type: FType.number,
          initial: '10',
        ),
        FSpec(
          'description',
          l.t('Maelezo', 'Description'),
          required: false,
          type: FType.multiline,
        ),
      ],
      onSubmit: (v, _) async {
        final body = <String, dynamic>{
          'subtasks': [
            {
              'subtask_name': s(v['subtask_name']),
              'weight': int.tryParse(s(v['weight'])) ?? 0,
              if (s(v['description']).isNotEmpty)
                'description': s(v['description']),
            },
          ],
        };
        if (_isDirect) {
          body['direct_task_id'] = id;
        } else {
          body['member_task_id'] = id;
        }
        final res = await api.send('/goals/subtask', body);
        return resultMessage(res, l.t('Imeongezwa', 'Added'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _addStep(int subtaskId) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final today = DateTime.now();
    final ymd =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final msg = await showSpecForm(
      context,
      title: l.t('Rekodi hatua', 'Record step'),
      submit: l.t('Hifadhi', 'Save'),
      fields: [
        FSpec('date', l.t('Tarehe', 'Date'), type: FType.date, initial: ymd),
        FSpec(
          'step_description',
          l.t('Maelezo ya hatua', 'Step description'),
          type: FType.multiline,
        ),
      ],
      onSubmit: (v, _) async {
        final res = await api.send('/goals/step', {
          'subtask_id': subtaskId,
          'steps': [
            {
              'date': s(v['date']),
              'step_description': s(v['step_description']),
            },
          ],
        });
        return resultMessage(res, l.t('Imehifadhiwa', 'Saved'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _submit(int subtaskId) async {
    final l = context.read<LocaleProvider>();
    // Let any action sheet finish closing before the confirm popup.
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    if (!await confirmDialog(
      context,
      l.t(
        'Ukikubali, kazi ndogo itatumwa kwa ukaguzi wa admin.',
        'If you continue, this subtask will be sent for admin review.',
      ),
      title: l.t('Wasilisha kwa ukaguzi?', 'Submit for review?'),
      cancelLabel: l.t('Hapana', "Don't Allow"),
      confirmLabel: l.t('Ndiyo', 'OK'),
    )) {
      return;
    }
    try {
      final res = await context.read<TeacherApi>().send(
        '/goals/subtask/$subtaskId/submit',
      );
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Imewasilishwa', 'Submitted')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _pickSubtaskAction(Map<String, dynamic> st) async {
    final l = context.read<LocaleProvider>();
    final sid = asInt(st['id'] ?? st['subtaskID'] ?? st['subtask_id']);
    if (sid == null) return;
    final canStep = st['can_add_steps'] != false;
    final canSubmit = st['can_submit'] == true;
    final actions = <({String id, String label, IconData icon, Color color})>[
      if (canStep)
        (
          id: 'step',
          label: l.t('Rekodi hatua', 'Record step'),
          icon: Icons.timeline_rounded,
          color: _blue,
        ),
      if (canSubmit)
        (
          id: 'submit',
          label: l.t('Wasilisha', 'Submit for review'),
          icon: Icons.send_rounded,
          color: _teal,
        ),
    ];
    if (actions.isEmpty) {
      showAppToast(context, l.t('Hakuna kitendo sasa', 'No actions available'), animate: false);
      return;
    }
    if (actions.length == 1) {
      if (actions.first.id == 'step') {
        await _addStep(sid);
      } else {
        await _submit(sid);
      }
      return;
    }
    final pick = await _goalsActionChooser(
      context: context,
      title: s(st['subtask_name'] ?? st['title'] ?? st['name']),
      actions: actions,
    );
    if (!mounted || pick == null) return;
    if (pick == 'step') await _addStep(sid);
    if (pick == 'submit') await _submit(sid);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = s(widget.task['task_name']).isEmpty
        ? l.t('Kazi', 'Task')
        : s(widget.task['task_name']);
    // Direct Goals: only show add when API explicitly allows.
    final canAdd = _isDirect
        ? widget.task['can_add_subtasks'] == true
        : widget.task['can_add_subtasks'] != false;
    final progressVal = double.tryParse('${widget.task['progress'] ?? ''}');

    return AppScreenScaffold(
      title: title,
      subtitle: s(widget.task['goal_name']).isEmpty
          ? null
          : s(widget.task['goal_name']),
      floatingActionButton: canAdd
          ? FloatingActionButton.extended(
              onPressed: _addSubtask,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded, color: Colors.white),
              label: Text(l.t('Kazi ndogo', 'Subtask')),
            )
          : null,
      body: _loading
          ? const SkeletonList()
          : _error != null && _subtasks.isEmpty
          ? AppEmptyState(
              title: _error!,
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : ColoredBox(
              color: palette.page,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border, width: 0.8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (widget.task['weight'] != null)
                                l.t(
                                  'Uzito ${widget.task['weight']}',
                                  'Weight ${widget.task['weight']}',
                                ),
                              if (widget.task['subtask_count'] != null)
                                l.t(
                                  '${widget.task['subtask_count']} kazi ndogo',
                                  '${widget.task['subtask_count']} subtasks',
                                ),
                              if (widget.task['remaining_subtask_weight'] !=
                                  null)
                                l.t(
                                  'Imebaki ${widget.task['remaining_subtask_weight']}',
                                  'Left ${widget.task['remaining_subtask_weight']}',
                                ),
                            ].where((e) => e.isNotEmpty).join(' · '),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: palette.muted,
                            ),
                          ),
                          if (progressVal != null) ...[
                            const SizedBox(height: 12),
                            _GoalsProgressBar(percent: progressVal, height: 12),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l.t('Kazi ndogo', 'Subtasks'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_subtasks.isEmpty)
                      AppEmptyState(
                        title: l.t('Hakuna kazi ndogo', 'No subtasks'),
                      )
                    else
                      for (final st in _subtasks) ...[
                        Builder(
                          builder: (_) {
                            final status = s(st['status']);
                            final tone = _sgpmStatusColor(status);
                            return _SgpmListCard(
                              leadingIcon:
                                  Icons.subdirectory_arrow_right_rounded,
                              leadingColor: _blue,
                              title: s(
                                st['subtask_name'] ?? st['title'] ?? st['name'],
                              ),
                              subtitle: [
                                if (st['weight'] != null ||
                                    st['weight_percentage'] != null)
                                  l.t(
                                    'Uzito ${st['weight'] ?? st['weight_percentage']}',
                                    'Weight ${st['weight'] ?? st['weight_percentage']}',
                                  ),
                              ].join(' · '),
                              statusText: status.isEmpty
                                  ? l.t('Inasubiri', 'Pending')
                                  : status,
                              statusColor: tone,
                              statusIcon: _sgpmStatusIcon(status),
                              onTap: () => _pickSubtaskAction(st),
                              trailing: IconButton(
                                onPressed: () => _pickSubtaskAction(st),
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  color: palette.muted,
                                  size: 22,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                  ],
                ),
              ),
            ),
    );
  }
}

/// HOD team progress + review.
class TeacherTeamProgressScreen extends StatefulWidget {
  final int taskId;
  final Map<String, dynamic>? seed;
  const TeacherTeamProgressScreen({super.key, required this.taskId, this.seed});

  @override
  State<TeacherTeamProgressScreen> createState() =>
      _TeacherTeamProgressScreenState();
}

class _TeacherTeamProgressScreenState extends State<TeacherTeamProgressScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      // Prefer website view-task path; aliases: /goals/hod/tasks/{id}, /goals/team/{id}.
      final res = await context.read<TeacherApi>().page(
        '/goals/hod/view-task/${widget.taskId}',
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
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

  Future<void> _review(int memberTaskId) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    try {
      final res = await api.page(
        '/goals/subtasks/$memberTaskId',
        query: {'role': 'hod'},
      );
      if (!mounted) return;
      final list = asMaps(
        (res['data'] is Map)
            ? (res['data']['subtasks'] ?? res['data']['items'] ?? res['data'])
            : (res['data'] ?? res),
      );
      final pending = list
          .where(
            (row) =>
                row['status'].toString().toLowerCase().contains('submit') ||
                row['can_review'] == true ||
                row['pending_review'] == true,
          )
          .toList();
      final pool = pending.isEmpty ? list : pending;
      if (pool.isEmpty) {
        showAppToast(context, l.t('Hakuna ya kukagua', 'Nothing to review'), animate: false);
        return;
      }
      final pick = await pickFromSheet(
        context: context,
        title: l.t('Chagua kazi ndogo', 'Choose subtask'),
        options: [
          for (final row in pool)
            AppPickerOption(
              id: '${asInt(row['id'] ?? row['subtaskID']) ?? ''}',
              label: s(row['subtask_name'] ?? row['title'] ?? row['name']),
              subtitle: s(row['status']),
            ),
        ],
      );
      if (pick == null || !mounted) return;
      final action = await _goalsActionChooser(
        context: context,
        title: l.t('Kagua kazi ndogo', 'Review subtask'),
        actions: [
          (
            id: 'Approve',
            label: l.t('Idhinisha', 'Approve'),
            icon: Icons.check_circle_rounded,
            color: _green,
          ),
          (
            id: 'Reject',
            label: l.t('Kataa', 'Reject'),
            icon: Icons.cancel_rounded,
            color: AppColors.error,
          ),
          (
            id: 'reset',
            label: l.t('Weka upya alama', 'Reset marks'),
            icon: Icons.restart_alt_rounded,
            color: context.palette.muted,
          ),
        ],
      );
      if (action == null || !mounted) return;
      final sid = int.tryParse(pick.id);
      if (sid == null) return;
      if (action == 'reset') {
        final r = await api.send('/goals/review/reset-marks/$sid');
        if (!mounted) return;
        showAppToast(context, resultMessage(r, l.t('Imewekwa upya', 'Reset')));
        _load();
        return;
      }
      final body = <String, dynamic>{'id': sid, 'action': action};
      if (action == 'Approve') {
        final marks = await showSpecForm(
          context,
          title: l.t('Alama', 'Marks'),
          submit: l.t('Idhinisha', 'Approve'),
          fields: [FSpec('marks', l.t('Alama', 'Marks'), type: FType.number)],
          onSubmit: (v, _) async => s(v['marks']),
        );
        if (marks == null) return;
        body['marks'] = int.tryParse(marks) ?? 0;
      }
      final r = await api.send('/goals/review/approve-subtask', body);
      if (!mounted) return;
      showAppToast(context, resultMessage(r, l.t('Imekamilika', 'Done')));
      _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final seed = widget.seed ?? const <String, dynamic>{};
    final title = s(_data?['task_name']).isEmpty
        ? (s(seed['task_name']).isEmpty
              ? l.t('Maendeleo', 'Progress')
              : s(seed['task_name']))
        : s(_data?['task_name']);
    final members = asMaps(_data?['member_tasks'])
        .where((row) => row['can_review'] != false)
        .toList();
    final weight = _data?['weight'] ?? seed['weight'];
    final progress = _data?['progress'] ?? seed['progress'];
    final goalName = s(_data?['goal_name'] ?? seed['goal_name']);
    final status = s(_data?['status'] ?? seed['status']);

    return AppScreenScaffold(
      title: title,
      subtitle: goalName.isEmpty ? null : goalName,
      body: _loading && _data == null
          ? const SkeletonList()
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              onAction: _load,
              actionLabel: l.t('Jaribu tena', 'Try again'),
            )
          : ColoredBox(
              color: palette.page,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border, width: 0.8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (weight != null)
                                l.t('Uzito $weight', 'Weight $weight'),
                              if (progress != null) '${progress}%',
                              if (status.isNotEmpty) status,
                              l.t(
                                '${members.length} wanachama',
                                '${members.length} members',
                              ),
                            ].join(' · '),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l.t('Kazi za wanachama', 'Member tasks'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (members.isEmpty)
                      AppEmptyState(
                        title: l.t(
                          'Hakuna kazi zilizowekwa',
                          'No delegated tasks yet',
                        ),
                        subtitle: l.t(
                          'Tumia Delegate kwenye orodha ya Team Goals.',
                          'Use Delegate from the Team Goals list.',
                        ),
                      )
                    else
                      for (final m in members) ...[
                        Builder(
                          builder: (_) {
                            final mid = asInt(m['id'] ?? m['member_task_id']);
                            final pending =
                                asInt(m['pending_review_count']) ?? 0;
                            final mStatus = s(m['status']).isEmpty
                                ? (pending > 0
                                      ? l.t(
                                          'Inasubiri ukaguzi',
                                          'Pending review',
                                        )
                                      : l.t('Inaendelea', 'In progress'))
                                : s(m['status']);
                            final mColor = pending > 0
                                ? _orange
                                : _sgpmStatusColor(mStatus);
                            return _SgpmListCard(
                              leadingIcon: Icons.person_rounded,
                              leadingColor: _blue,
                              title: s(
                                m['member_name'] ?? m['name'] ?? m['task_name'],
                              ),
                              subtitle: [
                                if (s(m['task_name']).isNotEmpty &&
                                    s(m['member_name']).isNotEmpty)
                                  s(m['task_name']),
                                if (m['weight'] != null)
                                  l.t(
                                    'Uzito ${m['weight']}',
                                    'Weight ${m['weight']}',
                                  ),
                                if (m['progress'] != null) '${m['progress']}%',
                                if (pending > 0)
                                  l.t('Inasubiri $pending', '$pending pending'),
                              ].join(' · '),
                              statusText: mStatus,
                              statusColor: mColor,
                              statusIcon: pending > 0
                                  ? Icons.rate_review_rounded
                                  : _sgpmStatusIcon(mStatus),
                              onTap: () {
                                if (mid == null) {
                                  showAppToast(
                                    context,
                                    l.t(
                                      'Hakuna ya kukagua sasa',
                                      'Nothing to review right now',
                                    ),
                                    animate: false,
                                  );
                                  return;
                                }
                                _review(mid);
                              },
                            );
                          },
                        ),
                      ],
                  ],
                ),
              ),
            ),
    );
  }
}

const _sgpmRed = Color(0xFFC62828);

Color _sgpmStatusColor(String status) {
  final t = status.trim().toLowerCase();
  if (t.contains('complet') ||
      t.contains('approv') ||
      t.contains('excell') ||
      t.contains('good') ||
      t.contains('done')) {
    return _green;
  }
  if (t.contains('reject') ||
      t.contains('overdue') ||
      t.contains('poor') ||
      t.contains('fail')) {
    return _sgpmRed;
  }
  if (t.contains('submit') || t.contains('review') || t.contains('pend')) {
    return _orange;
  }
  return _blue;
}

IconData _sgpmStatusIcon(String status) {
  final t = status.trim().toLowerCase();
  if (t.contains('complet') ||
      t.contains('approv') ||
      t.contains('excell') ||
      t.contains('done')) {
    return Icons.check_circle_rounded;
  }
  if (t.contains('reject') || t.contains('overdue') || t.contains('fail')) {
    return Icons.cancel_rounded;
  }
  return Icons.schedule_rounded;
}

/// Clean mobile card matching the unified ShuleXpert list style:
/// 52x52 soft-tinted icon box | bold title, muted subtitle, colored status row | 3-dot action.
/// Simple bottom chooser (no search) — action buttons only.
Future<String?> _goalsActionChooser({
  required BuildContext context,
  required String title,
  required List<({String id, String label, IconData icon, Color color})>
  actions,
}) {
  if (actions.isEmpty) return Future.value(null);
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final palette = ctx.palette;
      final bottom = MediaQuery.of(ctx).padding.bottom;
      return Container(
        decoration: BoxDecoration(
          color: palette.card,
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
                color: palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: palette.text,
                ),
              ),
            ),
            Divider(height: 1, color: palette.border),
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 56, color: palette.border),
              ListTile(
                leading: Icon(actions[i].icon, color: actions[i].color),
                title: Text(
                  actions[i].label,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, actions[i].id),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                minVerticalPadding: 16,
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      );
    },
  );
}

/// Striped orange pill progress bar (track + fill + tip marker).
class _GoalsProgressBar extends StatelessWidget {
  final double percent;
  final double height;
  final bool showLabel;

  const _GoalsProgressBar({
    required this.percent,
    this.height = 12,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final pct = percent.clamp(0.0, 100.0);
    final label = pct == pct.roundToDouble()
        ? '${pct.toStringAsFixed(0)}%'
        : '${pct.toStringAsFixed(1)}%';
    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final trackW = constraints.maxWidth;
              final fillW = (trackW * (pct / 100)).clamp(0.0, trackW);
              final tipLeft = (fillW - 7).clamp(0.0, trackW - 14);
              return SizedBox(
                height: height + 10,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: height,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(height),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFFF5F6F8), Color(0xFFE4E6EB)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(height),
                            child: SizedBox(
                              width: fillW <= 0
                                  ? 0
                                  : (fillW < height
                                        ? fillW
                                        : fillW.clamp(height, trackW)),
                              height: height,
                              child: const CustomPaint(
                                painter: _OrangeStripePainter(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (pct > 0)
                      Positioned(
                        left: tipLeft,
                        top: 0,
                        child: CustomPaint(
                          size: const Size(14, 9),
                          painter: _ProgressTipPainter(
                            color: const Color(0xFFEF6C00),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        if (showLabel) ...[
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFFEF6C00),
            ),
          ),
        ],
      ],
    );
  }
}

class _OrangeStripePainter extends CustomPainter {
  const _OrangeStripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final fill = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFE65100), Color(0xFFFF9800), Color(0xFFFFB74D)],
      ).createShader(rect);
    canvas.drawRect(rect, fill);

    final stripe = Paint()
      ..color = const Color(0xFFFFE0B2).withValues(alpha: 0.45)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    const gap = 11.0;
    for (double x = -size.height; x < size.width + size.height; x += gap) {
      canvas.drawLine(
        Offset(x, size.height + 2),
        Offset(x + size.height + 2, -2),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ProgressTipPainter extends CustomPainter {
  final Color color;
  const _ProgressTipPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ProgressTipPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SgpmListCard extends StatelessWidget {
  final IconData leadingIcon;
  final Color leadingColor;
  final String title;
  final String subtitle;
  final String statusText;
  final Color statusColor;
  final IconData statusIcon;
  final VoidCallback onTap;
  final Widget? trailing;
  final double? progress;

  const _SgpmListCard({
    required this.leadingIcon,
    required this.leadingColor,
    required this.title,
    required this.subtitle,
    required this.statusText,
    required this.statusColor,
    required this.statusIcon,
    required this.onTap,
    this.trailing,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pct = (progress ?? 0).clamp(0.0, 100.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 6, 13),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: leadingColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(leadingIcon, color: leadingColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? '—' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                          height: 1.2,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: palette.muted,
                            height: 1.2,
                          ),
                        ),
                      ],
                      if (progress != null) ...[
                        const SizedBox(height: 8),
                        _GoalsProgressBar(percent: pct, height: 10),
                      ] else if (statusText.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(statusIcon, size: 15, color: statusColor),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                statusText,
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
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                trailing ??
                    IconButton(
                      onPressed: onTap,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: palette.muted,
                        size: 22,
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// SGPM My Tasks — supports all Staff & Teacher SGPM endpoints:
/// GET/POST /sgpm/tasks, /sgpm/tasks/{id}/submit, /sgpm/tasks/{id}/evaluate,
/// POST /sgpm/subtasks, /sgpm/subtasks/{id}/submit|approve|reject.
class TeacherSgpmScreen extends StatefulWidget {
  final bool embedded;
  const TeacherSgpmScreen({super.key, this.embedded = false});

  @override
  State<TeacherSgpmScreen> createState() => _TeacherSgpmScreenState();
}

class _TeacherSgpmScreenState extends State<TeacherSgpmScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page('/sgpm/tasks');
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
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

  Future<void> _assign() async {
    if (!await confirmAction(
      context,
      sw: 'Kabidhi kazi hii?',
      en: 'Assign this task?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final plans = asMaps(_data?['action_plans']);
    final assignees = asMaps(_data?['assignees']);
    if (plans.isEmpty || assignees.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna data ya kuweka kazi', 'Missing assign data'),
        error: true,
      );
      return;
    }
    final plan = await pickFromSheet(
      context: context,
      title: l.t('Action plan', 'Action plan'),
      options: [
        for (final p in plans)
          AppPickerOption(
            id: '${asInt(p['action_planID'] ?? p['id']) ?? ''}',
            label: s(p['title'] ?? p['name'] ?? p['action_plan']),
          ),
      ],
    );
    if (plan == null || !mounted) return;
    final who = await pickFromSheet(
      context: context,
      title: l.t('Mteule', 'Assignee'),
      options: [
        for (final a in assignees)
          AppPickerOption(
            id: '${asInt(a['userID'] ?? a['id']) ?? ''}',
            label: s(a['name'] ?? a['full_name']),
          ),
      ],
    );
    if (who == null || !mounted) return;
    final today = DateTime.now().add(const Duration(days: 14));
    final due =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final msg = await showSpecForm(
      context,
      title: l.t('Weka kazi', 'Assign task'),
      submit: l.t('Weka', 'Assign'),
      fields: [
        FSpec('kpi', l.t('KPI', 'KPI')),
        FSpec(
          'weight',
          l.t('Uzito', 'Weight'),
          type: FType.number,
          initial: '10',
        ),
        FSpec(
          'due_date',
          l.t('Mwisho', 'Due date'),
          type: FType.date,
          initial: due,
        ),
      ],
      onSubmit: (v, _) async {
        final res = await api.send('/sgpm/tasks', {
          'action_planID': int.tryParse(plan.id),
          'assigned_to': int.tryParse(who.id),
          'kpi': s(v['kpi']),
          'weight': int.tryParse(s(v['weight'])) ?? 0,
          'due_date': s(v['due_date']),
        });
        return resultMessage(res, l.t('Imewekwa', 'Assigned'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _submitTask(int taskId) async {
    final l = context.read<LocaleProvider>();
    final msg = await showSpecForm(
      context,
      title: l.t('Wasilisha Maendeleo', 'Submit Progress'),
      submit: l.t('Wasilisha', 'Submit'),
      fields: [
        FSpec(
          'progress',
          l.t('Asilimia ya maendeleo (0-100)', 'Progress % (0-100)'),
          type: FType.number,
          required: false,
          initial: '100',
        ),
        FSpec(
          'remarks',
          l.t('Maelezo ya utekelezaji', 'Progress remarks'),
          type: FType.multiline,
          required: false,
        ),
      ],
      onSubmit: (v, _) async {
        final progress = int.tryParse(s(v['progress']));
        final remarks = s(v['remarks']);
        final res = await context.read<TeacherApi>().send(
          '/sgpm/tasks/$taskId/submit',
          {
            'progress': ?progress,
            if (remarks.isNotEmpty) ...{
              'remarks': remarks,
              'notes': remarks,
              'completion_notes': remarks,
            },
          },
        );
        return resultMessage(res, l.t('Imewasilishwa', 'Progress submitted'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _evaluateTask(int taskId, int maxScore) async {
    final l = context.read<LocaleProvider>();
    final msg = await showSpecForm(
      context,
      title: l.t('Tathmini Kazi', 'Evaluate Task'),
      submit: l.t('Hifadhi', 'Save'),
      fields: [
        FSpec(
          'score',
          l.t('Alama (max $maxScore)', 'Score (max $maxScore)'),
          type: FType.number,
        ),
        FSpec(
          'hod_comments',
          l.t('Maoni ya HOD', 'HOD comments'),
          type: FType.multiline,
          required: false,
        ),
      ],
      onSubmit: (v, _) async {
        final score = int.tryParse(s(v['score'])) ?? 0;
        final comments = s(v['hod_comments']);
        final res = await context.read<TeacherApi>().send(
          '/sgpm/tasks/$taskId/evaluate',
          {
            'score': score,
            'achieved_score': score,
            if (comments.isNotEmpty) 'hod_comments': comments,
          },
        );
        return resultMessage(res, l.t('Imetathminiwa', 'Task evaluated'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _addSubtask(int taskId, int maxWeight) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final today = DateTime.now().add(const Duration(days: 7));
    final due =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final msg = await showSpecForm(
      context,
      title: l.t('Ongeza kazi ndogo', 'Add subtask'),
      submit: l.t('Hifadhi', 'Save'),
      fields: [
        FSpec('title', l.t('Kichwa', 'Title')),
        FSpec(
          'weight_percentage',
          l.t('Uzito % (max $maxWeight)', 'Weight % (max $maxWeight)'),
          type: FType.number,
          initial: '5',
        ),
        FSpec(
          'due_date',
          l.t('Mwisho', 'Due date'),
          type: FType.date,
          initial: due,
        ),
        FSpec(
          'description',
          l.t('Maelezo', 'Description'),
          required: false,
          type: FType.multiline,
        ),
      ],
      onSubmit: (v, _) async {
        final res = await api.send('/sgpm/subtasks', {
          'taskID': taskId,
          'title': s(v['title']),
          'weight_percentage': int.tryParse(s(v['weight_percentage'])) ?? 1,
          'due_date': s(v['due_date']),
          if (s(v['description']).isNotEmpty)
            'description': s(v['description']),
        });
        return resultMessage(res, l.t('Imeongezwa', 'Added'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _submitSubtask(int id) async {
    final l = context.read<LocaleProvider>();
    try {
      final res = await context.read<TeacherApi>().send(
        '/sgpm/subtasks/$id/submit',
      );
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Imewasilishwa', 'Submitted')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _approveSubtask(int id, int maxScore) async {
    final l = context.read<LocaleProvider>();
    final msg = await showSpecForm(
      context,
      title: l.t('Idhinisha', 'Approve'),
      submit: l.t('Idhinisha', 'Approve'),
      fields: [
        FSpec(
          'achieved_score',
          l.t('Alama (max $maxScore)', 'Score (max $maxScore)'),
          type: FType.number,
        ),
        FSpec(
          'hod_comments',
          l.t('Maoni', 'Comments'),
          required: false,
          type: FType.multiline,
        ),
      ],
      onSubmit: (v, _) async {
        final res = await context.read<TeacherApi>().send(
          '/sgpm/subtasks/$id/approve',
          {
            'achieved_score': int.tryParse(s(v['achieved_score'])) ?? 0,
            if (s(v['hod_comments']).isNotEmpty)
              'hod_comments': s(v['hod_comments']),
          },
        );
        return resultMessage(res, l.t('Imeidhinishwa', 'Approved'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _rejectSubtask(int id) async {
    final l = context.read<LocaleProvider>();
    final msg = await showSpecForm(
      context,
      title: l.t('Kataa Kazi Ndogo', 'Reject Subtask'),
      submit: l.t('Kataa', 'Reject'),
      fields: [
        FSpec(
          'hod_comments',
          l.t('Sababu ya kukataa', 'Rejection reason'),
          type: FType.multiline,
        ),
      ],
      onSubmit: (v, _) async {
        final reason = s(v['hod_comments']);
        final res = await context.read<TeacherApi>().send(
          '/sgpm/subtasks/$id/reject',
          {'hod_comments': reason, 'reason': reason},
        );
        return resultMessage(res, l.t('Imekataliwa', 'Rejected'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  void _openTaskSheet(Map<String, dynamic> task, {required bool isHod}) {
    final l = context.read<LocaleProvider>();
    final palette = context.palette;
    final tid = asInt(task['taskID'] ?? task['id']);
    final kpi = s(task['kpi']);
    final status = s(task['status']);
    final weight = asInt(task['weight']) ?? 100;
    final score = task['total_score'];
    final progress = task['progress'];
    final due = s(task['due_date']);
    final subs = asMaps(task['subtasks']);
    final tone = _sgpmStatusColor(status);

    final canSubmit =
        tid != null &&
        (task['can_submit'] == true ||
            (!status.toLowerCase().contains('complet') &&
                !status.toLowerCase().contains('approv')));
    final canManageSubs =
        tid != null && (task['can_manage_subtasks'] == true || isHod);
    final canEvaluate = tid != null && (task['can_evaluate'] == true || isHod);

    final detailRows = <(String, String, Color?)>[
      if (status.isNotEmpty) (l.t('Hali', 'Status'), status, tone),
      if (due.isNotEmpty) (l.t('Tarehe ya mwisho', 'Due date'), due, null),
      if (task['weight'] != null)
        (l.t('Uzito', 'Weight'), '${task['weight']}%', null),
      if (score != null) (l.t('Alama', 'Score'), '$score', _green),
      if (progress != null) (l.t('Maendeleo', 'Progress'), '$progress%', _teal),
    ];

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        return Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.86,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 10, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.t('Maelezo ya Kazi', 'Task Details'),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: palette.text,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close_rounded, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(20, 6, 20, 20 + pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          kpi.isEmpty ? l.t('Kazi', 'Task') : kpi,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: palette.text,
                            height: 1.35,
                          ),
                        ),
                        if (detailRows.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Container(
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: palette.border,
                                width: 0.8,
                              ),
                            ),
                            child: Column(
                              children: [
                                for (var i = 0; i < detailRows.length; i++) ...[
                                  if (i > 0)
                                    Divider(
                                      height: 1,
                                      indent: 14,
                                      endIndent: 14,
                                      color: palette.border,
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          detailRows[i].$1,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: palette.muted,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          detailRows[i].$2,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color:
                                                detailRows[i].$3 ??
                                                palette.text,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (subs.isNotEmpty || canManageSubs) ...[
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Text(
                                subs.isEmpty
                                    ? l.t('Kazi Ndogo', 'Subtasks')
                                    : '${l.t('Kazi Ndogo', 'Subtasks')} (${subs.length})',
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: palette.text,
                                ),
                              ),
                              const Spacer(),
                              if (canManageSubs)
                                TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _addSubtask(tid, weight);
                                  },
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                  ),
                                  icon: const Icon(Icons.add_rounded, size: 17),
                                  label: Text(
                                    l.t('Ongeza', 'Add'),
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (subs.isEmpty)
                            Text(
                              l.t(
                                'Hakuna kazi ndogo bado.',
                                'No subtasks yet.',
                              ),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                color: palette.muted,
                              ),
                            )
                          else
                            for (final st in subs)
                              _buildSubtaskItem(ctx, st, isHod: isHod),
                        ],
                        if (canSubmit || canEvaluate) ...[
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              if (canEvaluate)
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: OutlinedButton(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _evaluateTask(tid, weight);
                                      },
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.primary,
                                        side: const BorderSide(
                                          color: AppColors.primary,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        l.t('Tathmini', 'Evaluate'),
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (canEvaluate && canSubmit)
                                const SizedBox(width: 10),
                              if (canSubmit)
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: FilledButton(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _submitTask(tid);
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        l.t('Wasilisha', 'Submit Progress'),
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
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
      },
    );
  }

  Widget _buildSubtaskItem(
    BuildContext sheetCtx,
    Map<String, dynamic> st, {
    required bool isHod,
  }) {
    final l = context.read<LocaleProvider>();
    final palette = context.palette;
    final sid = asInt(st['subtaskID'] ?? st['id']);
    final stStatus = s(st['status']);
    final stTone = _sgpmStatusColor(stStatus);
    final maxScore = asInt(st['weight_percentage']) ?? 100;
    final canSubSubmit = st['can_submit'] == true && sid != null;
    final canSubApprove = st['can_approve'] == true && sid != null;
    final canSubReject =
        (st['can_reject'] == true || (isHod && st['can_approve'] == true)) &&
        sid != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s(st['title']).isEmpty ? '—' : s(st['title']),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              if (stStatus.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  stStatus,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: stTone,
                  ),
                ),
              ],
            ],
          ),
          if (st['weight_percentage'] != null ||
              s(st['due_date']).isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              [
                if (st['weight_percentage'] != null)
                  '${st['weight_percentage']}%',
                if (s(st['due_date']).isNotEmpty) s(st['due_date']),
              ].join(' · '),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11.5,
                color: palette.muted,
              ),
            ),
          ],
          if (canSubSubmit || canSubApprove || canSubReject) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (canSubSubmit)
                  _SheetMiniAction(
                    label: l.t('Wasilisha', 'Submit'),
                    color: AppColors.primary,
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _submitSubtask(sid);
                    },
                  ),
                if (canSubApprove) ...[
                  if (canSubSubmit) const SizedBox(width: 8),
                  _SheetMiniAction(
                    label: l.t('Idhinisha', 'Approve'),
                    color: _green,
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _approveSubtask(sid, maxScore);
                    },
                  ),
                ],
                if (canSubReject) ...[
                  if (canSubSubmit || canSubApprove) const SizedBox(width: 8),
                  _SheetMiniAction(
                    label: l.t('Kataa', 'Reject'),
                    color: _sgpmRed,
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _rejectSubtask(sid);
                    },
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final isHod = _data?['is_hod'] == true;
    final tasks = asMaps(_data?['tasks']);
    final title = s(_data?['title']).isEmpty
        ? l.t('Kazi zangu (SGPM)', 'My Tasks (SGPM)')
        : s(_data?['title']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        onAction: _load,
        actionLabel: l.t('Jaribu tena', 'Try again'),
      );
    } else if (tasks.isEmpty) {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
          children: [
            AppEmptyState(
              title: l.t('Hakuna kazi za SGPM', 'No SGPM tasks'),
              subtitle: l.t(
                'Kazi utakazopangiwa zitaonekana hapa.',
                'Assigned SGPM tasks will appear here.',
              ),
            ),
          ],
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 12, 16, isHod ? 96 : 28),
          itemCount: tasks.length,
          itemBuilder: (_, i) {
            final t = tasks[i];
            final status = s(t['status']);
            final tone = _sgpmStatusColor(status);
            final due = s(t['due_date']);
            final subtitle = due.isNotEmpty
                ? '${l.t('Mwisho', 'Due')} $due'
                : (t['weight'] != null
                      ? '${l.t('Uzito', 'Weight')} ${t['weight']}%'
                      : '');
            final statusLine = [
              if (status.isNotEmpty) status,
              if (t['total_score'] != null) '${t['total_score']}%',
            ].join(' · ');

            return _SgpmListCard(
              leadingIcon: Icons.checklist_rounded,
              leadingColor: AppColors.primary,
              title: s(t['kpi']),
              subtitle: subtitle,
              statusText: statusLine,
              statusColor: tone,
              statusIcon: _sgpmStatusIcon(status),
              onTap: () => _openTaskSheet(t, isHod: isHod),
            );
          },
        ),
      );
    }

    final wrapped = ColoredBox(color: palette.page, child: body);

    if (widget.embedded) {
      return Stack(
        children: [
          wrapped,
          if (isHod)
            Positioned(
              right: 14,
              bottom: 14,
              child: FloatingActionButton.small(
                onPressed: _assign,
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                child: const Icon(
                  Icons.person_add_alt_1_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      );
    }

    return AppScreenScaffold(
      title: title,
      actions: [
        if (!context.watch<AuthProvider>().isTeacher ||
            context.watch<TeacherProvider>().hasScorecard)
          IconButton(
            tooltip: l.t('Alama za utendaji', 'Scorecard'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const TeacherScorecardScreen(),
              ),
            ),
            icon: const Icon(Icons.insights_rounded, color: Colors.white),
          ),
      ],
      floatingActionButton: isHod
          ? FloatingActionButton.extended(
              onPressed: _assign,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(
                Icons.person_add_alt_1_rounded,
                color: Colors.white,
                size: 20,
              ),
              label: Text(
                l.t('Weka kazi', 'Assign'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          : null,
      body: wrapped,
    );
  }
}

class _SheetMiniAction extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SheetMiniAction({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// Mitered square progress-frame rate badge matching the crimson square score
/// style: 4 trapezoidal edges filled clockwise by score percentage, clean white
/// center, and bold percentage label.
class _SquareRateBadge extends StatelessWidget {
  final double? percent;
  final String text;
  final double size;
  final double borderWidth;
  final Color color;

  const _SquareRateBadge({
    required this.percent,
    required this.text,
    this.size = 56,
    this.borderWidth = 5.5,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pct = (percent ?? 0).clamp(0.0, 100.0);
    final fillBg = palette.isDark ? palette.card : Colors.white;
    final track = palette.isDark
        ? color.withValues(alpha: 0.18)
        : color.withValues(alpha: 0.14);

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SquareFramePainter(
          percent: pct,
          borderWidth: borderWidth,
          activeColor: color,
          midColor: color.withValues(alpha: 0.72),
          trackColor: track,
          centerColor: fillBg,
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(borderWidth + 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: size >= 64 ? 17 : 12.5,
                  fontWeight: FontWeight.w900,
                  color: color,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SquareFramePainter extends CustomPainter {
  final double percent;
  final double borderWidth;
  final Color activeColor;
  final Color midColor;
  final Color trackColor;
  final Color centerColor;

  _SquareFramePainter({
    required this.percent,
    required this.borderWidth,
    required this.activeColor,
    required this.midColor,
    required this.trackColor,
    required this.centerColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final b = borderWidth;

    // Clean center background
    canvas.drawRect(
      Rect.fromLTWH(b, b, w - b * 2, h - b * 2),
      Paint()..color = centerColor,
    );

    // 4 mitered trapezoidal sides: Top (0-25), Right (25-50), Bottom (50-75), Left (75-100)
    final sides = <Path>[
      // Top
      Path()
        ..moveTo(0, 0)
        ..lineTo(w, 0)
        ..lineTo(w - b, b)
        ..lineTo(b, b)
        ..close(),
      // Right
      Path()
        ..moveTo(w, 0)
        ..lineTo(w, h)
        ..lineTo(w - b, h - b)
        ..lineTo(w - b, b)
        ..close(),
      // Bottom
      Path()
        ..moveTo(w, h)
        ..lineTo(0, h)
        ..lineTo(b, h - b)
        ..lineTo(w - b, h - b)
        ..close(),
      // Left
      Path()
        ..moveTo(0, h)
        ..lineTo(0, 0)
        ..lineTo(b, b)
        ..lineTo(b, h - b)
        ..close(),
    ];

    for (var i = 0; i < 4; i++) {
      final start = i * 25.0;
      final end = (i + 1) * 25.0;
      final Color sideColor;
      if (percent >= end) {
        // Fully filled side — lead side rich crimson, next filled sides strong crimson
        sideColor = i == 0 ? activeColor : midColor;
      } else if (percent > start) {
        // Partially filled side — medium crimson
        sideColor = midColor;
      } else {
        // Unfilled side — soft light blush track
        sideColor = trackColor;
      }
      canvas.drawPath(sides[i], Paint()..color = sideColor);
    }
  }

  @override
  bool shouldRepaint(covariant _SquareFramePainter old) =>
      old.percent != percent ||
      old.activeColor != activeColor ||
      old.trackColor != trackColor ||
      old.centerColor != centerColor;
}

String _formatPercent(dynamic raw) {
  final n = double.tryParse('${raw ?? ''}');
  if (n == null) return '—';
  final formatted = n == n.roundToDouble()
      ? n.toStringAsFixed(0)
      : n.toStringAsFixed(1);
  return '$formatted%';
}

Color _standingColor(String standing, double? score) {
  final t = standing.trim().toLowerCase();
  if (t.contains('excell') || t.contains('good') || t.contains('outstand')) {
    return _green;
  }
  if (t.contains('need') ||
      t.contains('attent') ||
      t.contains('low') ||
      t.contains('poor')) {
    return _orange;
  }
  if (score != null) {
    if (score >= 75) return _green;
    if (score >= 50) return _orange;
    return _sgpmRed;
  }
  return AppColors.primary;
}

/// Performance scorecard — `GET /sgpm/performance/staff`.
class TeacherScorecardScreen extends StatefulWidget {
  final bool embedded;
  const TeacherScorecardScreen({super.key, this.embedded = false});

  @override
  State<TeacherScorecardScreen> createState() => _TeacherScorecardScreenState();
}

class _TeacherScorecardScreenState extends State<TeacherScorecardScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/sgpm/performance/staff',
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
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

  void _openTaskScoreSheet(Map<String, dynamic> t) {
    final l = context.read<LocaleProvider>();
    final palette = context.palette;
    final kpi = s(t['kpi']);
    final status = s(t['status']);
    final tone = _sgpmStatusColor(status);
    final rows = <(String, String, Color?)>[
      if (status.isNotEmpty) (l.t('Hali', 'Status'), status, tone),
      if (t['total_score'] != null)
        (
          l.t('Alama', 'Score'),
          _formatPercent(t['total_score']),
          AppColors.primary,
        ),
      if (t['weight'] != null)
        (l.t('Uzito', 'Weight'), '${t['weight']}%', null),
      if (s(t['due_date']).isNotEmpty)
        (l.t('Tarehe ya mwisho', 'Due date'), s(t['due_date']), null),
    ];

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        return Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + pad),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.t('Maelezo ya Alama', 'Score Details'),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, color: palette.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  kpi.isEmpty ? '—' : kpi,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                    height: 1.35,
                  ),
                ),
                if (rows.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: palette.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border, width: 0.8),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < rows.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 14,
                              endIndent: 14,
                              color: palette.border,
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  rows[i].$1,
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: palette.muted,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  rows[i].$2,
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: rows[i].$3 ?? palette.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = s(_data?['title']).isEmpty
        ? l.t('Alama za utendaji', 'Scorecard')
        : s(_data?['title']);
    final avg = _data?['avg_score'];
    final standing = s(_data?['standing']);
    final tasks = asMaps(_data?['tasks']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        onAction: _load,
        actionLabel: l.t('Jaribu tena', 'Try again'),
      );
    } else {
      final avgNum = double.tryParse('${avg ?? ''}');
      final standingTone = _standingColor(standing, avgNum);

      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border, width: 0.8),
              ),
              child: Row(
                children: [
                  _SquareRateBadge(
                    percent: avgNum,
                    text: _formatPercent(avg),
                    size: 70,
                    borderWidth: 6.5,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.t('WASTANI WA UTENDAJI', 'AVERAGE SCORE'),
                          style: TextStyle(
                            color: palette.muted,
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w700,
                            fontSize: 10.5,
                            letterSpacing: 0.5,
                          ),
                        ),
                        if (standing.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            standing,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: standingTone,
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          '${tasks.length} ${l.t('kazi zimepimwa', 'tasks scored')}',
                          style: TextStyle(
                            color: palette.muted,
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!widget.embedded) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const TeacherSgpmScreen(),
                        ),
                      ),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          l.t('Kazi', 'My Tasks'),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  l.t('Kazi za Hivi Karibuni', 'Recent Tasks'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: palette.text,
                  ),
                ),
                const Spacer(),
                if (tasks.isNotEmpty)
                  Text(
                    '${tasks.length}',
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: palette.muted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (tasks.isEmpty)
              AppEmptyState(title: l.t('Hakuna kazi', 'No tasks'))
            else
              for (final t in tasks)
                Builder(
                  builder: (_) {
                    final status = s(t['status']);
                    final tone = _sgpmStatusColor(status);
                    final due = s(t['due_date']);
                    final scoreVal = t['total_score'];
                    final scoreNum = double.tryParse('${scoreVal ?? ''}');

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: palette.card,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: palette.border, width: 0.8),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _openTaskScoreSheet(t),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
                            child: Row(
                              children: [
                                _SquareRateBadge(
                                  percent: scoreNum,
                                  text: _formatPercent(scoreVal),
                                  size: 48,
                                  borderWidth: 4.5,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s(t['kpi']).isEmpty ? '—' : s(t['kpi']),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                          color: palette.text,
                                          height: 1.2,
                                        ),
                                      ),
                                      if (due.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          '${l.t('Mwisho', 'Due')} $due',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color: palette.muted,
                                            height: 1.2,
                                          ),
                                        ),
                                      ],
                                      if (status.isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        Row(
                                          children: [
                                            Icon(
                                              _sgpmStatusIcon(status),
                                              size: 15,
                                              color: tone,
                                            ),
                                            const SizedBox(width: 5),
                                            Expanded(
                                              child: Text(
                                                status,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'Century Gothic',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: tone,
                                                  height: 1.2,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: palette.muted,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          ],
        ),
      );
    }

    final wrapped = ColoredBox(color: palette.page, child: body);
    if (widget.embedded) return wrapped;
    return AppScreenScaffold(title: title, body: wrapped);
  }
}
