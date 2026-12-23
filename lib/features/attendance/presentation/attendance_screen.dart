import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../parent/data/parent_api.dart';
import '../../parent/data/parent_provider.dart';

const _monthsEn = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _monthsSw = [
  'Januari',
  'Februari',
  'Machi',
  'Aprili',
  'Mei',
  'Juni',
  'Julai',
  'Agosti',
  'Septemba',
  'Oktoba',
  'Novemba',
  'Desemba',
];

String _monthName(LocaleProvider locale, int month) {
  final idx = (month - 1).clamp(0, 11);
  return locale.t(_monthsSw[idx], _monthsEn[idx]);
}

({Color bg, Color fg, Color? border, IconData? icon, String shortLabel})
_calendarTileStyle(String status, LocaleProvider locale) {
  switch (status.toLowerCase()) {
    case 'present':
      return (
        bg: const Color(0xFF28A745),
        fg: Colors.white,
        border: null,
        icon: Icons.check_rounded,
        shortLabel: locale.t('YUPO', 'PRESENT'),
      );
    case 'absent':
      return (
        bg: const Color(0xFFDC3545),
        fg: Colors.white,
        border: null,
        icon: Icons.close_rounded,
        shortLabel: locale.t('HAYUPO', 'ABSENT'),
      );
    case 'sick':
      return (
        bg: const Color(0xFFFFC107),
        fg: Colors.black,
        border: null,
        icon: Icons.add_rounded,
        shortLabel: locale.t('MGONJWA', 'SICK'),
      );
    case 'permission':
    case 'excused':
      return (
        bg: const Color(0xFF0D6EFD),
        fg: Colors.white,
        border: null,
        icon: Icons.verified_user_outlined,
        shortLabel: locale.t('RUHUSA', 'PERMISSION'),
      );
    case 'incomplete':
      return (
        bg: const Color(0xFFD6F3FC),
        fg: Colors.black,
        border: const Color(0xFFB5E5F5),
        icon: Icons.remove_rounded,
        shortLabel: locale.t('HAIJAJAZWA', 'INCOMPLETE'),
      );
    case 'non_school':
      return (
        bg: const Color(0xFF343A40),
        fg: Colors.white,
        border: null,
        icon: Icons.event_busy_rounded,
        shortLabel: locale.t('SI SIKU YA SHULE', 'NOT A SCHOOL DAY'),
      );
    case 'future':
      return (
        bg: const Color(0xFFF4F5F7),
        fg: Colors.black,
        border: const Color(0xFFE0E4E8),
        icon: Icons.remove_rounded,
        shortLabel: locale.t('BADO', 'NOT YET'),
      );
    default:
      return (
        bg: const Color(0xFFE9ECEF),
        fg: Colors.black87,
        border: const Color(0xFFDEE2E6),
        icon: Icons.remove_rounded,
        shortLabel: status.toUpperCase(),
      );
  }
}

Color _attendanceStatusColor(String status) {
  switch (status.toLowerCase()) {
    case 'present':
      return const Color(0xFF28A745);
    case 'absent':
      return const Color(0xFFDC3545);
    case 'sick':
      return const Color(0xFFFFC107);
    case 'permission':
    case 'excused':
      return const Color(0xFF0D6EFD);
    case 'incomplete':
      return const Color(0xFF7FD3EC);
    case 'non_school':
      return const Color(0xFF343A40);
    case 'future':
      return const Color(0xFFCFD4DA);
    default:
      return const Color(0xFF757575);
  }
}

Color _parseHexOrFallback(String? hex, String status) {
  if (hex != null) {
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    }
  }
  return _attendanceStatusColor(status);
}

class AttendanceScreen extends StatefulWidget {
  final bool embedded;

