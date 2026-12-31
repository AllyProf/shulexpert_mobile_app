import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/services/offline_attendance_queue.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

const _statuses = ['Present', 'Absent', 'Late', 'Excused'];

Color _statusColor(String v) {
  switch (v) {
    case 'Absent':
      return AppColors.error;
    case 'Late':
      return const Color(0xFFEF6C00);
    case 'Excused':
      return const Color(0xFF1565C0);
    default:
      return AppColors.success;
  }
}

String _statusLetter(String v) => v.isEmpty ? '-' : v[0];

String _normalize(String raw) {
  final v = raw.trim().toLowerCase();
  for (final st in _statuses) {
    if (st.toLowerCase() == v) return st;
  }
  return 'Present';
}

/// Collect attendance for one timetable session on one date.
class TeacherAttendanceScreen extends StatefulWidget {
  /// Session map from the sessions list plus `attendance_date`.
  final Map<String, dynamic> session;
  const TeacherAttendanceScreen({super.key, required this.session});

  @override
  State<TeacherAttendanceScreen> createState() =>
      _TeacherAttendanceScreenState();
}

class _TeacherAttendanceScreenState extends State<TeacherAttendanceScreen>
    with SingleTickerProviderStateMixin {
  late String _date;
  late final TabController _tabs;
  bool _loading = true;
  bool _saving = false;
  bool _isUpdate = false;
  bool _canCollect = true;
  bool _attendanceExists = false;
  String? _error;
  List<Map<String, dynamic>> _students = const [];
  final Map<int, String> _status = {};
  final Map<int, String> _remark = {};
  final Set<int> _editable = {};
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  int? get _sessionId =>
      asInt(widget.session['session_timetableID'] ?? widget.session['id']);

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _students;
    return _students.where((st) {
      final name = _studentName(st).toLowerCase();
      final id = '${asInt(st['studentID'] ?? st['id']) ?? ''}';
      return name.contains(q) || id.contains(q);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (_tabs.indexIsChanging) return;
      final wantUpdate = _tabs.index == 1;
      if (wantUpdate != _isUpdate) {
        setState(() => _isUpdate = wantUpdate);
        _load();
      }
    });
    final fromSession = s(
      widget.session['attendance_date'] ?? widget.session['date'],
    );
    _date = fromSession.isNotEmpty ? fromSession : _today();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _tabs.dispose();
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

  String _today() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  int get _present => _status.values.where((v) => v == 'Present').length;

  Future<void> _load() async {
    final id = _sessionId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'Missing session';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<TeacherApi>();
    try {
      // Probe collect endpoint for flags + roster.
      final res = await api.sessionStudents(id, _date);
      final data = asMap(res['data'] ?? res);
      final roster = asMaps(
        res['students'] ?? data['students'] ?? data['items'],
      );
      final exists =
          res['attendance_exists'] == true || data['attendance_exists'] == true;
      final canCollect =
          res['can_collect'] != false && data['can_collect'] != false;
      _attendanceExists = exists;
      _canCollect = canCollect;

      // Auto-switch to Update when collect is blocked / already collected.
      if ((!canCollect || exists) && !_isUpdate) {
        _isUpdate = true;
        if (_tabs.index != 1) _tabs.index = 1;
      }

      _status.clear();
      _remark.clear();
      _editable.clear();
      List<Map<String, dynamic>> list;

      if (_isUpdate) {
        final sv = await api.sessionAttendance(id, _date);
        final raw = sv['data'];
        final saved = raw is List
            ? asMaps(raw)
            : asMaps(
                asMap(raw)['attendance'] ??
                    asMap(raw)['records'] ??
                    sv['attendance'],
              );
        list = [
          for (final r in saved)
            {
              ...r,
              'name': s(r['student_name'] ?? r['name'] ?? r['full_name']),
              'can_mark': r['can_edit'] != false,
            },
        ];
        for (final r in list) {
          final sid = asInt(r['studentID'] ?? r['id']);
          if (sid == null) continue;
          _status[sid] = _normalize(s(r['status']));
          if (s(r['remark']).isNotEmpty) _remark[sid] = s(r['remark']);
          if (r['can_edit'] != false) _editable.add(sid);
        }
      } else {
        list = roster;
        for (final st in list) {
          final sid = asInt(st['studentID'] ?? st['id']);
          if (sid == null) continue;
          _status[sid] = _normalize(s(st['status'] ?? st['attendance_status']));
          if (s(st['remark']).isNotEmpty) _remark[sid] = s(st['remark']);
          if (st['can_mark'] != false) _editable.add(sid);
        }
      }

      if (!mounted) return;
      setState(() {
        _students = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  void _setStatus(int id, String v) {
    if (!_editable.contains(id)) return;
    HapticFeedback.selectionClick();
    setState(() => _status[id] = v);
  }

  void _markAll(String v) {
    HapticFeedback.lightImpact();
    setState(() {
      for (final k in _editable) {
        _status[k] = v;
      }
    });
  }

  Future<void> _editRemark(int id, String name) async {
    final locale = context.read<LocaleProvider>();
    final c = TextEditingController(text: _remark[id] ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: locale.t('Maelezo (hiari)', 'Remark (optional)'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(locale.t('Ghairi', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(locale.t('Hifadhi', 'Save')),
          ),
        ],
      ),
    );
    if (result != null) setState(() => _remark[id] = result);
  }

  Future<void> _save() async {
    final id = _sessionId;
    if (id == null || _status.isEmpty) return;
    final locale = context.read<LocaleProvider>();
    final present = _present;
    final ok = await confirmAction(
      context,
      sw: _isUpdate
          ? 'Sasisha mahudhurio? Wapo $present kati ya ${_status.length}.'
          : 'Hifadhi mahudhurio? Wapo $present kati ya ${_status.length}.',
      en: _isUpdate
          ? 'Update attendance? $present of ${_status.length} present.'
          : 'Save attendance? $present of ${_status.length} present.',
    );
    if (!ok) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final rows = [
        for (final e in _status.entries)
          {
            'studentID': e.key,
            'status': e.value,
            'remark': _remark[e.key] ?? '',
          },
      ];
      final res = await context.read<TeacherApi>().saveSessionAttendance(
        sessionId: id,
        date: _date,
        attendance: rows,
        isUpdate: _isUpdate,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final msg = s(res['message']);
      showAppToast(
        context,
        msg.isEmpty
            ? locale.t('Hudhurio limehifadhiwa', 'Attendance saved')
            : msg,
      );
      _isUpdate = true;
      // Flush any previously queued offline saves.
      unawaited(
        OfflineAttendanceQueue.instance.flush(context.read<TeacherApi>()),
      );
      if (context.canPop()) context.pop(true);
    } catch (e) {
      if (!mounted) return;
      if (isNetworkError(e)) {
        await OfflineAttendanceQueue.instance.enqueue(
          sessionId: id,
          date: _date,
          attendance: [
            for (final e in _status.entries)
              {
                'studentID': e.key,
                'status': e.value,
                'remark': _remark[e.key] ?? '',
              },
          ],
          isUpdate: _isUpdate,
        );
        if (!mounted) return;
        showAppToast(
          context,
          locale.t(
            'Hakuna intaneti — imewekwa kwenye foleni',
            'Offline — saved to queue for retry',
          ),
          animate: false,
        );
      } else if (mounted) {
        showAppToast(context, friendlyError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final subject = s(
      widget.session['subject_name'] ??
          widget.session['subject'] ??
          widget.session['subject_title'],
    );
    final klass = s(widget.session['class_name'] ?? widget.session['class']);
    final time = [
      s(widget.session['start_time']),
      s(widget.session['end_time']),
    ].where((e) => e.isNotEmpty).join(' – ');

    return AppScreenScaffold(
      title: subject.isEmpty ? locale.t('Hudhurio', 'Attendance') : subject,
      subtitle: [klass, time, _date].where((e) => e.isNotEmpty).join(' · '),
      actions: [
        IconButton(
          tooltip: locale.t('Tafuta', 'Search'),
          onPressed: _students.isEmpty ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: context.palette.card,
          ),
        ),
      ],
      bottomBar: _loading || _error != null || _students.isEmpty
          ? null
          : _SaveBar(
              saving: _saving,
              count: _present,
              total: _status.length,
              isUpdate: _isUpdate,
              onSave: _save,
            ),
      body: _loading
          ? const SkeletonList(count: 7)
          : _error != null
          ? AppEmptyState(
              title: _error!,
              imageHeight: 200,
              actionLabel: locale.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : Column(
              children: [
                Material(
                  color: context.palette.card,
                  child: TabBar(
                    controller: _tabs,
                    labelColor: AppColors.primary,
                    unselectedLabelColor: context.palette.muted,
                    indicatorColor: AppColors.primary,
                    tabs: [
                      Tab(text: locale.t('Kusanya', 'Collect')),
                      Tab(text: locale.t('Sasisha', 'Update')),
                    ],
                  ),
                ),
                if (!_canCollect && !_isUpdate)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Text(
                      _attendanceExists
                          ? locale.t(
                              'Mahudhurio yameshakusanywa — tumia Sasisha',
                              'Already collected — use Update',
                            )
                          : locale.t(
                              'Haiwezi kukusanya sasa',
                              'Cannot collect right now',
                            ),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: AppColors.warning,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (_students.isEmpty)
                  Expanded(
                    child: AppEmptyState(
                      title: locale.t('Hakuna wanafunzi', 'No students'),
                      subtitle: locale.t(
                        'Darasa hili halina wanafunzi kwa sasa.',
                        'This class has no students right now.',
                      ),
                    ),
                  )
                else ...[
                  if (_searchOpen)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        onChanged: (v) => setState(() => _query = v),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: locale.t(
                            'Tafuta jina la mwanafunzi…',
                            'Search student name…',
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
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                        ),
                      ),
                    ),
                  _Summary(
                    counts: {
                      for (final st in _statuses)
                        st: _status.values.where((v) => v == st).length,
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                    child: Row(
                      children: [
                        _Pill(
                          icon: Icons.date_range_rounded,
                          label: _date,
                          onTap: () async {
                            final d = await pickDateString(
                              context,
                              initial: _date,
                            );
                            if (d != null) {
                              setState(() => _date = d);
                              _load();
                            }
                          },
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _editable.isEmpty
                              ? null
                              : () => _markAll('Present'),
                          icon: const Icon(Icons.done_all_rounded, size: 18),
                          label: Text(
                            locale.t('Wote wapo', 'All present'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _filtered.isEmpty
                        ? Center(
                            child: Text(
                              locale.t(
                                'Hakuna mwanafunzi anayelingana',
                                'No matching students',
                              ),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                color: context.palette.muted,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
                            itemCount: _filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final st = _filtered[i];
                              final id = asInt(st['studentID'] ?? st['id']);
                              if (id == null) return const SizedBox.shrink();
                              final name = _studentName(st);
                              final locked = !_editable.contains(id);
                              return Opacity(
                                opacity: locked ? 0.45 : 1,
                                child: _StudentRow(
                                  name: name,
                                  status: _status[id] ?? 'Present',
                                  remark: _remark[id] ?? '',
                                  onStatus: locked
                                      ? (_) {}
                                      : (v) => _setStatus(id, v),
                                  onRemark: locked
                                      ? () {}
                                      : () => _editRemark(id, name),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _Summary extends StatelessWidget {
  final Map<String, int> counts;
  const _Summary({required this.counts});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    String label(String st) {
      switch (st) {
        case 'Absent':
          return locale.t('Hawapo', 'Absent');
        case 'Late':
          return locale.t('Wamechelewa', 'Late');
        case 'Excused':
          return locale.t('Ruhusa', 'Excused');
        default:
          return locale.t('Wapo', 'Present');
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Row(
        children: [
          for (final st in _statuses) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _statusColor(st).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      '${counts[st] ?? 0}',
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _statusColor(st),
                      ),
                    ),
                    Text(
                      label(st),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (st != _statuses.last) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Pill({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: context.palette.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.palette.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.primary),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _studentName(Map<String, dynamic> st) {
  for (final key in const [
    'name',
    'full_name',
    'student_name',
    'studentName',
  ]) {
    final v = s(st[key]);
    if (v.isNotEmpty) return v;
  }
  return [
    s(st['first_name'] ?? st['firstname']),
    s(st['middle_name'] ?? st['middlename']),
    s(st['last_name'] ?? st['lastname'] ?? st['surname']),
  ].where((e) => e.isNotEmpty).join(' ');
}

class _StudentRow extends StatelessWidget {
  final String name;
  final String status;
  final String remark;
  final ValueChanged<String> onStatus;
  final VoidCallback onRemark;

  const _StudentRow({
    required this.name,
    required this.status,
    required this.remark,
    required this.onStatus,
    required this.onRemark,
  });

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Text(
              name.isEmpty ? '?' : name[0].toUpperCase(),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: onRemark,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? '—' : name,
                    softWrap: true,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      height: 1.25,
                    ),
                  ),
                  if (remark.isNotEmpty)
                    Text(
                      remark,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.palette.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          for (final st in _statuses)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: InkWell(
                onTap: () => onStatus(st),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: status == st
                        ? _statusColor(st)
                        : context.palette.chip,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _statusLetter(st),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      color: status == st
                          ? Colors.white
                          : context.palette.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SaveBar extends StatelessWidget {
  final bool saving;
  final int count;
  final int total;
  final bool isUpdate;
  final VoidCallback onSave;

  const _SaveBar({
    required this.saving,
    required this.count,
    required this.total,
    required this.isUpdate,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return Container(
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
            onPressed: saving ? null : onSave,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    '${isUpdate ? locale.t('Sasisha', 'Update') : locale.t('Hifadhi', 'Save')} · $count/$total ${locale.t('wapo', 'present')}',
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
