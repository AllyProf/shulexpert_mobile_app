import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/parent_api.dart';

const _green = Color(0xFF2E7D32);
const _orange = Color(0xFFEF6C00);
const _red = Color(0xFFC62828);

String _money(dynamic v, {bool compact = false}) {
  if (v == null) return compact ? '0' : 'TZS 0';
  final n = double.tryParse('$v'.replaceAll(',', ''));
  if (n == null) return '$v';
  if (compact) {
    final abs = n.abs();
    String body;
    if (abs >= 1000000) {
      body = '${(n / 1000000).toStringAsFixed(abs >= 10000000 ? 0 : 1)}M';
    } else if (abs >= 1000) {
      body = '${(n / 1000).toStringAsFixed(abs >= 10000 ? 0 : 1)}k';
    } else {
      body = n == n.roundToDouble()
          ? n.toStringAsFixed(0)
          : n.toStringAsFixed(0);
    }
    return body.replaceAll('.0', '');
  }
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

String _when(dynamic v) {
  final raw = s(v);
  if (raw.isEmpty) return '';
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  final local = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year}';
}

String _studentName(Map<String, dynamic> student, Map<String, dynamic> child) {
  final name = s(
    student['name'] ??
        student['full_name'] ??
        child['full_name'] ??
        child['name'],
  );
  return name.isEmpty ? '—' : name;
}

String _studentClass(Map<String, dynamic> student, Map<String, dynamic> child) {
  final cls = s(
    student['class_label'] ??
        child['class_label'] ??
        student['class'] ??
        child['class'] ??
        student['admission_number'] ??
        child['admission_number'],
  );
  return cls;
}

int _studentId(Map<String, dynamic> student, Map<String, dynamic> child) {
  return asInt(student['studentID'] ?? child['studentID'] ?? child['id']) ?? 0;
}

IconData _txIcon(String type) {
  switch (type) {
    case 'deposit':
      return Icons.south_west_rounded;
    case 'purchase':
      return Icons.shopping_bag_outlined;
    case 'cash_to_student':
      return Icons.payments_outlined;
    default:
      return Icons.receipt_long_outlined;
  }
}

Color _txColor(String type) {
  switch (type) {
    case 'deposit':
      return _green;
    case 'purchase':
      return _orange;
    default:
      return AppColors.primary;
  }
}

class ParentPocketMoneyScreen extends StatefulWidget {
  const ParentPocketMoneyScreen({super.key});

  @override
  State<ParentPocketMoneyScreen> createState() =>
      _ParentPocketMoneyScreenState();
}