  const AttendanceScreen({super.key, this.embedded = false});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _children = const [];
  late int _month;
  late int _year;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = now.month;
    _year = now.year;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ParentProvider>().markAttendanceRead();
      _load();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().attendanceOverview(
        month: _month,
        year: _year,
        q: _searchCtrl.text.trim(),
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final list = data['children'] ?? data['students'] ?? data['overview'];
      if (!mounted) return;
      setState(() {
        _children = list is List
            ? list
                  .whereType<Map>()
                  .map((e) => e.cast<String, dynamic>())
                  .toList()
            : const [];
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

  Future<void> _openFilterSheet(LocaleProvider locale) async {
    final palette = context.palette;
    int tempMonth = _month;
    int tempYear = _year;
    final years = [
      for (var y = DateTime.now().year + 1; y >= DateTime.now().year - 4; y--) y,
    ];

    final apply = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final ink = palette.isDark ? palette.text : Colors.black;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    locale.t('Chuja Mwezi na Mwaka', 'Filter Month & Year'),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _PickerTile(
                          label: locale.t('Mwezi', 'Month'),
                          value: _monthName(locale, tempMonth),
                          onTap: () async {
                            final picked = await showAppPickerSheet(
                              context: ctx,
                              title: locale.t('Chagua mwezi', 'Choose month'),
                              options: [
                                for (var m = 1; m <= 12; m++)
                                  AppPickerOption(
                                    id: '$m',
                                    label: _monthName(locale, m),
                                  ),
                              ],
                            );
                            if (picked != null) {
                              setSheetState(
                                () => tempMonth = int.parse(picked.id),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PickerTile(
                          label: locale.t('Mwaka', 'Year'),
                          value: '$tempYear',
                          onTap: () async {
                            final picked = await showAppPickerSheet(
                              context: ctx,
                              title: locale.t('Chagua mwaka', 'Choose year'),
                              options: [
                                for (final y in years)
                                  AppPickerOption(id: '$y', label: '$y'),
                              ],
                            );
                            if (picked != null) {
                              setSheetState(
                                () => tempYear = int.parse(picked.id),
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      locale.t('Tumia', 'Apply'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (apply == true && mounted) {
      setState(() {
        _month = tempMonth;
        _year = tempYear;
      });
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;

    return AppScreenScaffold(
      title: locale.t('Mahudhurio', 'Attendance'),
      subtitle: '${_monthName(locale, _month)} $_year',
      showBack: !widget.embedded,
      actions: [
        IconButton(
          tooltip: locale.t('Chuja mwezi', 'Filter month'),
          onPressed: () => _openFilterSheet(locale),
          icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
        ),
      ],
      body: ColoredBox(
        color: palette.page,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: locale.t(
                    'Tafuta jina au namba ya usajili…',
                    'Search child name or admission no…',
                  ),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            _load();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: palette.card,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: palette.border, width: 0.8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: palette.border, width: 0.8),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const SkeletonList()
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _load,
                      child: _error != null
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                const SizedBox(height: 60),
                                AppEmptyState(
                                  title: _error!,
                                  actionLabel: locale.t(
                                    'Jaribu tena',
                                    'Try again',
                                  ),
                                  onAction: _load,
                                ),
                              ],
                            )
                          : _children.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                const SizedBox(height: 60),
                                AppEmptyState(
                                  title: locale.t(
                                    'Hakuna mahudhurio',
                                    'No attendance data',
                                  ),
                                  subtitle: locale.t(
                                    'Rekodi za mahudhurio zitaonekana hapa.',
                                    'Attendance records will appear here.',
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                28,
                              ),
                              itemCount: _children.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, i) {
                                final c = _children[i];
                                final studentId = int.tryParse(
                                  '${c['studentID'] ?? c['student_id'] ?? ''}',
                                );
                                final name =
                                    '${c['full_name'] ?? c['student_name'] ?? '—'}'
                                        .trim();
                                final cls =
                                    '${c['class_label'] ?? c['class'] ?? ''}'
                                        .trim();
                                return _ChildAttendanceCard(
                                  child: c,
                                  locale: locale,
                                  onTap: studentId == null
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                _ChildAttendanceCalendarPage(
                                                  studentId: studentId,
                                                  studentName: name,
                                                  classLabel: cls,
                                                  initialMonth: _month,
                                                  initialYear: _year,
                                                ),
                                          ),
                                        ),
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChildAttendanceCard extends StatelessWidget {
  final Map<String, dynamic> child;
  final LocaleProvider locale;
  final VoidCallback? onTap;

  const _ChildAttendanceCard({
    required this.child,
    required this.locale,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final blushBg = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.14)
        : const Color(0xFFFFF5F5);
    final blushBorder = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.3)
        : const Color(0xFFF2D0D0);

    final stats =
        (child['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    final name = '${child['full_name'] ?? child['student_name'] ?? '—'}'.trim();
    final cls = '${child['class_label'] ?? child['class'] ?? ''}'.trim();
    final rateNum = double.tryParse('${stats['attendance_rate'] ?? ''}');
    final rateText = rateNum == null
        ? '0%'
        : '${rateNum == rateNum.roundToDouble() ? rateNum.toStringAsFixed(0) : rateNum.toStringAsFixed(1)}%';

    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: blushBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: blushBorder, width: 0.9),
                    ),
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 24,
                      color: ink,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        if (cls.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            cls.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: blushBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primary, width: 2.8),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          rateText,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: ink,
                          ),
                        ),
                      ),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MiniStatChip(
                      label: locale.t('Yupo', 'Present'),
                      value: '${stats['present'] ?? 0}',
                      lightBg: const Color(0xFFE8FCEB),
                      darkBg: const Color(0xFF162E1F),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniStatChip(
                      label: locale.t('Hayupo', 'Absent'),
                      value: '${stats['absent'] ?? 0}',
                      lightBg: const Color(0xFFFDECF3),
                      darkBg: const Color(0xFF331B24),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniStatChip(
                      label: locale.t('Mgonjwa', 'Sick'),
                      value: '${stats['sick'] ?? 0}',
                      lightBg: const Color(0xFFE6EEFF),
                      darkBg: const Color(0xFF1D293D),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniStatChip(
                      label: locale.t('Ruhusa', 'Perm'),
                      value: '${stats['permission'] ?? 0}',
                      lightBg: const Color(0xFFFFF8E1),
                      darkBg: const Color(0xFF302814),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChildAttendanceCalendarPage extends StatefulWidget {
  final int studentId;
  final String studentName;
  final String classLabel;
  final int initialMonth;
  final int initialYear;

  const _ChildAttendanceCalendarPage({
    required this.studentId,
    required this.studentName,
    required this.classLabel,
    required this.initialMonth,
    required this.initialYear,
  });

  @override
  State<_ChildAttendanceCalendarPage> createState() =>
      _ChildAttendanceCalendarPageState();
}

class _ChildAttendanceCalendarPageState
    extends State<_ChildAttendanceCalendarPage> {
  late int _month;
  late int _year;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _days = const [];
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _legend = const [];

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth;
    _year = widget.initialYear;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().attendanceStudent(
        studentId: widget.studentId,
        month: _month,
        year: _year,
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final rawDays = data['days'];
      final rawLegend = data['legend'];
      if (!mounted) return;
      setState(() {
        _days = rawDays is List
            ? rawDays
                  .whereType<Map>()
                  .map((e) => e.cast<String, dynamic>())
                  .toList()
            : const [];
        _stats = (data['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
        _legend = rawLegend is List
            ? rawLegend
                  .whereType<Map>()
                  .map((e) => e.cast<String, dynamic>())
                  .toList()
            : const [];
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

  void _stepMonth(int delta) {
    final dt = DateTime(_year, _month + delta, 1);
    setState(() {
      _month = dt.month;
      _year = dt.year;
    });
    _load();
  }

  void _showDayDetail(Map<String, dynamic> d, LocaleProvider locale) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final status = '${d['status'] ?? ''}'.toLowerCase();
    final color = _attendanceStatusColor(status);
    final label = '${d['label'] ?? status}'.trim();
    final dateLabel = '${d['date_label'] ?? d['date'] ?? ''}'.trim();

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                dateLabel,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label.isEmpty ? status : label,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;

    final firstWeekdayOffset =
        (DateTime(_year, _month, 1).weekday - 1) % 7; // Mon=0..Sun=6
    final weekHeaders = locale.isSwahili
        ? const ['Jt', 'Jn', 'Jt', 'Al', 'Ij', 'Jm', 'Jp']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return AppScreenScaffold(
      title: widget.studentName,
      subtitle: widget.classLabel.isEmpty
          ? '${_monthName(locale, _month)} $_year'
          : '${widget.classLabel} · ${_monthName(locale, _month)} $_year',
      body: ColoredBox(
        color: palette.page,
        child: _loading
            ? const SkeletonList()
            : _error != null
            ? AppEmptyState(
                title: _error!,
                actionLabel: locale.t('Jaribu tena', 'Try again'),
                onAction: _load,
              )
            : RefreshIndicator(
                color: AppColors.primary,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  children: [
                    // Month switcher bar
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.border, width: 0.9),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => _stepMonth(-1),
                            icon: Icon(Icons.chevron_left_rounded, color: ink),
                          ),
                          Expanded(
                            child: Text(
                              '${_monthName(locale, _month)} $_year',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _stepMonth(1),
                            icon: Icon(Icons.chevron_right_rounded, color: ink),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Monthly stats row
                    Row(
                      children: [
                        Expanded(
                          child: _MiniStatChip(
                            label: locale.t('Yupo', 'Present'),
                            value: '${_stats['present'] ?? 0}',
                            lightBg: const Color(0xFFE8FCEB),
                            darkBg: const Color(0xFF162E1F),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _MiniStatChip(
                            label: locale.t('Hayupo', 'Absent'),
                            value: '${_stats['absent'] ?? 0}',
                            lightBg: const Color(0xFFFDECF3),
                            darkBg: const Color(0xFF331B24),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _MiniStatChip(
                            label: locale.t('Mgonjwa', 'Sick'),
                            value: '${_stats['sick'] ?? 0}',
                            lightBg: const Color(0xFFE6EEFF),
                            darkBg: const Color(0xFF1D293D),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _MiniStatChip(
                            label: locale.t('Ruhusa', 'Perm'),
                            value: '${_stats['permission'] ?? 0}',
                            lightBg: const Color(0xFFFFF8E1),
                            darkBg: const Color(0xFF302814),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Real calendar view card (Mon–Sun aligned + color-coded)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.border, width: 0.9),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (final h in weekHeaders)
                                Expanded(
                                  child: Text(
                                    h,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: palette.muted,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: firstWeekdayOffset + _days.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 7,
                                  mainAxisSpacing: 5,
                                  crossAxisSpacing: 5,
                                  childAspectRatio: 0.95,
                                ),
                            itemBuilder: (_, idx) {
                              if (idx < firstWeekdayOffset) {
                                return const SizedBox.shrink();
                              }
                              final d = _days[idx - firstWeekdayOffset];
                              final status = '${d['status'] ?? ''}'
                                  .toLowerCase();
                              final style = _calendarTileStyle(status, locale);
                              final dayNum =
                                  '${d['date'] ?? ''}'.split('-').last;
                              final parsedDay = int.tryParse(dayNum);

                              return InkWell(
                                onTap: () => _showDayDetail(d, locale),
                                borderRadius: BorderRadius.circular(7),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: style.bg,
                                    borderRadius: BorderRadius.circular(7),
                                    border: style.border != null
                                        ? Border.all(
                                            color: style.border!,
                                            width: 0.8,
                                          )
                                        : null,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        parsedDay != null
                                            ? '$parsedDay'
                                            : '${idx - firstWeekdayOffset + 1}',
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          color: style.fg,
                                        ),
                                      ),
                                      if (style.icon != null) ...[
                                        const SizedBox(height: 1),
                                        Icon(
                                          style.icon,
                                          size: 11,
                                          color: style.fg,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Legend
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_legend.isNotEmpty)
                          for (final item in _legend)
                            _LegendPill(
                              label:
                                  '${item['label'] ?? item['status'] ?? item['key'] ?? ''}',
                              color: _parseHexOrFallback(
                                '${item['color'] ?? ''}',
                                '${item['status'] ?? item['key'] ?? ''}',
                              ),
                            )
                        else ...[
                          _LegendPill(
                            label: locale.t('Yupo', 'Present'),
                            color: _attendanceStatusColor('present'),
                          ),
                          _LegendPill(
                            label: locale.t('Hayupo', 'Absent'),
                            color: _attendanceStatusColor('absent'),
                          ),
                          _LegendPill(
                            label: locale.t('Mgonjwa', 'Sick'),
                            color: _attendanceStatusColor('sick'),
                          ),
                          _LegendPill(
                            label: locale.t('Ruhusa', 'Permission'),
                            color: _attendanceStatusColor('permission'),
                          ),
                          _LegendPill(
                            label: locale.t('Haijajazwa', 'Incomplete'),
                            color: _attendanceStatusColor('incomplete'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color lightBg;
  final Color darkBg;

  const _MiniStatChip({
    required this.label,
    required this.value,
    required this.lightBg,
    required this.darkBg,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : const Color(0xFF1F2328);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: palette.isDark ? darkBg : lightBg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: ink.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: palette.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _PickerTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: palette.page,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: palette.border, width: 0.9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: palette.muted,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: palette.muted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
