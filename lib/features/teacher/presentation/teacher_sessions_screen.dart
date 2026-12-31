import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/notifications/alarm_tones.dart';
import '../../../core/notifications/session_alarms.dart';
import '../../../core/services/session_done_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/countdown.dart' show parseEventTime;
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart' show viewFileInApp;
import 'teacher_modules.dart' show showTaskForm;

const _green = Color(0xFF2E7D32);
const _orange = Color(0xFFEF6C00);
const _blue = Color(0xFF1565C0);

TextStyle _tBold(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 14,
  fontWeight: FontWeight.w800,
  color: context.palette.text,
);

TextStyle _tMuted(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: context.palette.muted,
);

BoxDecoration _card(BuildContext context) => BoxDecoration(
  color: context.palette.card,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: context.palette.border, width: 0.8),
);

/// Teaching → Sessions — compact native layout (same language as Exams/Logbook).
class TeacherSessionsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const TeacherSessionsScreen({super.key, this.embedded = false, this.onBack});

  @override
  State<TeacherSessionsScreen> createState() => _TeacherSessionsScreenState();
}

class _TeacherSessionsScreenState extends State<TeacherSessionsScreen> {
  int _week = 0;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String? _selectedDate;
  Set<String> _alarmKeys = {};
  Set<String> _doneKeys = {};

