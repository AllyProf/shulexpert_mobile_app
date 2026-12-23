import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import '../../../core/api/api_exception.dart';

import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../data/parent_api.dart';

class ParentFingerprintScreen extends StatefulWidget {
  const ParentFingerprintScreen({super.key});

  @override
  State<ParentFingerprintScreen> createState() =>
      _ParentFingerprintScreenState();
}

class _ParentFingerprintScreenState extends State<ParentFingerprintScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _overview = const [];
  late int _month;
  late int _year;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = now.month;
    _year = now.year;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().fingerprintAttendance(
        month: _month,
        year: _year,
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final list = data['students'] ?? data['children'] ?? data['overview'];
      if (!mounted) return;
      setState(() {
        _overview = list is List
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

  Future<void> _pickMonth(LocaleProvider locale) async {
    final months = List.generate(12, (i) => i + 1);
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua mwezi', 'Choose month'),
      options: [for (final m in months) AppPickerOption(id: '$m', label: '$m')],
    );
    if (picked == null) return;
    setState(() => _month = int.parse(picked.id));
    await _load();
  }

  Future<void> _pickYear(LocaleProvider locale) async {
    final years = [
      for (var y = DateTime.now().year; y >= DateTime.now().year - 3; y--) '$y',
    ];
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua mwaka', 'Choose year'),
      options: [for (final y in years) AppPickerOption(id: y, label: y)],
    );
    if (picked == null) return;
    setState(() => _year = int.parse(picked.id));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: locale.t('Alama za vidole', 'Fingerprints'),
      subtitle: locale.t('Mahudhurio ya fingerprint', 'Fingerprint attendance'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: AppSheetField(
                    label: locale.t('Mwezi', 'Month'),
                    value: '$_month',
                    placeholder: locale.t('Mwezi', 'Month'),
                    onTap: () => _pickMonth(locale),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppSheetField(
                    label: locale.t('Mwaka', 'Year'),
                    value: '$_year',
                    placeholder: locale.t('Mwaka', 'Year'),
                    onTap: () => _pickYear(locale),
                  ),
                ),
              ],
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
                            children: [
                              const SizedBox(height: 80),
                              AppEmptyState(title: _error!, imageHeight: 200),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                            itemCount: _overview.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final c = _overview[i];
                              final stats = (c['stats'] as Map?)
                                  ?.cast<String, dynamic>();
                              final enabled =
                                  c['fingerprint_enabled'] == true ||
                                  (c['fingerprint_enabled'] != false &&
                                      stats != null);
                              final rate = stats == null
                                  ? '—'
                                  : '${stats['attendance_rate'] ?? '—'}';
                              return AppListCard(
                                icon: Icons.fingerprint_rounded,
                                iconColor: enabled
                                    ? const Color(0xFF00897B)
                                    : AppColors.textHint,
                                title:
                                    '${c['full_name'] ?? c['student_name'] ?? ''}',
                                category: '${c['class_label'] ?? ''}',
                                meta: enabled
                                    ? locale.t(
                                        'Po:${stats?['present'] ?? 0} Ab:${stats?['absent'] ?? 0}',
                                        'P:${stats?['present'] ?? 0} A:${stats?['absent'] ?? 0}',
                                      )
                                    : locale.t(
                                        'Haijawezeshwa',
                                        'Not enabled for class',
                                      ),
                                status: enabled
                                    ? locale.t('Inapatikana', 'Available')
                                    : locale.t('Imezimwa', 'Disabled'),
                                statusColor: enabled
                                    ? AppColors.success
                                    : AppColors.warning,
                                trailing: enabled ? '$rate%' : null,
                                onTap: enabled
                                    ? () async {
                                        final id = int.tryParse(
                                          '${c['studentID'] ?? c['student_id']}',
                                        );
                                        if (id == null) return;
                                        try {
                                          final res = await context
                                              .read<ParentApi>()
                                              .fingerprintStudent(
                                                studentId: id,
                                                month: _month,
                                                year: _year,
                                              );
                                          final data =
                                              (res['data'] as Map?)
                                                  ?.cast<String, dynamic>() ??
                                              res;
                                          final days = data['days'];
                                          final dayRows = days is List
                                              ? days
                                                    .whereType<Map>()
                                                    .map(
                                                      (e) => e
                                                          .cast<
                                                            String,
                                                            dynamic
                                                          >(),
                                                    )
                                                    .toList()
                                              : <Map<String, dynamic>>[];
                                          if (!context.mounted) return;
                                          await Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) => _FpDaysPage(
                                                title:
                                                    '${c['full_name'] ?? ''}',
                                                days: dayRows,
                                              ),
                                            ),
                                          );
                                        } catch (e) {
                                          if (!context.mounted) return;
                                          showAppToast(
                                            context,
                                            friendlyError(e),
                                            error: true,
                                          );
                                        }
                                      }
                                    : null,
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FpDaysPage extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> days;

  const _FpDaysPage({required this.title, required this.days});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: title,
      subtitle: locale.t('Kalenda', 'Calendar'),
      body: days.isEmpty
          ? AppEmptyState(
              title: locale.t('Hakuna data', 'No data'),
              subtitle: locale.t(
                'Hakuna rekodi kwa kipindi hiki.',
                'No records for this period.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final d = days[i];
                final status = '${d['status'] ?? ''}';
                final ok = status == 'present';
                return AppListCard(
                  icon: Icons.fingerprint_rounded,
                  iconColor: ok ? AppColors.success : AppColors.warning,
                  title: '${d['date_label'] ?? d['date'] ?? ''}',
                  category: status,
                  meta: '${d['date'] ?? ''}',
                  status: '${d['label'] ?? status}',
                  statusColor: ok ? AppColors.success : AppColors.warning,
                );
              },
            ),
    );
  }
}
