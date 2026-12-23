import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../parent/data/parent_api.dart';
import '../../parent/data/parent_nav.dart';
import '../../parent/data/parent_provider.dart';

/// Parent Fees Summary (`GET /api/v1/parent/fees-summary`).
class FeesScreen extends StatefulWidget {
  final bool embedded;

  const FeesScreen({super.key, this.embedded = false});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _academicYears = const [];
  int? _selectedAcademicYearId;
  String _selectedYearLabel = '';
  List<Map<String, dynamic>> _summary = const [];
  final Set<int> _requestingControlFor = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ParentProvider>().markFeesRead();
      _load();
    });
  }

  Future<void> _load({int? academicYearId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().feesSummary(
        academicYearId: academicYearId ?? _selectedAcademicYearId,
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;

      final rawYears = data['academic_years'];
      final years = rawYears is List
          ? rawYears
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];

      final filters = (data['filters'] as Map?)?.cast<String, dynamic>() ?? {};
      int? activeId = int.tryParse('${filters['academic_yearID'] ?? ''}');
      String activeLabel = '${filters['label'] ?? filters['year'] ?? ''}'
          .trim();

      if (activeId == null && years.isNotEmpty) {
        final selected = years.firstWhere(
          (y) => y['is_selected'] == true,
          orElse: () => years.first,
        );
        activeId = int.tryParse('${selected['academic_yearID'] ?? ''}');
        activeLabel =
            '${selected['label'] ?? selected['calendar_year'] ?? ''}'.trim();
      }

      final rawSummary = data['summary'];
      final summary = rawSummary is List
          ? rawSummary
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _academicYears = years;
        _selectedAcademicYearId = activeId;
        _selectedYearLabel = activeLabel;
        _summary = summary;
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

  Future<void> _pickAcademicYear(LocaleProvider locale) async {
    if (_academicYears.isEmpty) return;
    final picked = await showAppPickerSheet(
      context: context,
      title: locale.t('Chagua mwaka wa masomo', 'Choose academic year'),
      searchHint: locale.t('Tafuta mwaka…', 'Search year'),
      options: [
        for (final y in _academicYears)
          AppPickerOption(
            id: '${y['academic_yearID'] ?? y['calendar_year'] ?? y['label']}',
            label: '${y['label'] ?? y['calendar_year'] ?? ''}'.trim(),
            subtitle: y['is_selected'] == true
                ? locale.t('Inayotumika sasa', 'Current')
                : null,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    final nextId = int.tryParse(picked.id);
    if (nextId == null || nextId == _selectedAcademicYearId) return;
    setState(() {
      _selectedAcademicYearId = nextId;
      _selectedYearLabel = picked.label;
    });
    await _load(academicYearId: nextId);
  }

  Future<void> _requestControlNumber(
    int studentId,
    LocaleProvider locale,
  ) async {
    if (_requestingControlFor.contains(studentId)) return;
    setState(() => _requestingControlFor.add(studentId));
    try {
      final res = await context.read<ParentApi>().requestControlNumber(
        studentId,
      );
      if (!mounted) return;
      toastControlNumber(context, locale, res);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _requestingControlFor.remove(studentId));
    }
  }

  void _copyControlNumber(String controlNumber, LocaleProvider locale) {
    Clipboard.setData(ClipboardData(text: controlNumber));
    showAppToast(
      context,
      locale.t(
        'Control number imenakiliwa: $controlNumber',
        'Control number copied: $controlNumber',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_summary.isEmpty) {
      body = AppEmptyState(
        title: locale.t('Hakuna data ya ada', 'No fee summary yet'),
        subtitle: locale.t(
          'Muhtasari wa ada wa watoto wako utaonekana hapa.',
          'Fee summaries for your children will appear here.',
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: _summary.length,
          separatorBuilder: (_, _) => const SizedBox(height: 14),
          itemBuilder: (context, i) {
            final item = _summary[i];
            final studentId = int.tryParse('${item['studentID'] ?? ''}');
            return _ChildFeeSummaryCard(
              item: item,
              locale: locale,
              requestingControl:
                  studentId != null &&
                  _requestingControlFor.contains(studentId),
              onCopyControl: (cn) => _copyControlNumber(cn, locale),
              onRequestControl: studentId == null
                  ? null
                  : () => _requestControlNumber(studentId, locale),
            );
          },
        ),
      );
    }

    return AppScreenScaffold(
      title: locale.t('Muhtasari wa ada', 'Fees summary'),
      subtitle: _selectedYearLabel.isEmpty
          ? locale.t('Salio kwa kila mtoto', 'Balances per child')
          : locale.t(
              'Mwaka wa masomo $_selectedYearLabel',
              'Academic year $_selectedYearLabel',
            ),
      showBack: !widget.embedded,
      actions: [
        if (_academicYears.isNotEmpty)
          IconButton(
            tooltip: locale.t('Chagua mwaka', 'Switch academic year'),
            onPressed: () => _pickAcademicYear(locale),
            icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
          ),
      ],
      body: ColoredBox(color: palette.page, child: body),
    );
  }
}

class _ChildFeeSummaryCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final LocaleProvider locale;
  final bool requestingControl;
  final ValueChanged<String> onCopyControl;
  final VoidCallback? onRequestControl;

  const _ChildFeeSummaryCard({
    required this.item,
    required this.locale,
    required this.requestingControl,
    required this.onCopyControl,
    required this.onRequestControl,
  });

  String _money(dynamic v) {
    if (v == null) return 'TZS 0';
    final n = double.tryParse('$v'.replaceAll(',', ''));
    if (n == null) return '$v';
    final fixed = n == n.roundToDouble()
        ? n.toStringAsFixed(0)
        : n.toStringAsFixed(2);
    final parts = fixed.split('.');
    final withCommas = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return parts.length > 1 && parts[1] != '00'
        ? 'TZS $withCommas.${parts[1]}'
        : 'TZS $withCommas';
  }

  double _num(dynamic v) => double.tryParse('${v ?? 0}'.replaceAll(',', '')) ?? 0;

  ({Color bg, Color fg}) _statusColors(String status, bool isDark) {
    final s = status.toLowerCase();
    if (s == 'paid') {
      return (
        bg: isDark
            ? const Color(0xFF2E7D32).withValues(alpha: 0.22)
            : const Color(0xFFE8F5E9),
        fg: isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
      );
    }
    if (s.contains('incomplete') || s.contains('partial')) {
      return (
        bg: isDark
            ? const Color(0xFFB26A00).withValues(alpha: 0.24)
            : const Color(0xFFFFF4E5),
        fg: isDark ? const Color(0xFFFFB74D) : const Color(0xFFB26A00),
      );
    }
    if (s.contains('pending')) {
      return (
        bg: isDark
            ? const Color(0xFF1565C0).withValues(alpha: 0.24)
            : const Color(0xFFE3F2FD),
        fg: isDark ? const Color(0xFF64B5F6) : const Color(0xFF1565C0),
      );
    }
    return (
      bg: isDark
          ? AppColors.primary.withValues(alpha: 0.24)
          : const Color(0xFFFFEBEE),
      fg: isDark ? const Color(0xFFEF9A9A) : AppColors.primary,
    );
  }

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

    final name = '${item['student_name'] ?? item['full_name'] ?? '—'}'.trim();
    final cls = '${item['class'] ?? item['class_label'] ?? ''}'.trim();
    final adm = '${item['admission_number'] ?? ''}'.trim();

    final tuition = (item['tuition_fees'] as Map?)?.cast<String, dynamic>();
    final other = (item['other_fees'] as Map?)?.cast<String, dynamic>();
    final total = (item['total'] as Map?)?.cast<String, dynamic>() ?? const {};

    final totalReq = _num(total['required']);
    final totalPaid = _num(total['paid']);
    final totalBal = _num(total['balance']);

    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border, width: 0.9),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Student header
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
                child: Icon(Icons.person_outline_rounded, size: 24, color: ink),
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
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (cls.isNotEmpty) cls.toUpperCase(),
                        if (adm.isNotEmpty) adm,
                      ].join(' · '),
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
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Total summary bar (Required / Paid / Balance)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: palette.isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF9F9FB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border, width: 0.8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TotalMetric(
                    label: locale.t('Jumla', 'Required'),
                    value: _money(totalReq),
                    color: ink,
                  ),
                ),
                Container(width: 1, height: 28, color: palette.border),
                Expanded(
                  child: _TotalMetric(
                    label: locale.t('Imelipwa', 'Paid'),
                    value: _money(totalPaid),
                    color: const Color(0xFF2E7D32),
                  ),
                ),
                Container(width: 1, height: 28, color: palette.border),
                Expanded(
                  child: _TotalMetric(
                    label: locale.t('Salio', 'Balance'),
                    value: _money(totalBal),
                    color: totalBal > 0
                        ? AppColors.primary
                        : const Color(0xFF2E7D32),
                  ),
                ),
              ],
            ),
          ),

          if (tuition != null) ...[
            const SizedBox(height: 12),
            _buildFeeBlock(
              context,
              title: locale.t('Ada ya Masomo', 'Tuition Fees'),
              fee: tuition,
              ink: ink,
            ),
          ],

          if (other != null) ...[
            const SizedBox(height: 10),
            _buildFeeBlock(
              context,
              title: locale.t('Ada Nyingine', 'Other Fees'),
              fee: other,
              ink: ink,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeeBlock(
    BuildContext context, {
    required String title,
    required Map<String, dynamic> fee,
    required Color ink,
  }) {
    final palette = context.palette;
    final status = '${fee['status'] ?? ''}'.trim();
    final stColors = _statusColors(status, palette.isDark);
    final controlNumber = '${fee['control_number'] ?? ''}'.trim();
    final req = _num(fee['required']);
    final paid = _num(fee['paid']);
    final bal = _num(fee['balance']);
    final installments = (fee['installments'] is List)
        ? (fee['installments'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : const <Map<String, dynamic>>[];
    final otherDetails = (fee['other_fees_details'] is List)
        ? (fee['other_fees_details'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : const <Map<String, dynamic>>[];

    return Container(
      padding: const EdgeInsets.all(12),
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
                  title,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              if (status.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: stColors.bg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: stColors.fg,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MiniAmount(
                  label: locale.t('Inahitajika', 'Required'),
                  value: _money(req),
                  color: ink,
                ),
              ),
              Expanded(
                child: _MiniAmount(
                  label: locale.t('Imelipwa', 'Paid'),
                  value: _money(paid),
                  color: const Color(0xFF2E7D32),
                ),
              ),
              Expanded(
                child: _MiniAmount(
                  label: locale.t('Salio', 'Balance'),
                  value: _money(bal),
                  color: bal > 0 ? AppColors.primary : const Color(0xFF2E7D32),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Control number dashed box (matches web design) or Request button
          _ControlNumberBox(
            label: title.toLowerCase().contains('other')
                ? locale.t('OTHER FEES CONTROL NUMBER', 'OTHER FEES CONTROL NUMBER')
                : locale.t('TUITION CONTROL NUMBER', 'TUITION CONTROL NUMBER'),
            controlNumber: controlNumber,
            requesting: requestingControl,
            locale: locale,
            onCopy: controlNumber.isNotEmpty
                ? () => onCopyControl(controlNumber)
                : null,
            onRequest: onRequestControl,
          ),

          if (installments.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _showInstallmentsSheet(
                  context,
                  title: title,
                  installments: installments,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.45),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: Text(
                  locale.t(
                    'Angalia Awamu (${installments.length})',
                    'View Installments (${installments.length})',
                  ),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],

          if (otherDetails.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final d in otherDetails)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 6,
                      color: palette.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${d['name'] ?? d['fee_name'] ?? d['title'] ?? ''}',
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                    ),
                    Text(
                      _money(d['amount'] ?? d['required']),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TotalMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _TotalMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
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
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniAmount extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniAmount({
    required this.label,
    required this.value,
    required this.color,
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
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

void _showInstallmentsSheet(
  BuildContext context, {
  required String title,
  required List<Map<String, dynamic>> installments,
}) {
  final palette = context.palette;
  final locale = context.read<LocaleProvider>();
  final ink = palette.isDark ? palette.text : Colors.black;

  String money(dynamic v) {
    if (v == null) return 'TZS 0';
    final n = double.tryParse('$v'.replaceAll(',', ''));
    if (n == null) return '$v';
    final fixed = n == n.roundToDouble()
        ? n.toStringAsFixed(0)
        : n.toStringAsFixed(2);
    final parts = fixed.split('.');
    final withCommas = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return parts.length > 1 && parts[1] != '00'
        ? 'TZS $withCommas.${parts[1]}'
        : 'TZS $withCommas';
  }

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: palette.card,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$title — ${locale.t('Awamu za Malipo', 'Installments')}',
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: Icon(Icons.close_rounded, color: palette.muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.55,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: installments.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final inst = installments[i];
                    final name = '${inst['installment_name'] ?? '—'}'.trim();
                    final type = '${inst['installment_type'] ?? ''}'.trim();
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: palette.isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : const Color(0xFFFFF5F5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: palette.isDark
                              ? AppColors.primary.withValues(alpha: 0.28)
                              : const Color(0xFFF2D0D0),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: ink,
                                  ),
                                ),
                                if (type.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    type,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Text(
                            money(inst['amount']),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ControlNumberBox extends StatelessWidget {
  final String label;
  final String controlNumber;
  final bool requesting;
  final LocaleProvider locale;
  final VoidCallback? onCopy;
  final VoidCallback? onRequest;

  const _ControlNumberBox({
    required this.label,
    required this.controlNumber,
    required this.requesting,
    required this.locale,
    required this.onCopy,
    required this.onRequest,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final bg = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.12)
        : const Color(0xFFFFF5F5);
    final dashColor = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.55)
        : const Color(0xFF940000).withValues(alpha: 0.55);

    return CustomPaint(
      painter: _DashedBorderPainter(color: dashColor),
      child: Material(
        color: bg,
        child: InkWell(
          onTap: onCopy,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 6),
                if (controlNumber.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          controlNumber,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                            color: ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    locale.t('Haijatolewa bado', 'Not generated yet'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.muted,
                    ),
                  ),
                  if (onRequest != null) ...[
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: requesting ? null : onRequest,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: requesting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.confirmation_number_outlined,
                              size: 16,
                            ),
                      label: Text(
                        locale.t(
                          'Omba Control Number',
                          'Request Control Number',
                        ),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;

  const _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    const dashWidth = 4.0;
    const dashSpace = 4.0;

    void drawDashedLine(Offset start, Offset end) {
      final total = (end - start).distance;
      final dir = (end - start) / total;
      double dist = 0;
      while (dist < total) {
        final next = (dist + dashWidth).clamp(0.0, total);
        canvas.drawLine(start + dir * dist, start + dir * next, paint);
        dist += dashWidth + dashSpace;
      }
    }

    drawDashedLine(Offset.zero, Offset(size.width, 0));
    drawDashedLine(Offset(size.width, 0), Offset(size.width, size.height));
    drawDashedLine(Offset(size.width, size.height), Offset(0, size.height));
    drawDashedLine(Offset(0, size.height), Offset.zero);
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
