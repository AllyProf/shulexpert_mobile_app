import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/hostel_api.dart';

const hostelGreen = Color(0xFF2E7D32);
const hostelRed = Color(0xFFC62828);
const hostelBlue = Color(0xFF1565C0);
const hostelOrange = Color(0xFFEF6C00);

int? hostelInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}

String hostelTodayIso() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

/// Picks Morning vs Night from the clock for boarding roll call.
/// Morning window: 05:00–14:59; Night covers late afternoon through overnight.
String hostelDefaultSession() {
  final hour = DateTime.now().hour;
  if (hour >= 5 && hour < 15) return 'Morning';
  return 'Night';
}

Color hostelSeverityColor(String severity) {
  switch (severity.toLowerCase()) {
    case 'severe':
      return hostelRed;
    case 'moderate':
      return hostelOrange;
    default:
      return hostelBlue;
  }
}

Color hostelStatusColor(String status) {
  switch (status.toLowerCase()) {
    case 'present':
    case 'recovered':
      return hostelGreen;
    case 'absent':
    case 'hospital':
      return hostelRed;
    case 'permission':
      return hostelBlue;
    case 'sick':
      return hostelOrange;
    default:
      return const Color(0xFF6B7280);
  }
}

/// Clean full-width Morning / Night segmented tab bar used below the header
/// across Hostel Home, Roll Call, and Report screens.
class HostelSessionTabs extends StatelessWidget {
  final String session;
  final ValueChanged<String> onChanged;

  const HostelSessionTabs({
    super.key,
    required this.session,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final suggested = hostelDefaultSession();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          _SessionSegment(
            label: l.t('Asubuhi', 'Morning'),
            icon: Icons.wb_sunny_outlined,
            selected: session.toLowerCase() == 'morning',
            suggested: suggested == 'Morning',
            onTap: () => onChanged('Morning'),
          ),
          _SessionSegment(
            label: l.t('Usiku', 'Night'),
            icon: Icons.nightlight_outlined,
            selected: session.toLowerCase() == 'night',
            suggested: suggested == 'Night',
            onTap: () => onChanged('Night'),
          ),
        ],
      ),
    );
  }
}

/// Shared date picker helper for AppScreenScaffold header actions.
Future<String?> pickHostelDate(BuildContext context, String currentIso) async {
  final initial = DateTime.tryParse(currentIso) ?? DateTime.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2023),
    lastDate: DateTime.now().add(const Duration(days: 30)),
    builder: (ctx, child) => Theme(
      data: Theme.of(ctx).copyWith(
        colorScheme: Theme.of(
          ctx,
        ).colorScheme.copyWith(primary: AppColors.primary),
      ),
      child: child!,
    ),
  );
  if (picked == null) return null;
  return '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
}

/// Shared block picker helper for AppScreenScaffold header actions.
Future<int?> pickHostelBlock(
  BuildContext context, {
  required List<Map<String, dynamic>> blocks,
}) async {
  if (blocks.length <= 1) return null;
  final l = context.read<LocaleProvider>();
  final picked = await showAppPickerSheet(
    context: context,
    title: l.t('Chagua bweni', 'Select hostel block'),
    options: [
      for (final b in blocks)
        AppPickerOption(
          id: '${b['blockID']}',
          label: s(b['block_name']),
          subtitle: [
            s(b['location']),
            s(b['block_sex']),
          ].where((e) => e.isNotEmpty).join(' · '),
          icon: Icons.apartment_rounded,
        ),
    ],
  );
  return picked == null ? null : int.tryParse(picked.id);
}

/// Compact Block + Date + Morning/Night session filter bar shared across
/// Hostel Home, Roll Call, and Report screens.
class HostelFilterBar extends StatelessWidget {
  final List<Map<String, dynamic>> blocks;
  final int? selectedBlockId;
  final String? selectedBlockName;
  final String date;
  final String session;
  final bool showDateAndSession;
  final ValueChanged<int>? onBlockChanged;
  final ValueChanged<String>? onDateChanged;
  final ValueChanged<String>? onSessionChanged;

  const HostelFilterBar({
    super.key,
    required this.blocks,
    required this.selectedBlockId,
    required this.selectedBlockName,
    required this.date,
    required this.session,
    this.showDateAndSession = true,
    this.onBlockChanged,
    this.onDateChanged,
    this.onSessionChanged,
  });