  @override
  void initState() {
    super.initState();
    SessionDoneStore.load().then((v) {
      if (mounted) setState(() => _doneKeys = v);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  String _doneKey(Map<String, dynamic> session) {
    final id = asInt(session['session_timetableID'] ?? session['id']) ?? 0;
    final date = s(session['date']).isNotEmpty
        ? s(session['date'])
        : (_selectedDate ?? _today());
    return SessionDoneStore.keyFor(sessionId: id, date: date);
  }

  bool _isMarkedDone(Map<String, dynamic> session) =>
      _doneKeys.contains(_doneKey(session));

  Future<void> _toggleDone(Map<String, dynamic> session) async {
    if (!await confirmAction(
      context,
      sw: 'Badilisha hali ya kipindi hiki?',
      en: 'Change this session status?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final key = _doneKey(session);
    final next = await SessionDoneStore.toggle(key);
    if (!mounted) return;
    setState(() => _doneKeys = next);
    final done = next.contains(key);
    HapticFeedback.mediumImpact();
    showAppToast(
      context,
      done
          ? l.t('Kipindi kimewekwa kuwa limetimia', 'Session marked as done')
          : l.t('Alama ya kumaliza imeondolewa', 'Done mark removed'),
    );
  }

  String _today() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-'
        '${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  List<Map<String, dynamic>> get _days => asMaps(_data?['days']);

  Map<String, dynamic>? get _selectedDay {
    final days = _days;
    if (days.isEmpty) return null;
    final date = _selectedDate;
    if (date != null) {
      for (final d in days) {
        if (s(d['date']) == date) return d;
      }
    }
    return days.first;
  }

  List<Map<String, dynamic>> get _sessions => asMaps(_selectedDay?['sessions']);

  int get _weekSessionCount {
    var n = 0;
    for (final d in _days) {
      n += asMaps(d['sessions']).length;
    }
    return n;
  }

  Future<void> _fetch() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().sessions(week: _week);
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final days = asMaps(data['days']);
      final today = _today();
      String? pick = _selectedDate;
      if (pick == null || !days.any((d) => s(d['date']) == pick)) {
        pick = days.any((d) => s(d['date']) == today)
            ? today
            : (days.isEmpty ? null : s(days.first['date']));
      }
      final alarms = await SessionAlarms.activeKeys();
      if (!mounted) return;
      setState(() {
        _data = data;
        _selectedDate = pick;
        _alarmKeys = alarms;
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

  String _sessionDate(Map<String, dynamic> session) {
    final d = s(session['date']);
    if (d.isNotEmpty) return d;
    return _selectedDate ?? _today();
  }

  String _alarmKey(Map<String, dynamic> session) {
    final id = asInt(session['session_timetableID'] ?? session['id']);
    if (id == null) return '';
    return '$id|${_sessionDate(session)}';
  }

  Future<void> _setAlarm(Map<String, dynamic> session) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(session['session_timetableID'] ?? session['id']);
    if (id == null) return;
    final date = _sessionDate(session);
    final start = parseEventTime(date, session['start_time']);
    if (start == null) {
      showAppToast(
        context,
        l.t('Muda wa kipindi haupo', 'Session time is missing'),
        error: true,
      );
      return;
    }
    if (!start.isAfter(DateTime.now())) {
      showAppToast(
        context,
        l.t(
          'Huwezi kuweka kengele kwa kipindi kilichopita',
          'Cannot set an alarm for a past session',
        ),
        error: true,
      );
      return;
    }

    final existing = await SessionAlarms.get(sessionId: id, date: date);
    final preferred = existing?.tone ?? await SessionAlarms.preferredTone();
    if (!mounted) return;

    final result = await showModalBottomSheet<Object>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        var tone = preferred;
        var testing = false;

        String fireLabel(SessionAlarmLead lead) {
          final t = start.subtract(Duration(minutes: lead.minutes));
          return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
        }

        Widget opt({
          required String title,
          required String subtitle,
          required Object value,
          IconData icon = Icons.alarm_rounded,
          Color tint = AppColors.primary,
        }) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: context.palette.page,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pop(ctx, {'lead': value, 'tone': tone}),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: tint, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: _tMuted(context).copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return StatefulBuilder(
          builder: (ctx, setSheet) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.88,
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                12 + MediaQuery.of(ctx).padding.bottom,
              ),
              decoration: BoxDecoration(
                color: ctx.palette.sheet,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
              ),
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
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            existing == null
                                ? l.t('Weka kengele', 'Set alarm')
                                : l.t('Simamia kengele', 'Manage alarm'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              s(session['subject_name'] ?? session['subject']),
                              _hhmm(session['start_time']),
                              if (existing != null)
                                l.t(
                                  'Imewekwa ${existing.fireAt.hour.toString().padLeft(2, '0')}:${existing.fireAt.minute.toString().padLeft(2, '0')}',
                                  'Set for ${existing.fireAt.hour.toString().padLeft(2, '0')}:${existing.fireAt.minute.toString().padLeft(2, '0')}',
                                ),
                            ].where((e) => e.isNotEmpty).join(' · '),
                            style: _tMuted(context),
                          ),
                          if (existing != null) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => Navigator.pop(ctx, 'cancel'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.error,
                                  side: const BorderSide(
                                    color: AppColors.error,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.alarm_off_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  l.t('Ondoa kengele', 'Remove alarm'),
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Text(
                            l.t('Sauti ya kengele', 'Ringtone'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in AlarmTone.values)
                                ChoiceChip(
                                  label: Text(
                                    t.label(l.isSwahili),
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: tone == t
                                          ? Colors.white
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  selected: tone == t,
                                  selectedColor: AppColors.primary,
                                  backgroundColor: context.palette.page,
                                  showCheckmark: false,
                                  onSelected: (_) => setSheet(() => tone = t),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: testing
                                      ? null
                                      : () async {
                                          setSheet(() => testing = true);
                                          try {
                                            await tone.preview();
                                            await Future<void>.delayed(
                                              const Duration(
                                                milliseconds: 1400,
                                              ),
                                            );
                                            await AlarmTone.stopPreview();
                                          } finally {
                                            if (ctx.mounted) {
                                              setSheet(() => testing = false);
                                            }
                                          }
                                        },
                                  icon: Icon(
                                    testing
                                        ? Icons.hourglass_top_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    testing
                                        ? l.t('Inajaribu…', 'Testing…')
                                        : l.t('Jaribu sauti', 'Test ringtone'),
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: l.t('Simamisha', 'Stop'),
                                onPressed: () => AlarmTone.stopPreview(),
                                icon: const Icon(Icons.stop_circle_outlined),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l.t('Chagua muda', 'Choose time'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          opt(
                            title: l.t(
                              'Mwanzoni mwa kipindi',
                              'At session start',
                            ),
                            subtitle: fireLabel(SessionAlarmLead.atStart),
                            value: SessionAlarmLead.atStart,
                          ),
                          opt(
                            title: l.t('Dakika 5 kabla', '5 minutes before'),
                            subtitle: fireLabel(SessionAlarmLead.min5),
                            value: SessionAlarmLead.min5,
                          ),
                          opt(
                            title: l.t('Dakika 10 kabla', '10 minutes before'),
                            subtitle: fireLabel(SessionAlarmLead.min10),
                            value: SessionAlarmLead.min10,
                          ),
                          opt(
                            title: l.t('Dakika 15 kabla', '15 minutes before'),
                            subtitle: fireLabel(SessionAlarmLead.min15),
                            value: SessionAlarmLead.min15,
                          ),
                          opt(
                            title: l.t('Dakika 30 kabla', '30 minutes before'),
                            subtitle: fireLabel(SessionAlarmLead.min30),
                            value: SessionAlarmLead.min30,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    await AlarmTone.stopPreview();
    if (result == null || !mounted) return;

    try {
      if (result == 'cancel') {
        await SessionAlarms.cancel(sessionId: id, date: date);
        if (!mounted) return;
        setState(() {
          _alarmKeys = {..._alarmKeys}..remove('$id|$date');
        });
        showAppToast(context, l.t('Kengele imefutwa', 'Alarm removed'));
        return;
      }
      final map = Map<String, dynamic>.from(result as Map);
      final chosen = map['lead'] as SessionAlarmLead;
      final tone = map['tone'] as AlarmTone? ?? preferred;
      final alarm = await SessionAlarms.schedule(
        sessionId: id,
        date: date,
        sessionStart: start,
        lead: chosen,
        tone: tone,
        subject: s(session['subject_name'] ?? session['subject']),
        klass: s(
          session['class_label'] ??
              [
                s(session['class_name']),
                s(session['subclass_name']),
              ].where((e) => e.isNotEmpty).join(' - '),
        ),
        swahili: l.isSwahili,
      );
      if (!mounted) return;
      setState(() {
        _alarmKeys = {..._alarmKeys, alarm.key};
      });
      final t =
          '${alarm.fireAt.hour.toString().padLeft(2, '0')}:${alarm.fireAt.minute.toString().padLeft(2, '0')}';
      showAppToast(
        context,
        l.t(
          'Kengele imewekwa saa $t · ${tone.label(true)}',
          'Alarm set for $t · ${tone.label(false)}',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is StateError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  void _setWeek(int week) {
    setState(() {
      _week = week;
      _selectedDate = null;
    });
    _fetch();
  }

  String _fmtDate(String ymd, LocaleProvider l) {
    final d = DateTime.tryParse(ymd);
    if (d == null) return ymd;
    const months = [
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
    const sw = [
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
    return '${d.day} ${(l.isSwahili ? sw : months)[d.month - 1]}';
  }

  String _dayShort(LocaleProvider l, Map<String, dynamic> day) {
    final name = s(day['day']);
    const en = {
      'Monday': 'Mon',
      'Tuesday': 'Tue',
      'Wednesday': 'Wed',
      'Thursday': 'Thu',
      'Friday': 'Fri',
      'Saturday': 'Sat',
      'Sunday': 'Sun',
    };
    const sw = {
      'Monday': 'Jtt',
      'Tuesday': 'Jnn',
      'Wednesday': 'Jtn',
      'Thursday': 'Alh',
      'Friday': 'Ijm',
      'Saturday': 'Jmo',
      'Sunday': 'Jpl',
    };
    if (name.isNotEmpty) {
      return (l.isSwahili ? sw : en)[name] ?? name.substring(0, 3);
    }
    final parsed = DateTime.tryParse(s(day['date']));
    if (parsed == null) return '—';
    const enList = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const swList = ['Jtt', 'Jnn', 'Jtn', 'Alh', 'Ijm', 'Jmo', 'Jpl'];
    return (l.isSwahili ? swList : enList)[parsed.weekday - 1];
  }

  String _dayFull(LocaleProvider l, Map<String, dynamic> day) {
    final name = s(day['day']);
    if (!l.isSwahili || name.isEmpty) return name.isEmpty ? '—' : name;
    const sw = {
      'Monday': 'Jumatatu',
      'Tuesday': 'Jumanne',
      'Wednesday': 'Jumatano',
      'Thursday': 'Alhamisi',
      'Friday': 'Ijumaa',
      'Saturday': 'Jumamosi',
      'Sunday': 'Jumapili',
    };
    return sw[name] ?? name;
  }

  String _hhmm(dynamic v) {
    final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch('${v ?? ''}');
    if (m == null) return '';
    return '${m[1]!.padLeft(2, '0')}:${m[2]}';
  }

  Color _statusColor(String status, {bool markedDone = false}) {
    if (markedDone) return _green;
    switch (status.toLowerCase()) {
      case 'active':
        return _green;
      case 'done':
        return context.palette.muted;
      default:
        return _blue;
    }
  }

  String _statusLabel(
    LocaleProvider l,
    String status, {
    bool markedDone = false,
  }) {
    if (markedDone) return l.t('Imetimia', 'Done');
    switch (status.toLowerCase()) {
      case 'active':
        return l.t('Inaendelea', 'Active');
      case 'done':
        return l.t('Imepita', 'Passed');
      case 'upcoming':
        return l.t('Inakuja', 'Upcoming');
      default:
        return status.isEmpty ? '—' : status;
    }
  }

  Future<void> _openPdf() async {
    await viewFileInApp(
      context,
      '/sessions/pdf',
      query: {'week': _week},
      title: context.read<LocaleProvider>().t('PDF ya vipindi', 'Sessions PDF'),
      filename: 'sessions_week_$_week',
    );
  }

  Future<void> _collect(Map<String, dynamic> session) async {
    final id = asInt(session['session_timetableID'] ?? session['id']);
    if (id == null) return;
    final date = s(session['date']).isNotEmpty
        ? s(session['date'])
        : (_selectedDate ?? _today());
    final ok = await context.push<bool>(
      '/teacher/attendance',
      extra: {...session, 'session_timetableID': id, 'attendance_date': date},
    );
    if (ok == true && mounted) _fetch();
  }

  Future<void> _assignTask(Map<String, dynamic> session) async {
    final id = asInt(session['session_timetableID'] ?? session['id']);
    if (id == null) return;
    final date = s(session['date']).isNotEmpty
        ? s(session['date'])
        : (_selectedDate ?? _today());
    final time = [
      s(session['time_range']),
      if (s(session['time_range']).isEmpty) ...[
        s(session['start_time_formatted']).isNotEmpty
            ? s(session['start_time_formatted'])
            : _hhmm(session['start_time']),
        s(session['end_time_formatted']).isNotEmpty
            ? s(session['end_time_formatted'])
            : _hhmm(session['end_time']),
      ],
    ].where((e) => e.isNotEmpty).join(' – ');
    final msg = await showTaskForm(
      context,
      sessionId: id,
      date: date,
      sessionLabel: time,
      initial: {
        'subject_name': s(session['subject_name']),
        'class_label': s(session['class_label'] ?? session['class_name']),
        ...asMap(session['task']),
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _fetch();
    }
  }

  Future<void> _openLessonPlan(Map<String, dynamic> session) async {
    final id = asInt(session['session_timetableID'] ?? session['id']);
    if (id == null) return;
    final date = s(session['date']).isNotEmpty
        ? s(session['date'])
        : (_selectedDate ?? _today());
    final api = context.read<TeacherApi>();
    try {
      // Step A — gate (same as website).
      final res = await api.sessionAttendanceStats(sessionId: id, date: date);
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }

      // Step B — check-exists → edit or create.
      var mode = 'create';
      int? planId;
      try {
        final exists = await api.page(
          '/lesson-plans/check-exists',
          query: {'session_timetableID': id, 'date': date, 'lesson_date': date},
        );
        planId = asInt(
          exists['lesson_planID'] ??
              exists['lesson_plan_id'] ??
              asMap(exists['data'])['lesson_planID'],
        );
        if (exists['exists'] == true || planId != null) {
          mode = 'edit';
        }
      } catch (_) {}

      if (!mounted) return;
      await context.push(
        '/teacher/lesson-plans/form',
        extra: {
          'session_timetableID': id,
          'lesson_date': date,
          'mode': mode,
          if (planId != null) 'lesson_planID': planId,
          'subject_name': s(session['subject_name']),
          'class_name': s(session['class_label'] ?? session['class_name']),
          'day': s(session['day']),
          'start_time': s(session['start_time']),
          'end_time': s(session['end_time']),
        },
      );
      if (mounted) _fetch();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  /// Same as website: Collect / Assign / Plan always available (server validates).
  Future<void> _openActions(Map<String, dynamic> session) async {
    final l = context.read<LocaleProvider>();
    final subject = s(session['subject_name'] ?? session['subject']);
    final klass = s(
      session['class_label'] ??
          [
            s(session['class_name']),
            s(session['subclass_name']),
          ].where((e) => e.isNotEmpty).join(' - '),
    );
    final start = _hhmm(session['start_time']);
    final end = _hhmm(session['end_time']);
    final time = [start, end].where((e) => e.isNotEmpty).join(' – ');
    final markedDone = _isMarkedDone(session);
    final status = _statusLabel(
      l,
      s(session['status']),
      markedDone: markedDone,
    );
    final task = asMap(session['task']);
    final hasTask =
        task.isNotEmpty ||
        session['has_approved_task'] == true ||
        session['can_view_task'] == true;
    // Prefer server flag; fall back to “no task yet”.
    final canAssignTask =
        session['can_assign_task'] == true ||
        (session['can_assign_task'] == null && !hasTask);

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final palette = ctx.palette;
        final maxH = MediaQuery.sizeOf(ctx).height * 0.88;
        Widget action({
          required IconData icon,
          required Color tint,
          required String title,
          required String subtitle,
          required VoidCallback onTap,
        }) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: palette.isDark ? palette.card : palette.chip,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: palette.isDark ? palette.border : Colors.transparent,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint.withValues(
                            alpha: palette.isDark ? 0.18 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: tint, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: palette.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: _tMuted(ctx).copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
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
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              14 + MediaQuery.paddingOf(ctx).bottom,
            ),
            decoration: BoxDecoration(
              color: palette.sheet,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              border: palette.isDark
                  ? Border(top: BorderSide(color: palette.border))
                  : null,
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    decoration: BoxDecoration(
                      color: markedDone ? _green : AppColors.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                subject.isEmpty ? '—' : subject,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if (klass.isNotEmpty) klass,
                                  if (time.isNotEmpty) time,
                                  if (hasTask) l.t('Kazi', 'Task'),
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            status,
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  action(
                    icon: markedDone
                        ? Icons.undo_rounded
                        : Icons.check_circle_rounded,
                    tint: _green,
                    title: markedDone
                        ? l.t('Ondoa alama ya kumaliza', 'Unmark as done')
                        : l.t('Weka kuwa limetimia', 'Mark as done'),
                    subtitle: markedDone
                        ? l.t(
                            'Rudisha kipindi kwenye orodha ya kawaida',
                            'Return this session to the normal list',
                          )
                        : l.t(
                            'Onyesha kijani kuwa kipindi kimekamilika',
                            'Highlight green when the session is complete',
                          ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleDone(session);
                    },
                  ),
                  action(
                    icon: Icons.how_to_reg_rounded,
                    tint: AppColors.primary,
                    title: l.t('Kusanya mahudhurio', 'Collect attendance'),
                    subtitle: l.t(
                      'Kusanya au sasisha orodha ya darasa',
                      'Collect or update the class list',
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _collect(session);
                    },
                  ),
                  action(
                    icon: Icons.task_alt_rounded,
                    tint: canAssignTask ? _orange : palette.muted,
                    title: l.t('Weka kazi', 'Assign task'),
                    subtitle: canAssignTask
                        ? l.t('Weka kazi ya kipindi', 'Set a period task')
                        : hasTask
                        ? l.t(
                            'Kazi tayari ipo kwa kipindi hiki',
                            'Task already set',
                          )
                        : l.t(
                            'Haiwezi kuwekwa sasa',
                            'Not available right now',
                          ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _assignTask(session);
                    },
                  ),
                  action(
                    icon: Icons.auto_stories_rounded,
                    tint: const Color(0xFF7E57C2),
                    title: l.t('Mpango wa somo', 'Lesson plan'),
                    subtitle: l.t(
                      'Fungua au unda mpango wa somo',
                      'Open or create the lesson plan',
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _openLessonPlan(session);
                    },
                  ),
                  action(
                    icon: _alarmKeys.contains(_alarmKey(session))
                        ? Icons.alarm_on_rounded
                        : Icons.alarm_add_rounded,
                    tint: const Color(0xFF00897B),
                    title: _alarmKeys.contains(_alarmKey(session))
                        ? l.t('Kengele imewekwa', 'Alarm set')
                        : l.t('Weka kengele', 'Set alarm'),
                    subtitle: _alarmKeys.contains(_alarmKey(session))
                        ? l.t(
                            'Badilisha au ghairi kumbukumbu',
                            'Change or cancel this reminder',
                          )
                        : l.t(
                            'Kumbushwa kabla kipindi kianze',
                            'Get reminded before the session starts',
                          ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _setAlarm(session);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final day = _selectedDay;
    final sessions = _sessions;
    final holiday = day?['is_holiday'] == true;
    final today = _today();
    final weekStart = s(_data?['week_start']);
    final weekEnd = s(_data?['week_end']);
    final range = weekStart.isNotEmpty && weekEnd.isNotEmpty
        ? '${_fmtDate(weekStart, l)} – ${_fmtDate(weekEnd, l)}'
        : l.t('Wiki hii', 'This week');
    final screenTitle = s(_data?['title']).isNotEmpty
        ? s(_data?['title'])
        : l.t('Vipindi vyangu', 'My Sessions');
    final pickDays = _days
        .where((d) => d['is_weekend'] != true)
        .toList(growable: false);
    final daysForChips = pickDays.isEmpty ? _days : pickDays;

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
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.co_present_rounded,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          screenTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$range · $_weekSessionCount ${l.t('vipindi', 'periods')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Prev | This week | Next
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: _card(context),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => _setWeek(_week - 1),
                    child: Text(l.t('Iliyopita', 'Prev')),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: _week == 0 ? null : () => _setWeek(0),
                      child: Text(
                        l.t('Wiki hii', 'This week'),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _week == 0
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _setWeek(_week + 1),
                    child: Text(l.t('Ijayo', 'Next')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Equal-width day chips (centered).
            Row(
              children: [
                for (final d in daysForChips)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _DayChip(
                        label: _dayShort(l, d),
                        value: '${DateTime.tryParse(s(d['date']))?.day ?? '·'}',
                        selected: s(d['date']) == _selectedDate,
                        today: s(d['date']) == today,
                        holiday: d['is_holiday'] == true,
                        onTap: () =>
                            setState(() => _selectedDate = s(d['date'])),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (day != null)
              Text(
                [
                  _dayFull(l, day),
                  _fmtDate(s(day['date']), l),
                  if (s(day['date']) == today) l.t('Leo', 'Today'),
                  if (holiday) l.t('Likizo', 'Holiday'),
                ].join(' · '),
                style: _tBold(context).copyWith(fontSize: 13),
              ),
            const SizedBox(height: 8),
            if (sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Text(
                  holiday
                      ? l.t('Leo ni likizo', 'This day is a holiday')
                      : l.t('Hakuna vipindi siku hii', 'No periods this day'),
                  textAlign: TextAlign.center,
                  style: _tMuted(context),
                ),
              )
            else
              for (var i = 0; i < sessions.length; i++)
                () {
                  final session = sessions[i];
                  final markedDone = _isMarkedDone(session);
                  return _SessionRow(
                    index: i,
                    subject: s(session['subject_name'] ?? session['subject']),
                    klass: s(
                      session['class_label'] ??
                          [
                            s(session['class_name']),
                            s(session['subclass_name']),
                          ].where((e) => e.isNotEmpty).join(' - '),
                    ),
                    time: [
                      _hhmm(session['start_time']),
                      _hhmm(session['end_time']),
                    ].where((e) => e.isNotEmpty).join(' – '),
                    status: _statusLabel(
                      l,
                      s(session['status']),
                      markedDone: markedDone,
                    ),
                    statusColor: _statusColor(
                      s(session['status']),
                      markedDone: markedDone,
                    ),
                    markedDone: markedDone,
                    hasTask:
                        session['task'] is Map ||
                        session['has_approved_task'] == true ||
                        session['can_view_task'] == true,
                    taskLabel: l.t('Kazi', 'Task'),
                    hasAlarm: _alarmKeys.contains(_alarmKey(session)),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _openActions(session);
                    },
                  );
                }(),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: s(_data?['title']).isNotEmpty
          ? s(_data?['title'])
          : l.t('Vipindi vyangu', 'My Sessions'),
      subtitle: range,
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: 'PDF',
          onPressed: _data == null ? null : _openPdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
        ),
      ],
      body: body,
    );
  }
}

class _SessionRow extends StatelessWidget {
  final int index;
  final String subject;
  final String klass;
  final String time;
  final String status;
  final Color statusColor;
  final bool markedDone;
  final bool hasTask;
  final String taskLabel;
  final bool hasAlarm;
  final VoidCallback onTap;

  const _SessionRow({
    required this.index,
    required this.subject,
    required this.klass,
    required this.time,
    required this.status,
    required this.statusColor,
    this.markedDone = false,
    required this.hasTask,
    required this.taskLabel,
    required this.hasAlarm,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final accent = markedDone ? _green : AppColors.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: markedDone ? _green.withValues(alpha: 0.12) : palette.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: markedDone
                    ? _green.withValues(alpha: 0.55)
                    : palette.border,
                width: markedDone ? 1.3 : 0.8,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    markedDone
                        ? Icons.check_circle_rounded
                        : Icons.class_rounded,
                    color: accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subject.isEmpty ? '—' : subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _tBold(context).copyWith(fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          time,
                          klass,
                          if (hasTask) taskLabel,
                        ].where((e) => e.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _tMuted(context).copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                if (hasAlarm) ...[
                  const Icon(
                    Icons.alarm_on_rounded,
                    size: 16,
                    color: Color(0xFF00897B),
                  ),
                  const SizedBox(width: 4),
                ],
                const SizedBox(width: 4),
                Text(
                  status,
                  style: _tMuted(context).copyWith(
                    fontSize: 11,
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: palette.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;
  final bool today;
  final bool holiday;
  final VoidCallback onTap;

  const _DayChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.today,
    required this.holiday,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: selected ? AppColors.primary : palette.card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : today
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : palette.border,
              width: 0.8,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 10,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white70 : palette.muted,
                ),
              ),
              Text(
                value,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 14,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? Colors.white
                      : holiday
                      ? _orange
                      : palette.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
