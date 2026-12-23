import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/countdown.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

const _palette = [
  Color(0xFF1565C0),
  Color(0xFF2E7D32),
  Color(0xFF7E57C2),
  Color(0xFFEF6C00),
  Color(0xFF00897B),
  Color(0xFFD81B60),
];

const _enDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _swDays = [
  'Jumatatu',
  'Jumanne',
  'Jumatano',
  'Alhamisi',
  'Ijumaa',
  'Jumamosi',
  'Jumapili',
];
const _enShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _swShort = ['Jtt', 'Jnn', 'Jtn', 'Alh', 'Ijm', 'Jmo', 'Jpl'];
const _months = [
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

const _swMonths = [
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

/// One teaching period on the weekly timetable.
class _Slot {
  final int day; // 1 = Monday ... 7 = Sunday
  final String start; // HH:MM
  final String end; // HH:MM or ''
  final String subject;
  final String klass;
  final String room;
  final int? sessionId;
  final Map<String, dynamic> raw;

  const _Slot({
    required this.day,
    required this.start,
    required this.end,
    required this.subject,
    required this.klass,
    required this.room,
    required this.sessionId,
    required this.raw,
  });
}

// ===========================================================================
// Parsing (the response shape is not fixed in the document, so accept the
// common layouts: day-keyed maps, day lists with nested periods, or flat lists)
// ===========================================================================

int? _weekdayOf(dynamic v) {
  if (v == null) return null;
  if (v is num) {
    final n = v.toInt();
    return n >= 1 && n <= 7 ? n : null;
  }
  final t = '$v'.trim().toLowerCase();
  if (t.isEmpty) return null;
  if (t.length >= 10) {
    final d = DateTime.tryParse(t.substring(0, 10));
    if (d != null) return d.weekday;
  }
  final n = int.tryParse(t);
  if (n != null) return n >= 1 && n <= 7 ? n : null;
  const names = {
    'mon': 1,
    'tue': 2,
    'wed': 3,
    'thu': 4,
    'fri': 5,
    'sat': 6,
    'sun': 7,
    'jtt': 1,
    'jumatatu': 1,
    'jnn': 2,
    'jumanne': 2,
    'jtn': 3,
    'jumatano': 3,
    'alh': 4,
    'alhamisi': 4,
    'ijm': 5,
    'ijumaa': 5,
    'jmo': 6,
    'jumamosi': 6,
    'jpl': 7,
    'jumapili': 7,
  };
  for (final e in names.entries) {
    if (t.startsWith(e.key)) return e.value;
  }
  return null;
}

String _hhmm(dynamic v) {
  final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch('${v ?? ''}');
  if (m == null) return '';
  return '${m[1]!.padLeft(2, '0')}:${m[2]}';
}

String _text(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v is Map) {
      final n = v['name'] ?? v['title'];
      if (n != null && '$n'.trim().isNotEmpty) return '$n'.trim();
    } else if (v != null && v is! List && '$v'.trim().isNotEmpty) {
      return '$v'.trim();
    }
  }
  return '';
}

void _collect(dynamic node, List<_Slot> out, {int? day}) {
  if (node is List) {
    for (final e in node) {
      if (e is Map) _collectItem(e.cast<String, dynamic>(), out, day: day);
    }
  } else if (node is Map) {
    final m = node.cast<String, dynamic>();
    // Day-keyed map: {"Monday": [...], "Tuesday": [...]}
    var keyed = false;
    for (final e in m.entries) {
      final d = _weekdayOf(e.key);
      if (d != null && e.value is List) {
        keyed = true;
        _collect(e.value, out, day: d);
      }
    }
    if (keyed) return;
    for (final k in const [
      'days',
      'timetable',
      'data',
      'periods',
      'sessions',
      'items',
      'entries',
    ]) {
      if (m[k] != null) {
        _collect(m[k], out, day: day);
        return;
      }
    }
    _collectItem(m, out, day: day);
  }
}

