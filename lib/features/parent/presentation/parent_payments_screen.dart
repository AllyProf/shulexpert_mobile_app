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
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../data/parent_api.dart';
import '../data/parent_nav.dart';
import '../data/parent_provider.dart';
import 'payment_methods_sheet.dart';

/// Make payment: bills + request control number (matches website table/cards).
class ParentPaymentsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;

  const ParentPaymentsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<ParentPaymentsScreen> createState() => _ParentPaymentsScreenState();
}

class _ParentPaymentsScreenState extends State<ParentPaymentsScreen> {
  bool _loading = true;
  String? _error;
  List<String> _years = const [];
  String _year = '${DateTime.now().year}';
  String? _feeType;
  String? _studentFilter; // null = all children (website default)
  final _search = TextEditingController();
  bool _searchOpen = false;
  List<Map<String, dynamic>> _payments = const [];
  Map<String, dynamic> _stats = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Embedded Pay tab is always mounted in IndexedStack — mark only when
      // opened as a standalone route (or when the Pay tab is selected).
      if (!widget.embedded) {
        context.read<ParentProvider>().markFeesRead();
      }
      _load();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _plainMoney(dynamic v) {
    final n = double.tryParse('$v'.replaceAll(',', ''));
    if (n == null) return '$v';
    final whole = n.round();
    return whole.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  DateTime? _parseDay(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    return DateTime.tryParse(t) ?? DateTime.tryParse(t.replaceFirst(' ', 'T'));
  }

  DateTime _nextFriday([DateTime? from]) {
    final d = from ?? DateTime.now();
    final add = (DateTime.friday - d.weekday + 7) % 7;
    return DateTime(d.year, d.month, d.day + (add == 0 ? 7 : add));
  }

  String _dueLabel(DateTime day, LocaleProvider locale) {
    const en = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const sw = [
      'Jumatatu',
      'Jumanne',
      'Jumatano',
      'Alhamisi',
      'Ijumaa',
      'Jumamosi',
      'Jumapili',
    ];
    final name = locale.isSwahili ? sw[day.weekday - 1] : en[day.weekday - 1];
    return name;
  }

  Map<String, dynamic>? _topUnpaid() {
    final unpaid = _payments.where((p) {
      final st = '${p['status'] ?? ''}'.toUpperCase();
      final paid = st.contains('PAID') &&
          !st.contains('INCOMPLETE') &&
          !st.contains('PARTIAL');
      final bal = double.tryParse('${p['balance'] ?? ''}'.replaceAll(',', ''));
      return !paid && (bal == null || bal > 0);
    }).toList();
    if (unpaid.isEmpty) return null;
    unpaid.sort((a, b) {
      final da = _parseDay('${a['due_date']}');
      final db = _parseDay('${b['due_date']}');
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return unpaid.first;
  }

  Future<void> _payNow(Map<String, dynamic> bill) async {
    await openPaymentMethods(
      context: context,
      locale: context.read<LocaleProvider>(),
      controlNumber: '${bill['control_number'] ?? ''}',
    );
  }

  String _money(dynamic v) {
    if (v == null) return '—';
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().payments(
        year: _year,
        studentId: _studentFilter,
        feeType: _feeType,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final stats = (data['statistics'] as Map?)?.cast<String, dynamic>() ?? {};
      final yearsRaw = data['years'] ?? data['available_years'];
      final years = yearsRaw is List
          ? yearsRaw.map((e) => '$e').toList()
          : <String>[];
      final list = data['payments'] ?? data['records'] ?? data['bills'];
      final rows = <Map<String, dynamic>>[];
      if (list is List) {
        for (final item in list) {
          if (item is! Map) continue;
          final m = item.cast<String, dynamic>();
          final student = (m['student'] as Map?)?.cast<String, dynamic>() ?? {};
          final payment = (m['payment'] as Map?)?.cast<String, dynamic>() ?? m;
          final first = '${student['first_name'] ?? ''}'.trim();
          final middle = '${student['middle_name'] ?? ''}'.trim();
          final last = '${student['last_name'] ?? ''}'.trim();
          final name = [
            first,
            if (middle.isNotEmpty) middle,
            if (last.isNotEmpty) last,
          ].join(' ');
          rows.add({
            'index': m['index'],
            'studentID':
                student['studentID'] ?? payment['studentID'] ?? m['studentID'],
            'student_name': name.isNotEmpty
                ? name
                : '${m['student_name'] ?? m['full_name'] ?? ''}',
            'admission_number':
                '${student['admission_number'] ?? m['admission_number'] ?? ''}',
            'class_label': [
              '${student['class'] ?? ''}',
              '${student['subclass'] ?? ''}',
            ].where((e) => e.trim().isNotEmpty).join(' '),
            'fee_type':
                '${payment['fee_type'] ?? m['fee_type'] ?? m['fee_name'] ?? ''}',
            'control_number':
                '${payment['control_number'] ?? m['control_number'] ?? ''}',
            'amount_required':
                payment['amount_required'] ?? m['amount_required'],
            'amount_paid': payment['amount_paid'] ?? m['amount_paid'],
            'balance': payment['balance'] ?? m['balance'],
            'status':
                '${payment['payment_status'] ?? m['payment_status'] ?? m['status'] ?? ''}',
            'payment_date':
                '${payment['payment_date'] ?? m['payment_date'] ?? ''}',
            'due_date':
                '${payment['due_date'] ?? m['due_date'] ?? m['deadline'] ?? ''}',
          });
        }
      }
      if (!mounted) return;
      setState(() {
        _stats = stats;
        if (years.isNotEmpty) {
          _years = years.toSet().toList();
          if (!_years.contains(_year)) _year = _years.first;
        }
        _payments = rows;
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

  Future<void> _requestControlNumber(Map<String, dynamic>? bill) async {
    final locale = context.read<LocaleProvider>();
    final existing = '${bill?['control_number'] ?? ''}'.trim();
    if (existing.isNotEmpty) {
      showAppToast(
        context,
        locale.t(
          'Control number tayari imetengenezwa',
          'Control number already generated',
        ),
        animate: false,
      );
      return;
    }
    final auth = context.read<AuthProvider>();
    final id = int.tryParse(
      '${bill?['studentID'] ?? _studentFilter ?? auth.selectedStudentId}',
    );
    if (id == null) {
      showAppToast(
        context,
        locale.t('Chagua mtoto kwanza', 'Select a child first'),
        error: true,
      );
      return;
    }
    try {
      final res = await context.read<ParentApi>().requestControlNumber(id);
      if (!mounted) return;
      toastControlNumber(context, locale, res);
      await _load();
    } catch (e) {
      if (!mounted) return;
      final err = friendlyError(e).toLowerCase();
      if (err.contains('already') || err.contains('tayari')) {
        showAppToast(
          context,
          locale.t(
            'Control number tayari imetengenezwa',
            'Control number already generated',
          ),
          animate: false,
        );
      } else {
        showAppToast(context, friendlyError(e), error: true);
      }
    }
  }

  Future<void> _openFilters(LocaleProvider locale) async {
    String year = _year;
    String? feeType = _feeType;
    String? studentFilter = _studentFilter;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            String childLabel;
            if (studentFilter == null) {
              childLabel = locale.t('Watoto wote', 'All children');
            } else {
              final auth = context.read<AuthProvider>();
              final match = auth.children.where(
                (c) => '${c['studentID']}' == studentFilter,
              );
              childLabel = match.isEmpty
                  ? studentFilter!
                  : '${match.first['full_name'] ?? studentFilter}';
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: MediaQuery.paddingOf(ctx).bottom + 16,
              ),
              child: Material(
                color: ctx.palette.sheet,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: ctx.palette.border,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        locale.t('Chuja malipo', 'Filter payments'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 16),
                      AppSheetField(
                        label: locale.t('Mwaka', 'Academic year'),
                        value: year,
                        placeholder: locale.t('Mwaka', 'Year'),
                        onTap: () async {
                          final options = _years.isEmpty ? [year] : _years;
                          final picked = await pickFromSheet(
                            context: ctx,
                            title: locale.t('Chagua mwaka', 'Choose year'),
                            options: [
                              for (final y in options)
                                AppPickerOption(id: y, label: y),
                            ],
                          );
                          if (picked == null) return;
                          setSheet(() => year = picked.id);
                        },
                      ),
                      const SizedBox(height: 10),
                      AppSheetField(
                        label: locale.t('Aina ya ada', 'Fee type'),
                        value: feeType,
                        placeholder: locale.t('Zote', 'All'),
                        onTap: () async {
                          final types = <String>{
                            for (final p in _payments)
                              if ('${p['fee_type']}'.trim().isNotEmpty)
                                '${p['fee_type']}',
                          }.toList()..sort();
                          final picked = await pickFromSheet(
                            context: ctx,
                            title: locale.t('Aina ya ada', 'Fee type'),
                            options: [
                              AppPickerOption(
                                id: 'all',
                                label: locale.t('Zote', 'All'),
                              ),
                              for (final t in types)
                                AppPickerOption(id: t, label: t),
                            ],
                          );
                          if (picked == null) return;
                          setSheet(
                            () => feeType =
                                picked.id == 'all' ? null : picked.id,
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      AppSheetField(
                        label: locale.t('Mtoto', 'Child'),
                        value: childLabel,
                        placeholder: locale.t('Watoto wote', 'All children'),
                        onTap: () async {
                          final auth = context.read<AuthProvider>();
                          final picked = await pickFromSheet(
                            context: ctx,
                            title: locale.t('Chagua mtoto', 'Choose child'),
                            options: [
                              AppPickerOption(
                                id: 'all',
                                label: locale.t(
                                  'Watoto wote',
                                  'All children',
                                ),
                              ),
                              for (final c in auth.children)
                                AppPickerOption(
                                  id: '${c['studentID']}',
                                  label: '${c['full_name'] ?? ''}',
                                  subtitle: '${c['class_label'] ?? ''}',
                                ),
                            ],
                          );
                          if (picked == null) return;
                          setSheet(
                            () => studentFilter =
                                picked.id == 'all' ? null : picked.id,
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 50,
                        child: FilledButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _year = year;
                              _feeType = feeType;
                              _studentFilter = studentFilter;
                            });
                            _load();
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            locale.t('Tumia vichujio', 'Apply filters'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _feeType = null;
                            _studentFilter = null;
                          });
                          _load();
                        },
                        child: Text(
                          locale.t('Futa vichujio', 'Clear filters'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final requiredAmt = _money(_stats['total_required'] ?? _stats['required']);
    final paidAmt = _money(_stats['total_paid'] ?? _stats['paid']);
    final balanceAmt = _money(
      _stats['total_balance'] ?? _stats['outstanding'] ?? _stats['balance'],
    );

    return AppScreenScaffold(
      title: locale.t('Fanya malipo', 'Make payment'),
      subtitle: locale.t(
        'Malipo na bili · $_year',
        'Payment and billing · $_year',
      ),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: locale.t('Tafuta', 'Search'),
          onPressed: () {
            setState(() => _searchOpen = !_searchOpen);
            if (!_searchOpen && _search.text.trim().isNotEmpty) {
              _search.clear();
              _load();
            }
          },
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        IconButton(
          tooltip: locale.t('Chuja', 'Filter'),
          onPressed: () => _openFilters(locale),
          icon: Badge(
            isLabelVisible: _feeType != null || _studentFilter != null,
            smallSize: 8,
            child: const Icon(Icons.filter_list_rounded, color: Colors.white),
          ),
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                if (_searchOpen) ...[
                  TextField(
                    controller: _search,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText: locale.t('Tafuta jina…', 'Search name…'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: context.palette.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_topUnpaid() != null) ...[
                  _payNowCard(locale, _topUnpaid()!),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        locale.t('Inahitajika', 'Required'),
                        requiredAmt,
                        lightBg: const Color(0xFFE6EEFF),
                        darkBg: const Color(0xFF1D293D),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatCard(
                        locale.t('Imelipwa', 'Paid'),
                        paidAmt,
                        lightBg: const Color(0xFFE8FCEB),
                        darkBg: const Color(0xFF162E1F),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatCard(
                        locale.t('Deni', 'Balance'),
                        balanceAmt,
                        lightBg: const Color(0xFFFDECF3),
                        darkBg: const Color(0xFF331B24),
                      ),
                    ),
                  ],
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
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _error!,
                              style: const TextStyle(color: AppColors.error),
                            ),
                          ),
                        const SizedBox(height: 10),
                        if (_payments.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 40),
                            child: AppEmptyState(
                              title: locale.t('Hakuna bili', 'No bills found'),
                              subtitle: locale.t(
                                'Badilisha vichujio au mwaka.',
                                'Try another year or clear filters.',
                              ),
                              imageHeight: 200,
                            ),
                          )
                        else
                          ..._payments.map((p) => _paymentCard(p, locale)),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _payNowCard(LocaleProvider locale, Map<String, dynamic> bill) {
    final amount = _plainMoney(bill['balance'] ?? bill['amount_required']);
    final due = _parseDay('${bill['due_date']}') ?? _nextFriday();
    final day = _dueLabel(due, locale);
    final name = '${bill['student_name'] ?? ''}'.trim();
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              locale.t(
                'Lipa $amount ifikapo $day',
                'Pay $amount by $day',
              ),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                name,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton.icon(
                onPressed: () => _payNow(bill),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                ),
                icon: const Icon(Icons.payments_rounded),
                label: Text(
                  locale.t('Lipa sasa', 'Pay now'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentCard(Map<String, dynamic> p, LocaleProvider locale) {
    final rawStatus = '${p['status'] ?? ''}'.toUpperCase();
    final paid =
        rawStatus.contains('PAID') &&
        !rawStatus.contains('INCOMPLETE') &&
        !rawStatus.contains('PARTIAL');
    final partial =
        rawStatus.contains('PARTIAL') || rawStatus.contains('INCOMPLETE');
    final statusColor = paid
        ? AppColors.success
        : (partial ? const Color(0xFFEF6C00) : AppColors.warning);
    final statusLabel = paid
        ? locale.t('Imelipwa', 'Paid')
        : (partial
              ? locale.t('Imelipwa sehemu', 'Partially paid')
              : locale.t('Haijalipwa', 'Pending'));
    final statusIcon = paid
        ? Icons.check_circle_rounded
        : (partial ? Icons.timelapse_rounded : Icons.schedule_rounded);

    final feeType = '${p['fee_type'] ?? ''}'.trim();
    final control = '${p['control_number'] ?? ''}'.trim();
    final admission = '${p['admission_number'] ?? ''}'.trim();
    final name = '${p['student_name'] ?? ''}'.trim();
    final details = [
      if (admission.isNotEmpty) admission,
      if (feeType.isNotEmpty) feeType,
    ].join(' · ');

    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.receipt_long_rounded,
                    color: statusColor,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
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
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 13,
                            color: palette.muted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(statusIcon, size: 15, color: statusColor),
                          const SizedBox(width: 5),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              decoration: BoxDecoration(
                color: context.palette.chip,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          paid
                              ? locale.t('Kiasi kilicholipwa', 'Amount paid')
                              : locale.t('Deni', 'Balance due'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          paid
                              ? _money(p['amount_paid'])
                              : _money(p['balance']),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: paid ? AppColors.success : AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!paid)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${locale.t('Imelipwa', 'Paid')} ${_money(p['amount_paid'])}',
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.success,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${locale.t('Kati ya', 'of')} ${_money(p['amount_required'])}',
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (control.isNotEmpty) ...[
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: control));
                  if (!mounted) return;
                  HapticFeedback.selectionClick();
                  showAppToast(
                    context,
                    locale.t(
                      'Namba ya control imenakiliwa',
                      'Control number copied',
                    ),
                  );
                },
                child: Row(
                  children: [
                    Icon(
                      Icons.confirmation_number_outlined,
                      size: 16,
                      color: palette.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${locale.t('Control number', 'Control number')}: ',
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        control,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ],
            if (!paid) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () => _requestControlNumber(p),
                  icon: Icon(
                    control.isNotEmpty
                        ? Icons.check_circle_outline_rounded
                        : Icons.payments_rounded,
                    size: 18,
                  ),
                  label: Text(
                    control.isNotEmpty
                        ? locale.t(
                            'Control number tayari',
                            'Control number ready',
                          )
                        : locale.t(
                            'Omba control number',
                            'Request control number',
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: control.isNotEmpty
                        ? const Color(0xFF2E7D32)
                        : AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color lightBg;
  final Color darkBg;

  const _StatCard(
    this.label,
    this.value, {
    required this.lightBg,
    required this.darkBg,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : const Color(0xFF1F2328);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: BoxDecoration(
        color: palette.isDark ? darkBg : lightBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: ink.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