  Future<void> _pickBlock(BuildContext context) async {
    if (blocks.length <= 1 || onBlockChanged == null) return;
    final l = context.read<LocaleProvider>();
    final picked = await showAppPickerSheet(
      context: context,
      title: l.t('Chagua bweni', 'Select hostel block'),
      options: [
        for (final b in blocks)
          AppPickerOption(
            id: '${b['blockID']}',
            label: s(b['block_name']),
            subtitle: [
              s(b['location']),
              s(b['block_sex']),
            ].where((e) => e.isNotEmpty).join(' · '),
            icon: Icons.apartment_rounded,
          ),
      ],
    );
    if (picked == null) return;
    final id = int.tryParse(picked.id);
    if (id != null) onBlockChanged!(id);
  }

  Future<void> _pickDate(BuildContext context) async {
    if (onDateChanged == null) return;
    final initial = DateTime.tryParse(date) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2023),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(
            ctx,
          ).colorScheme.copyWith(primary: AppColors.primary),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    final iso =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    onDateChanged!(iso);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final hasMultipleBlocks = blocks.length > 1;
    final blockLabel = (selectedBlockName ?? '').trim().isNotEmpty
        ? selectedBlockName!.trim()
        : (blocks.isNotEmpty
              ? s(blocks.first['block_name'])
              : l.t('Bweni', 'Block'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: hasMultipleBlocks ? () => _pickBlock(context) : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.apartment_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          blockLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.text,
                          ),
                        ),
                      ),
                      if (hasMultipleBlocks)
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: palette.muted,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (showDateAndSession) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _pickDate(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 14,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        date,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        if (showDateAndSession && onSessionChanged != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                _SessionSegment(
                  label: l.t('Asubuhi', 'Morning'),
                  icon: Icons.wb_sunny_outlined,
                  selected: session.toLowerCase() == 'morning',
                  onTap: () => onSessionChanged!('Morning'),
                ),
                _SessionSegment(
                  label: l.t('Usiku', 'Night'),
                  icon: Icons.nightlight_outlined,
                  selected: session.toLowerCase() == 'night',
                  onTap: () => onSessionChanged!('Night'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionSegment extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool suggested;
  final VoidCallback onTap;

  const _SessionSegment({
    required this.label,
    required this.icon,
    required this.selected,
    this.suggested = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : palette.muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : palette.text,
                  ),
                ),
              ),
              if (suggested) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.22)
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    l.t('Sasa', 'Now'),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : AppColors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared card for displaying an active or resolved sick report.
class HostelSickCard extends StatelessWidget {
  final Map<String, dynamic> report;
  final VoidCallback? onFollowUp;

  const HostelSickCard({
    super.key,
    required this.report,
    this.onFollowUp,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final studentName = s(
      report['student_name'] ??
          asMap(report['student'])['full_name'] ??
          report['full_name'],
    );
    final className = s(
      report['class_name'] ?? asMap(report['student'])['class_name'],
    );
    final bedLabel = s(
      report['bed_label'] ?? asMap(report['bed'])['label'],
    );
    final symptoms = s(report['symptoms']);
    final severity = s(report['severity']).isEmpty
        ? 'mild'
        : s(report['severity']);
    final status = s(report['status']).isEmpty ? 'Sick' : s(report['status']);
    final details = s(report['details']);
    final actionTaken = s(report['action_taken']);
    final notes = s(report['notes'] ?? report['resolution_notes']);
    final reportedAt = s(
      report['reported_at'] ?? report['created_at'] ?? report['updated_at'],
    );

    final sevColor = hostelSeverityColor(severity);
    final stColor = hostelStatusColor(status);
    final isResolved = status.toLowerCase() == 'recovered';
    final sevLabel = severity[0].toUpperCase() + severity.substring(1);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08101828),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Icon + Name + single Status pill
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: stColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isResolved
                      ? Icons.check_circle_outline_rounded
                      : Icons.medical_services_rounded,
                  color: stColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      studentName.isEmpty
                          ? l.t('Mwanafunzi', 'Student')
                          : studentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                    if (className.isNotEmpty || bedLabel.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          [
                            className,
                            bedLabel,
                          ].where((e) => e.isNotEmpty).join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 11.5,
                            color: palette.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _MiniPill(label: status, color: stColor),
            ],
          ),
          const SizedBox(height: 11),
          // Symptoms + Severity inline strip
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _MiniPill(
                label: sevLabel,
                color: sevColor,
                outlined: true,
              ),
              if (symptoms.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    symptoms,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (details.isNotEmpty || actionTaken.isNotEmpty || notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: palette.page,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  if (actionTaken.isNotEmpty) ...[
                    if (details.isNotEmpty) const SizedBox(height: 5),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.medication_outlined,
                          size: 14,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '${l.t('Hatua', 'Action')}: $actionTaken',
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (notes.isNotEmpty) ...[
                    if (details.isNotEmpty || actionTaken.isNotEmpty)
                      const SizedBox(height: 5),
                    Text(
                      '${l.t('Maelezo', 'Notes')}: $notes',
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (reportedAt.isNotEmpty || (!isResolved && onFollowUp != null)) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: palette.border),
            const SizedBox(height: 9),
            Row(
              children: [
                if (reportedAt.isNotEmpty)
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: palette.muted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            reportedAt,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 11,
                              color: palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  const Spacer(),
                if (!isResolved && onFollowUp != null)
                  FilledButton.icon(
                    onPressed: onFollowUp,
                    icon: const Icon(Icons.edit_note_rounded, size: 15),
                    label: Text(
                      l.t('Fuatilia', 'Follow up'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool outlined;

  const _MiniPill({
    required this.label,
    required this.color,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: outlined
            ? color.withValues(alpha: 0.08)
            : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: outlined
            ? Border.all(color: color.withValues(alpha: 0.35))
            : null,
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

/// Native bottom-sheet form for `POST /api/v1/hostel/sick`.
Future<String?> showReportSickSheet(
  BuildContext context, {
  required int blockId,
  required List<Map<String, dynamic>> students,
  int? preselectedStudentId,
}) async {
  final api = context.read<HostelApi>();
  final l = context.read<LocaleProvider>();
  final symptoms = TextEditingController();
  final details = TextEditingController();
  final actionTaken = TextEditingController();

  int? selectedStudentId = preselectedStudentId;
  String? selectedStudentName;
  if (preselectedStudentId != null) {
    final match = students.cast<Map<String, dynamic>?>().firstWhere(
      (st) => hostelInt(st?['studentID']) == preselectedStudentId,
      orElse: () => null,
    );
    if (match != null) selectedStudentName = s(match['full_name']);
  }

  String severity = 'moderate';
  String status = 'Sick';

  try {
    return await showFormSheet(
      context: context,
      title: l.t('Ripoti mwanafunzi mgonjwa', 'Report sick student'),
      submitLabel: l.t('Wasilisha', 'Submit report'),
      fields: (ctx, set) => [
        AppSheetField(
          label: '${l.t('Mwanafunzi', 'Student')} *',
          value: selectedStudentName,
          error: FormSheetScope.errorFor(ctx, 'student'),
          placeholder: l.t('Chagua mwanafunzi…', 'Select student…'),
          icon: Icons.person_search_rounded,
          onTap: () async {
            final picked = await showAppPickerSheet(
              context: ctx,
              title: l.t('Chagua mwanafunzi', 'Select student'),
              searchHint: l.t('Tafuta jina au chumba…', 'Search name or room…'),
              options: [
                for (final st in students)
                  AppPickerOption(
                    id: '${st['studentID']}',
                    label: s(st['full_name']),
                    subtitle: [
                      s(st['class_name']),
                      s(asMap(st['bed'])['label']),
                    ].where((e) => e.isNotEmpty).join(' · '),
                    icon: Icons.person_outline_rounded,
                  ),
              ],
            );
            if (picked == null) return;
            set(() {
              selectedStudentId = int.tryParse(picked.id);
              selectedStudentName = picked.label;
            });
          },
        ),
        BoardTextField(
          label: '${l.t('Dalili', 'Symptoms')} *',
          controller: symptoms,
          errorKey: 'symptoms',
          hint: l.t('Mfano: Homa kali, maumivu ya kichwa', 'e.g. High fever'),
        ),
        _ChoiceRow(
          label: l.t('Ukali wa ugonjwa', 'Severity'),
          options: [
            ('mild', l.t('Kawaida', 'Mild'), hostelBlue),
            ('moderate', l.t('Wastani', 'Moderate'), hostelOrange),
            ('severe', l.t('Mkali', 'Severe'), hostelRed),
          ],
          selected: severity,
          onSelected: (v) => set(() => severity = v),
        ),
        const SizedBox(height: 12),
        _ChoiceRow(
          label: l.t('Hali ya sasa', 'Status'),
          options: [
            ('Sick', l.t('Mgonjwa', 'Sick'), hostelOrange),
            ('Hospital', l.t('Hospitali', 'Hospital'), hostelRed),
          ],
          selected: status,
          onSelected: (v) => set(() => status = v),
        ),
        const SizedBox(height: 12),
        BoardTextField(
          label: l.t('Maelezo zaidi', 'Details'),
          controller: details,
          hint: l.t('Mfano: Joto 38.5C', 'e.g. Temperature 38.5C'),
          maxLines: 2,
        ),
        BoardTextField(
          label: l.t('Hatua iliyochukuliwa', 'Action taken'),
          controller: actionTaken,
          hint: l.t('Mfano: Amepewa paracetamol', 'e.g. Given paracetamol'),
        ),
      ],
      onSubmit: () async {
        if (selectedStudentId == null) {
          throw FormError(
            l.t('Chagua mwanafunzi kwanza', 'Please select a student'),
            field: 'student',
          );
        }
        if (symptoms.text.trim().isEmpty) {
          throw FormError(
            l.t('Dalili zinahitajika', 'Symptoms are required'),
            field: 'symptoms',
          );
        }
        final res = await api.reportSick(
          blockId: blockId,
          studentId: selectedStudentId!,
          symptoms: symptoms.text.trim(),
          severity: severity,
          status: status,
          details: details.text.trim(),
          actionTaken: actionTaken.text.trim(),
        );
        if (res['success'] == false) {
          throw FormError(
            s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Ripoti ya mgonjwa imehifadhiwa', 'Sick report submitted')
            : s(res['message']);
      },
    );
  } finally {
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      symptoms.dispose();
      details.dispose();
      actionTaken.dispose();
    });
  }
}

/// Native bottom-sheet form for `POST /api/v1/hostel/sick/{sickReportID}`.
Future<String?> showSickFollowUpSheet(
  BuildContext context, {
  required Map<String, dynamic> report,
}) async {
  final api = context.read<HostelApi>();
  final l = context.read<LocaleProvider>();
  final sickReportId = hostelInt(
    report['sickReportID'] ?? report['id'] ?? report['sick_report_id'],
  );
  if (sickReportId == null) return null;

  final notes = TextEditingController();
  final currentStatus = s(report['status']);
  String status = currentStatus.toLowerCase() == 'hospital'
      ? 'Recovered'
      : 'Recovered';
  final studentName = s(
    report['student_name'] ??
        asMap(report['student'])['full_name'] ??
        report['full_name'],
  );

  try {
    return await showFormSheet(
      context: context,
      title: studentName.isEmpty
          ? l.t('Fuatilia mgonjwa', 'Sick report follow-up')
          : studentName,
      submitLabel: l.t('Hifadhi', 'Save update'),
      fields: (ctx, set) => [
        _ChoiceRow(
          label: l.t('Hali mpya', 'New status'),
          options: [
            ('Recovered', l.t('Amepona', 'Recovered'), hostelGreen),
            ('Hospital', l.t('Hospitali', 'Hospital'), hostelRed),
          ],
          selected: status,
          onSelected: (v) => set(() => status = v),
        ),
        const SizedBox(height: 12),
        BoardTextField(
          label: l.t('Maelezo ya ufuatiliaji', 'Follow-up notes'),
          controller: notes,
          hint: l.t(
            'Mfano: Amepona kabisa na amerudi darasani.',
            'e.g. Fully recovered and back to class.',
          ),
          maxLines: 3,
        ),
      ],
      onSubmit: () async {
        final res = await api.updateSickReport(
          sickReportId: sickReportId,
          status: status,
          notes: notes.text.trim(),
        );
        if (res['success'] == false) {
          throw FormError(
            s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Taarifa imesasishwa', 'Sick report updated')
            : s(res['message']);
      },
    );
  } finally {
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      notes.dispose();
    });
  }
}

class _ChoiceRow extends StatelessWidget {
  final String label;
  final List<(String, String, Color)> options;
  final String selected;
  final ValueChanged<String> onSelected;

  const _ChoiceRow({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => onSelected(options[i].$1),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: selected == options[i].$1
                          ? options[i].$3
                          : palette.card,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected == options[i].$1
                            ? options[i].$3
                            : palette.border,
                      ),
                    ),
                    child: Text(
                      options[i].$2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected == options[i].$1
                            ? Colors.white
                            : palette.text,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