void _collectItem(Map<String, dynamic> m, List<_Slot> out, {int? day}) {
  final own =
      day ??
      _weekdayOf(
        m['day'] ??
            m['day_name'] ??
            m['dayName'] ??
            m['weekday'] ??
            m['week_day'] ??
            m['day_of_week'] ??
            m['date'],
      );
  for (final k in const [
    'sessions',
    'periods',
    'slots',
    'lessons',
    'timetable',
    'entries',
  ]) {
    if (m[k] is List) {
      _collect(m[k], out, day: own);
      return;
    }
  }
  if (own == null) return;

  var start = _hhmm(
    m['start_time'] ??
        m['start'] ??
        m['from'] ??
        m['time_start'] ??
        m['starts_at'],
  );
  var end = _hhmm(
    m['end_time'] ?? m['end'] ?? m['to'] ?? m['time_end'] ?? m['ends_at'],
  );
  if (start.isEmpty && m['time'] is String) {
    final parts = '${m['time']}'.split('-');
    start = _hhmm(parts.first);
    if (end.isEmpty && parts.length > 1) end = _hhmm(parts[1]);
  }
  final subject = _text(m, const [
    'subject_name',
    'subject',
    'subject_title',
    'subjectName',
    'name',
  ]);
  if (start.isEmpty && subject.isEmpty) return;

  final klass = _text(m, const [
    'class_label',
    'class_name',
    'class',
    'className',
    'subclass_name',
  ]);
  final sub = _text(m, const ['subclass_name', 'stream', 'stream_name']);
  final room = _text(m, const ['room', 'venue', 'classroom', 'room_name']);
  final sid = asInt(
    m['session_timetableID'] ?? m['session_timetable_id'] ?? m['sessionID'],
  );

  out.add(
    _Slot(
      day: own,
      start: start,
      end: end,
      subject: subject.isEmpty ? '—' : subject,
      klass: sub.isNotEmpty && !klass.contains(sub)
          ? '$klass $sub'.trim()
          : klass,
      room: room,
      sessionId: sid,
      raw: m,
    ),
  );
}

