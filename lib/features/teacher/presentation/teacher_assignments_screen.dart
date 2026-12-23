import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import '../data/teacher_provider.dart';

class TeacherAssignmentsScreen extends StatefulWidget {
  const TeacherAssignmentsScreen({super.key});

  @override
  State<TeacherAssignmentsScreen> createState() =>
      _TeacherAssignmentsScreenState();
}

class _TeacherAssignmentsScreenState extends State<TeacherAssignmentsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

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
      await context.read<TeacherProvider>().load();
      final res = await context.read<TeacherApi>().assignments();
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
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

  Future<void> _openResult(Map<String, dynamic> row) async {
    final open = asMap(row['open']);
    await context.push(
      '/teacher/exams/add-results',
      extra: open.isEmpty ? row : open,
    );
    if (mounted) await _load();
  }

  Future<void> _openDuty() async {
    await context.push('/teacher/m/duty-book');
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = s(_data?['title']);
    final results = asMap(_data?['result_entry']);
    final duty = asMap(_data?['duty']);
    final resultRows = asMaps(results['assignments']);
    final dutyRows = asMaps(duty['assignments']);

    return AppScreenScaffold(
      title: title.isEmpty
          ? l.t('Kazi zilizokabidhiwa', 'Assignments')
          : title,
      subtitle: l.t(
        'Matokeo na zamu ulizokabidhiwa',
        'Result entry and duty assigned to you',
      ),
      body: ColoredBox(
        color: palette.page,
        child: _loading && _data == null
            ? const SkeletonList()
            : RefreshIndicator(
                color: AppColors.primary,
                onRefresh: _load,
                child: _error != null && _data == null
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 60),
                          AppEmptyState(
                            title: _error!,
                            actionLabel: l.t('Jaribu tena', 'Try again'),
                            onAction: _load,
                          ),
                        ],
                      )
                    : resultRows.isEmpty && dutyRows.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 60),
                          AppEmptyState(
                            title: l.t(
                              'Hakuna kazi zilizokabidhiwa',
                              'No assignments yet',
                            ),
                            subtitle: l.t(
                              'Utaziona hapa ofisi inapokukabidhi.',
                              'They appear here when the office assigns you.',
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                        children: [
                          if (resultRows.isNotEmpty) ...[
                            _SectionLabel(
                              l.t('Kuingiza matokeo', 'Result entry'),
                            ),
                            const SizedBox(height: 8),
                            for (final row in resultRows) ...[
                              _AssignmentCard(
                                row: row,
                                kind: _AssignmentKind.results,
                                onTap: () => _openResult(row),
                              ),
                              const SizedBox(height: 10),
                            ],
                            const SizedBox(height: 8),
                          ],
                          if (dutyRows.isNotEmpty) ...[
                            _SectionLabel(
                              l.t('Zamu ya mwalimu', 'On duty'),
                            ),
                            const SizedBox(height: 8),
                            for (final row in dutyRows) ...[
                              _AssignmentCard(
                                row: row,
                                kind: _AssignmentKind.duty,
                                onTap: _openDuty,
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ],
                      ),
              ),
      ),
    );
  }
}

enum _AssignmentKind { results, duty }

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: context.palette.muted,
      ),
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final _AssignmentKind kind;
  final VoidCallback onTap;

  const _AssignmentCard({
    required this.row,
    required this.kind,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final exam = asMap(row['exam']);
    final klass = asMap(row['class']);
    final term = asMap(row['term']);
    final subjects = asMaps(row['subjects']);
    final isDuty = kind == _AssignmentKind.duty;
    final accent = isDuty
        ? const Color(0xFF00897B)
        : const Color(0xFFB45309);
    final blushBg = palette.isDark
        ? accent.withValues(alpha: 0.16)
        : const Color(0xFFFFF8E1);
    final current = row['is_current'] == true;

    final title = isDuty
        ? (current
            ? l.t('Zamu ya wiki hii', 'On duty this week')
            : l.t('Zamu inayokuja', 'Upcoming duty'))
        : (s(exam['exam_name']).isEmpty
            ? l.t('Kuingiza matokeo', 'Enter results')
            : s(exam['exam_name']));

    final classLabel = s(klass['label']);
    final subjectNames = subjects
        .map((e) => s(e['subject_name'] ?? e['name']))
        .where((e) => e.isNotEmpty)
        .join(', ');
    final dates = [
      s(row['start_date']),
      s(row['end_date']),
    ].where((e) => e.isNotEmpty).join(' → ');
    final subtitle = isDuty
        ? [
            dates,
            s(term['name']),
          ].where((e) => e.isNotEmpty).join(' · ')
        : [
            classLabel,
            if (klass['all_streams'] == true)
              l.t('Mitiririko yote', 'All streams'),
            subjectNames,
          ].where((e) => e.isNotEmpty).join(' · ');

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
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: blushBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.35),
                    width: 0.9,
                  ),
                ),
                child: Icon(
                  isDuty
                      ? Icons.shield_outlined
                      : Icons.edit_note_rounded,
                  color: accent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC107),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isDuty
                      ? l.t('Zamu', 'Duty')
                      : l.t('Matokeo', 'Results'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF3E2723),
                  ),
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
    );
  }
}