class _ParentPocketMoneyScreenState extends State<ParentPocketMoneyScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  final _searchCtrl = TextEditingController();

  ParentApi get _api => context.read<ParentApi>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await _api.pocketMoney();
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      setState(() {
        _data = asMap(res['data'] ?? res);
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

  void _openChild(int id, {Map<String, dynamic>? seed}) {
    if (id <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ParentPocketMoneyChildScreen(
          studentId: id,
          seed: seed,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = s(_data?['title']);
    final children = asMaps(_data?['children']);
    final q = _searchCtrl.text.trim().toLowerCase();
    final visible = q.isEmpty
        ? children
        : children.where((child) {
            final student = asMap(child['student']);
            final hay =
                '${_studentName(student, child)} ${_studentClass(student, child)}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList();

    return AppScreenScaffold(
      title: title.isEmpty ? l.t('Pochi', 'Pocket money') : title,
      subtitle: l.t('Salio la mtoto', 'Your child’s wallet'),
      body: ColoredBox(
        color: palette.page,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: l.t(
                    'Tafuta jina au namba ya usajili…',
                    'Search child name or admission no…',
                  ),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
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
              child: _loading && _data == null
                  ? const SkeletonList()
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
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
                          : visible.isEmpty
                              ? ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    const SizedBox(height: 60),
                                    AppEmptyState(
                                      title: l.t(
                                        'Hakuna pochi',
                                        'No pocket money records',
                                      ),
                                      subtitle: l.t(
                                        'Salio la pochi litaonekana hapa.',
                                        'Wallet balances will appear here.',
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    28,
                                  ),
                                  itemCount: visible.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (context, i) {
                                    final child = visible[i];
                                    final student = asMap(child['student']);
                                    return _ChildWalletCard(
                                      child: child,
                                      locale: l,
                                      onTap: () => _openChild(
                                        _studentId(student, child),
                                        seed: child,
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

class _ChildWalletCard extends StatelessWidget {
  final Map<String, dynamic> child;
  final LocaleProvider locale;
  final VoidCallback onTap;

  const _ChildWalletCard({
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

    final student = asMap(child['student']);
    final wallet = asMap(child['wallet']);
    final name = _studentName(student, child);
    final cls = _studentClass(student, child);
    final low = wallet['is_low'] == true;
    final ring = low ? _red : AppColors.primary;

    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: low ? _red.withValues(alpha: 0.35) : palette.border,
          width: 0.9,
        ),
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
                      Icons.savings_outlined,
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
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: blushBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: ring, width: 2.8),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          _money(wallet['balance'], compact: true),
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
                      label: locale.t('Salio', 'Balance'),
                      value: _money(wallet['balance'], compact: true),
                      lightBg: const Color(0xFFE8FCEB),
                      darkBg: const Color(0xFF162E1F),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniStatChip(
                      label: locale.t('Iliyoingia', 'In'),
                      value: _money(wallet['total_deposited'], compact: true),
                      lightBg: const Color(0xFFE6EEFF),
                      darkBg: const Color(0xFF1D293D),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniStatChip(
                      label: locale.t('Iliyotoka', 'Out'),
                      value: _money(wallet['total_spent'], compact: true),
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

class ParentPocketMoneyChildScreen extends StatefulWidget {
  final int studentId;
  final Map<String, dynamic>? seed;
  const ParentPocketMoneyChildScreen({
    super.key,
    required this.studentId,
    this.seed,
  });

  @override
  State<ParentPocketMoneyChildScreen> createState() =>
      _ParentPocketMoneyChildScreenState();
}

class _ParentPocketMoneyChildScreenState
    extends State<ParentPocketMoneyChildScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String _type = 'all';

  ParentApi get _api => context.read<ParentApi>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await _api.pocketMoneyStudent(
        widget.studentId,
        type: _type,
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

  Map<String, dynamic> get _student {
    final fromApi = asMap(_data?['student']);
    if (fromApi.isNotEmpty) return fromApi;
    return asMap(widget.seed?['student']);
  }

  Map<String, dynamic> get _wallet {
    final fromApi = asMap(_data?['wallet']);
    if (fromApi.isNotEmpty) return fromApi;
    return asMap(widget.seed?['wallet']);
  }

  List<Map<String, dynamic>> get _filters {
    final raw = asMaps(_data?['type_filters']);
    if (raw.isNotEmpty) return raw;
    return const [
      {'value': 'all', 'label': 'All'},
      {'value': 'deposit', 'label': 'Deposit'},
      {'value': 'cash_to_student', 'label': 'Cash'},
      {'value': 'purchase', 'label': 'Purchase'},
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final student = _student;
    final wallet = _wallet;
    final txs = asMaps(_data?['transactions']);
    final name = _studentName(student, widget.seed ?? const {});
    final cls = _studentClass(student, widget.seed ?? const {});
    final ink = palette.isDark ? palette.text : Colors.black;
    final blushBg = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.14)
        : const Color(0xFFFFF5F5);
    final blushBorder = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.3)
        : const Color(0xFFF2D0D0);
    final low = wallet['is_low'] == true;
    final ring = low ? _red : AppColors.primary;

    return AppScreenScaffold(
      title: name.isEmpty ? l.t('Pochi', 'Pocket money') : name,
      subtitle: cls.isEmpty ? l.t('Historia ya pochi', 'Wallet history') : cls,
      body: ColoredBox(
        color: palette.page,
        child: _loading && _data == null
            ? const SkeletonList()
            : _error != null && _data == null
                ? AppEmptyState(
                    title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
                    actionLabel: l.t('Jaribu tena', 'Try again'),
                    onAction: _load,
                  )
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Material(
                          color: palette.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: palette.border,
                              width: 0.9,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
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
                                        border: Border.all(
                                          color: blushBorder,
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.savings_outlined,
                                        size: 24,
                                        color: ink,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            l.t('Salio', 'Balance'),
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: palette.muted,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _money(wallet['balance']),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 18,
                                              fontWeight: FontWeight.w900,
                                              color: ink,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 52,
                                      height: 52,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: blushBg,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: ring,
                                          width: 2.8,
                                        ),
                                      ),
                                      child: FittedBox(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                          ),
                                          child: Text(
                                            _money(
                                              wallet['balance'],
                                              compact: true,
                                            ),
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
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _MiniStatChip(
                                        label: l.t('Iliyoingia', 'In'),
                                        value: _money(
                                          wallet['total_deposited'],
                                          compact: true,
                                        ),
                                        lightBg: const Color(0xFFE8FCEB),
                                        darkBg: const Color(0xFF162E1F),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: _MiniStatChip(
                                        label: l.t('Iliyotoka', 'Out'),
                                        value: _money(
                                          wallet['total_spent'],
                                          compact: true,
                                        ),
                                        lightBg: const Color(0xFFFFF8E1),
                                        darkBg: const Color(0xFF302814),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: _MiniStatChip(
                                        label: l.t('Miamala', 'Tx'),
                                        value: '${txs.length}',
                                        lightBg: const Color(0xFFE6EEFF),
                                        darkBg: const Color(0xFF1D293D),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            for (final f in _filters)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: FilterChip(
                                  selected: _type == s(f['value']),
                                  showCheckmark: false,
                                  label: Text(
                                    s(f['label']),
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) {
                                    setState(() => _type = s(f['value']));
                                    _load(soft: true);
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: () => _load(soft: true),
                          child: txs.isEmpty
                              ? ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    const SizedBox(height: 48),
                                    AppEmptyState(
                                      title: l.t(
                                        'Hakuna miamala',
                                        'No transactions',
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    28,
                                  ),
                                  itemCount: txs.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (_, i) {
                                    final tx = txs[i];
                                    final type = s(tx['type']);
                                    final color = _txColor(type);
                                    return Material(
                                      color: palette.card,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                        side: BorderSide(
                                          color: palette.border,
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          12,
                                          12,
                                          14,
                                          12,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 42,
                                              height: 42,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: color.withValues(
                                                  alpha: 0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Icon(
                                                _txIcon(type),
                                                color: color,
                                                size: 20,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    s(tx['type_label'])
                                                            .isEmpty
                                                        ? type
                                                        : s(tx['type_label']),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontFamily:
                                                          'Century Gothic',
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: ink,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    [
                                                      s(tx['item_description']),
                                                      _when(
                                                        tx['acted_at'] ??
                                                            tx['created_at'],
                                                      ),
                                                    ]
                                                        .where(
                                                          (e) => e.isNotEmpty,
                                                        )
                                                        .join(' · '),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontFamily:
                                                          'Century Gothic',
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: palette.muted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              _money(tx['amount']),
                                              style: TextStyle(
                                                fontFamily: 'Century Gothic',
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                color: color,
                                              ),
                                            ),
                                          ],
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