int? _mins(String hhmm) {
  final p = hhmm.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

// ===========================================================================
// Screen
// ===========================================================================

class TeacherTimetableScreen extends StatefulWidget {
  const TeacherTimetableScreen({super.key});

  @override
  State<TeacherTimetableScreen> createState() => _TeacherTimetableScreenState();
}

class _TeacherTimetableScreenState extends State<TeacherTimetableScreen> {
  List<_Slot> _slots = const [];
  dynamic _raw;
  bool _loading = true;
  String? _error;
  int? _selected;

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  int get _weekday => DateTime.now().weekday;

  DateTime get _monday =>
      DateTime(_today.year, _today.month, _today.day - (_today.weekday - 1));

  DateTime _dateOf(int day) =>
      DateTime(_monday.year, _monday.month, _monday.day + day - 1);

  /// Mon–Fri are always shown; Saturday/Sunday only when they have periods.
  List<int> get _days {
    final set = {1, 2, 3, 4, 5, for (final s in _slots) s.day};
    return set.toList()..sort();
  }

  List<_Slot> get _selectedSlots =>
      _slots.where((s) => s.day == _selected).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_slots.isEmpty) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().timetable();
      if (!mounted) return;
      final data = res.containsKey('data') ? res['data'] : res;
      final slots = <_Slot>[];
      // Prefer documented shape: sessions_by_day + time_slots.
      final byDay = asMap(asMap(data)['sessions_by_day']);
      if (byDay.isNotEmpty) {
        _collect(byDay, slots);
      } else {
        _collect(data, slots);
      }
      slots.sort((a, b) {
        final d = a.day.compareTo(b.day);
        return d != 0 ? d : a.start.compareTo(b.start);
      });
      setState(() {
        _raw = data;
        _slots = slots;
        _selected ??= _initialDay();
        if (!_days.contains(_selected)) _selected = _initialDay();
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

  int _initialDay() {
    if (_days.contains(_weekday)) return _weekday;
    return _slots.isEmpty ? 1 : _slots.first.day;
  }

  Future<void> _openSlot(_Slot slot) async {
    final l = context.read<LocaleProvider>();
    final date = _dateOf(slot.day);
    final dayName = (l.isSwahili ? _swDays : _enDays)[slot.day - 1];
    final time = slot.end.isEmpty ? slot.start : '${slot.start} – ${slot.end}';
    final meta = [
      '$dayName · ${_fmtDate(date, l)}',
      time,
      if (slot.klass.isNotEmpty) slot.klass,
      if (slot.room.isNotEmpty) slot.room,
    ].join(' · ');

    // Timetable is read-only; interactive work lives on My Sessions.
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          16,
          10,
          16,
          16 + MediaQuery.of(ctx).padding.bottom,
        ),
        decoration: BoxDecoration(
          color: context.palette.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 14),
            Text(
              slot.subject,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              meta,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 14),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  context.push('/teacher/sessions');
                },
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.co_present_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l.t('Fungua vipindi', 'Open Sessions'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textHint,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtDate(DateTime d, LocaleProvider l) {
    final m = (l.isSwahili ? _swMonths : _months)[d.month - 1];
    return '${d.day} $m';
  }

  Color _colorOf(String subject) {
    var h = 0;
    for (final c in subject.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return _palette[h % _palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final days = _days;
    final selected = _selected ?? _initialDay();
    final rows = _selectedSlots;

    Widget body;
    if (_loading && _slots.isEmpty && _raw == null) {
      body = const SkeletonList();
    } else if (_error != null && _raw == null) {
      body = AppEmptyState(
        title: _error!,
        imageHeight: 200,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_slots.isEmpty) {
      // Nothing matched the known layouts: show the server data as-is.
      final raw = buildSections(
        context,
        _raw,
        style: const SectionStyle(
          icon: Icons.schedule_rounded,
          color: AppColors.primary,
        ),
      );
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
          children: raw.isEmpty
              ? [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.5,
                    child: AppEmptyState(
                      title: l.t('Hakuna ratiba bado', 'No timetable yet'),
                      subtitle: l.t(
                        'Ratiba itaonekana itakapopangwa',
                        'Your timetable will appear once it is set up',
                      ),
                    ),
                  ),
                ]
              : raw,
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
          children: [
            _Summary(
              slots: _slots,
              todayCount: _slots.where((s) => s.day == _weekday).length,
              monday: _monday,
              swahili: l.isSwahili,
              fmt: (d) => _fmtDate(d, l),
              labelToday: l.t('Leo', 'Today'),
            ),
            const SizedBox(height: 14),
            _DayStrip(
              days: days,
              selected: selected,
              today: _weekday,
              counts: {
                for (final d in days) d: _slots.where((s) => s.day == d).length,
              },
              names: l.isSwahili ? _swShort : _enShort,
              onPick: (d) => setState(() => _selected = d),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  (l.isSwahili ? _swDays : _enDays)[selected - 1],
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _fmtDate(_dateOf(selected), l),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    color: context.palette.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: context.palette.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: context.palette.border,
                    width: 0.8,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.beach_access_rounded,
                      size: 34,
                      color: context.palette.muted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.t('Hakuna vipindi siku hii', 'No periods this day'),
                      style: TextStyle(color: context.palette.muted),
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < rows.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PeriodRow(
                    slot: rows[i],
                    color: _colorOf(rows[i].subject),
                    date: _dateOf(selected),
                    isToday: selected == _weekday,
                    nowMinutes: _nowMinutes(),
                    delay: Duration(milliseconds: 50 * i),
                    onTap: () => _openSlot(rows[i]),
                  ),
                ),
          ],
        ),
      );
    }

    final warning = s(asMap(_raw)['message']);

    return AppScreenScaffold(
      title: l.t('Ratiba yangu', 'My timetable'),
      subtitle: l.t('Ratiba ya kila wiki', 'Weekly timetable'),
      floatingActionButton: boardFab(
        context,
        l.t('Vipindi', 'Sessions'),
        () => context.push('/teacher/sessions'),
      ),
      body: warning.isEmpty
          ? body
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF6C00).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    warning,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFEF6C00),
                    ),
                  ),
                ),
                Expanded(child: body),
              ],
            ),
    );
  }

  int _nowMinutes() {
    final n = DateTime.now();
    return n.hour * 60 + n.minute;
  }
}

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _Summary extends StatelessWidget {
  final List<_Slot> slots;
  final int todayCount;
  final DateTime monday;
  final bool swahili;
  final String Function(DateTime) fmt;
  final String labelToday;

  const _Summary({
    required this.slots,
    required this.todayCount,
    required this.monday,
    required this.swahili,
    required this.fmt,
    required this.labelToday,
  });

  @override
  Widget build(BuildContext context) {
    final subjects = {for (final s in slots) s.subject}.length;
    final classes = {
      for (final s in slots)
        if (s.klass.isNotEmpty) s.klass,
    }.length;
    final friday = DateTime(monday.year, monday.month, monday.day + 4);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.calendar_view_week_rounded,
            size: 18,
            color: Colors.white.withValues(alpha: 0.9),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${fmt(monday)} – ${fmt(friday)}',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: context.palette.card,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    '${slots.length} ${swahili ? 'vipindi' : 'periods'}',
                    '$subjects ${swahili ? 'masomo' : 'subjects'}',
                    '$todayCount $labelToday',
                    if (classes > 0)
                      '$classes ${swahili ? 'madarasa' : 'classes'}',
                  ].join(' · '),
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
    );
  }
}

