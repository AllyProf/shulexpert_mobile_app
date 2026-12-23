import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

/// GPS System Attendance history — calendar range + clean AppListCard rows.
class TeacherSystemAttendanceHistoryScreen extends StatefulWidget {
  const TeacherSystemAttendanceHistoryScreen({super.key});

  @override
  State<TeacherSystemAttendanceHistoryScreen> createState() =>
      _TeacherSystemAttendanceHistoryScreenState();
}

class _TeacherSystemAttendanceHistoryScreenState
    extends State<TeacherSystemAttendanceHistoryScreen> {
  DateTime _from = DateTime.now().subtract(const Duration(days: 30));
  DateTime _to = DateTime.now();
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().systemAttendanceHistory(
            filterType: 'range',
            from: _ymd(_from),
            to: _ymd(_to),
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
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickRange() async {
    final l = context.read<LocaleProvider>();
    final a = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(DateTime.now().year - 3),
      lastDate: DateTime.now(),
      helpText: l.t('Kuanzia', 'From'),
    );
    if (a == null || !mounted) return;
    final b = await showDatePicker(
      context: context,
      initialDate: _to.isBefore(a) ? a : _to,
      firstDate: a,
      lastDate: DateTime.now(),
      helpText: l.t('Mpaka', 'To'),
    );
    if (b == null) return;
    setState(() {
      _from = a;
      _to = b;
    });
    await _load();
  }

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  String _prettyDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw.toUpperCase();
    final local = dt.toLocal();
    return '${local.day} ${_months[local.month - 1]} ${local.year}';
  }

  String _prettyClock(String clock, String? iso) {
    final dt = DateTime.tryParse(iso ?? '');
    if (dt != null) {
      final local = dt.toLocal();
      final h24 = local.hour;
      final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
      final ampm = h24 >= 12 ? 'PM' : 'AM';
      final mm = local.minute.toString().padLeft(2, '0');
      return '$h12:$mm $ampm';
    }
    if (clock.isNotEmpty) return clock;
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final title = s(_data?['title']).isEmpty
        ? l.t('Historia', 'History')
        : s(_data?['title']);
    final records = asMaps(_data?['records']);
    final period = '${_ymd(_from)} → ${_ymd(_to)}';

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (records.isEmpty) {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.2),
            AppEmptyState(title: l.t('Hakuna rekodi', 'No records')),
          ],
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          itemCount: records.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final row = records[i];
            final inClock = _prettyClock(
              s(row['check_in_clock']),
              s(row['check_in_time']),
            );
            final outClock = _prettyClock(
              s(row['check_out_clock']),
              s(row['check_out_time']),
            );
            final late = row['is_late'] == true;
            final palette = context.palette;

            return AppListCard(
              icon: Icons.event_available_rounded,
              iconColor: late ? const Color(0xFFEF6C00) : AppColors.success,
              title: _prettyDate(s(row['attendance_date'])),
              trailing: late ? l.t('Chelewa', 'Late') : null,
              footer: Row(
                children: [
                  Icon(
                    Icons.login_rounded,
                    size: 16,
                    color: const Color(0xFF2E7D32),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    inClock,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Icon(
                    Icons.logout_rounded,
                    size: 16,
                    color: palette.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    outClock,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    return AppScreenScaffold(
      title: title,
      subtitle: period,
      actions: [
        IconButton(
          tooltip: l.t('Chagua tarehe', 'Pick dates'),
          onPressed: _pickRange,
          icon: const Icon(Icons.calendar_month_rounded, color: Colors.white),
        ),
      ],
      body: body,
    );
  }
}