class _DayStrip extends StatelessWidget {
  final List<int> days;
  final int selected;
  final int today;
  final Map<int, int> counts;
  final List<String> names;
  final ValueChanged<int> onPick;

  const _DayStrip({
    required this.days,
    required this.selected,
    required this.today,
    required this.counts,
    required this.names,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final d in days)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Material(
                color: d == selected
                    ? AppColors.primary
                    : context.palette.card,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () => onPick(d),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: d == selected
                            ? AppColors.primary
                            : d == today
                            ? AppColors.primary.withValues(alpha: 0.45)
                            : context.palette.border,
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          names[d - 1],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 10,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            color: d == selected
                                ? Colors.white70
                                : context.palette.muted,
                          ),
                        ),
                        Text(
                          '${counts[d] ?? 0}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 14,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: d == selected
                                ? Colors.white
                                : context.palette.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PeriodRow extends StatelessWidget {
  final _Slot slot;
  final Color color;
  final DateTime date;
  final bool isToday;
  final int nowMinutes;
  final Duration delay;
  final VoidCallback onTap;

  const _PeriodRow({
    required this.slot,
    required this.color,
    required this.date,
    required this.isToday,
    required this.nowMinutes,
    required this.delay,
    required this.onTap,
  });

  DateTime? _at(String hhmm) {
    final m = _mins(hhmm);
    if (m == null) return null;
    return DateTime(date.year, date.month, date.day, m ~/ 60, m % 60);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final startM = _mins(slot.start);
    final endM = _mins(slot.end);
    final live =
        isToday &&
        startM != null &&
        nowMinutes >= startM &&
        (endM == null ? nowMinutes < startM + 60 : nowMinutes < endM);
    final upcoming = isToday && startM != null && startM > nowMinutes;
    final start = _at(slot.start);
    final end = _at(slot.end);

    final time = [
      slot.start.isEmpty ? '' : slot.start,
      if (slot.end.isNotEmpty) slot.end,
    ].where((e) => e.isNotEmpty).join(' – ');

    return Pressable(
      delay: delay,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: context.palette.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: live
                ? color.withValues(alpha: 0.45)
                : context.palette.border,
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.schedule_rounded, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slot.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      time,
                      if (slot.klass.isNotEmpty) slot.klass,
                      if (slot.room.isNotEmpty) slot.room,
                    ].where((e) => e.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (live)
              _Pill(label: l.t('Inaendelea', 'Active'), color: AppColors.success)
            else if (upcoming && start != null)
              CountdownChip(start: start, end: end)
            else if (isToday &&
                startM != null &&
                endM != null &&
                nowMinutes >= endM)
              _Pill(
                label: l.t('Imepita', 'Passed'),
                color: context.palette.muted,
              ),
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
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;
  const _Pill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
