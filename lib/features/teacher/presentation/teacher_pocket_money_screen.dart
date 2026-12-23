import 'dart:async';

import 'package:flutter/material.dart';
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
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

const _green = Color(0xFF2E7D32);
const _blue = Color(0xFF1565C0);
const _orange = Color(0xFFEF6C00);
const _red = Color(0xFFC62828);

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

String _when(dynamic v) {
  final raw = s(v);
  if (raw.isEmpty) return '';
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  final local = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
}

class TeacherPocketMoneyScreen extends StatefulWidget {
  const TeacherPocketMoneyScreen({super.key});

  @override
  State<TeacherPocketMoneyScreen> createState() =>
      _TeacherPocketMoneyScreenState();
}

class _TeacherPocketMoneyScreenState extends State<TeacherPocketMoneyScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  List<Map<String, dynamic>> _hits = const [];
  bool _searching = false;
  bool _searchOpen = false;
  String _query = '';

  TeacherApi get _api => context.read<TeacherApi>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _query = '';
        _hits = const [];
        _searching = false;
        _search.clear();
      }
    });
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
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

  void _onQuery(String raw) {
    final q = raw.trim();
    _debounce?.cancel();
    setState(() => _query = q);
    if (q.length < 2) {
      setState(() {
        _hits = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final res = await _api.pocketMoneyStudents(q: q);
        if (!mounted) return;
        final data = asMap(res['data'] ?? res);
        setState(() {
          _hits = asMaps(data['students'] ?? data['data'] ?? res['students']);
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _hits = const [];
          _searching = false;
        });
      }
    });
  }

  List<String> get _methods {
    final raw = _data?['methods'];
    if (raw is List && raw.isNotEmpty) {
      return raw.map((e) => '$e').where((e) => e.isNotEmpty).toList();
    }
    return const ['Cash', 'Bank', 'Mobile Money'];
  }

  Future<void> _openStudent(int id, {Map<String, dynamic>? seed}) async {
    if (id <= 0) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TeacherPocketMoneyStudentScreen(
          studentId: id,
          seed: seed,
          methods: _methods,
          spendTypes: asMaps(_data?['spend_types']),
        ),
      ),
    );
    if (mounted) _load(soft: true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final pending = asInt(_data?['pending_deposit_requests']) ?? 0;
    final searching = _query.length >= 2;
    final rows = searching ? _hits : asMaps(_data?['recent_deposits']);

    return AppScreenScaffold(
      title: l.t('Pochi', 'Pocket money'),
      subtitle: pending > 0
          ? l.t('$pending yanayosubiri', '$pending pending')
          : null,
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: _loading && _data == null
          ? const SkeletonList()
          : _error != null && _data == null
              ? AppEmptyState(
                  title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
                  actionLabel: l.t('Jaribu tena', 'Try again'),
                  onAction: _load,
                )
              : Column(
                  children: [
                    if (_loading)
                      const LinearProgressIndicator(
                        color: AppColors.primary,
                        minHeight: 2,
                      ),
                    if (_searchOpen)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: TextField(
                          controller: _search,
                          focusNode: _searchFocus,
                          onChanged: _onQuery,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: l.t(
                              'Tafuta mwanafunzi…',
                              'Search student…',
                            ),
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () {
                                      _search.clear();
                                      _onQuery('');
                                    },
                                    icon: const Icon(Icons.clear_rounded),
                                  ),
                            filled: true,
                            fillColor: palette.card,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    if (_searching)
                      const LinearProgressIndicator(
                        color: AppColors.primary,
                        minHeight: 2,
                      ),
                    Expanded(
                      child: RefreshIndicator(
                        color: AppColors.primary,
                        onRefresh: () => _load(soft: true),
                        child: rows.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  40,
                                  16,
                                  24,
                                ),
                                children: [
                                  Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 40,
                                    color: palette.muted,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    searching
                                        ? l.t(
                                            'Hakuna mwanafunzi',
                                            'No students',
                                          )
                                        : l.t(
                                            'Hakuna amana bado',
                                            'No deposits yet',
                                          ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontWeight: FontWeight.w700,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  24,
                                ),
                                itemCount: rows.length,
                                itemBuilder: (_, i) {
                                  final row = rows[i];
                                  final isStudent = searching;
                                  final name = s(
                                    isStudent
                                        ? row['name']
                                        : row['student_name'],
                                  );
                                  final adm = s(row['admission_number']);
                                  final low = row['is_low'] == true;
                                  return _PmRow(
                                    icon: isStudent
                                        ? Icons.person_rounded
                                        : Icons.south_west_rounded,
                                    color: low
                                        ? _red
                                        : isStudent
                                            ? _blue
                                            : _green,
                                    title: name,
                                    subtitle: isStudent
                                        ? adm
                                        : [
                                            adm,
                                            s(row['method']),
                                            _when(
                                              row['acted_at'] ??
                                                  row['created_at'],
                                            ),
                                          ]
                                            .where((e) => e.isNotEmpty)
                                            .join(' · '),
                                    trailing: _money(
                                      isStudent
                                          ? row['balance']
                                          : row['amount'],
                                    ),
                                    onTap: () => _openStudent(
                                      asInt(row['studentID']) ?? 0,
                                      seed: isStudent ? row : null,
                                    ),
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

class TeacherPocketMoneyStudentScreen extends StatefulWidget {
  final int studentId;
  final Map<String, dynamic>? seed;
  final List<String> methods;
  final List<Map<String, dynamic>> spendTypes;

  const TeacherPocketMoneyStudentScreen({
    super.key,
    required this.studentId,
    this.seed,
    this.methods = const ['Cash', 'Bank', 'Mobile Money'],
    this.spendTypes = const [],
  });

  @override
  State<TeacherPocketMoneyStudentScreen> createState() =>
      _TeacherPocketMoneyStudentScreenState();
}

class _TeacherPocketMoneyStudentScreenState
    extends State<TeacherPocketMoneyStudentScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String _type = 'all';

  TeacherApi get _api => context.read<TeacherApi>();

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
    return widget.seed ?? const {};
  }

  Map<String, dynamic> get _wallet => asMap(_data?['wallet']);

  List<String> get _methods {
    final raw = _data?['methods'];
    if (raw is List && raw.isNotEmpty) {
      return raw.map((e) => '$e').where((e) => e.isNotEmpty).toList();
    }
    return widget.methods;
  }

  List<Map<String, dynamic>> get _spendTypes {
    final fromApi = asMaps(_data?['spend_types']);
    if (fromApi.isNotEmpty) return fromApi;
    if (widget.spendTypes.isNotEmpty) return widget.spendTypes;
    return const [
      {'value': 'cash_to_student', 'label': 'Cash to student'},
      {'value': 'purchase', 'label': 'Purchase'},
    ];
  }

  List<Map<String, dynamic>> get _filters {
    final fromApi = asMaps(_data?['type_filters']);
    if (fromApi.isNotEmpty) return fromApi;
    return const [
      {'value': 'all', 'label': 'All'},
      {'value': 'deposit', 'label': 'Deposit'},
      {'value': 'cash_to_student', 'label': 'Cash'},
      {'value': 'purchase', 'label': 'Purchase'},
    ];
  }

  Future<void> _deposit() async {
    final l = context.read<LocaleProvider>();
    final amount = TextEditingController();
    final reference = TextEditingController();
    final notes = TextEditingController();
    var method = _methods.isNotEmpty ? _methods.first : 'Cash';

    final msg = await showFormSheet(
      context: context,
      title: l.t('Pokea', 'Receive'),
      submitLabel: l.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        BoardTextField(
          label: l.t('Kiasi', 'Amount'),
          controller: amount,
          keyboardType: TextInputType.number,
        ),
        AppSheetField(
          label: l.t('Njia', 'Method'),
          value: method,
          placeholder: l.t('Chagua', 'Choose'),
          onTap: () async {
            final p = await pickFromSheet(
              context: ctx,
              title: l.t('Njia', 'Method'),
              options: [
                for (final m in _methods) AppPickerOption(id: m, label: m),
              ],
            );
            if (p != null) set(() => method = p.id);
          },
        ),
        BoardTextField(
          label: l.t('Rejea', 'Reference'),
          controller: reference,
        ),
        BoardTextField(
          label: l.t('Maelezo', 'Notes'),
          controller: notes,
          maxLines: 3,
        ),
      ],
      onSubmit: () async {
        final n = num.tryParse(amount.text.trim().replaceAll(',', ''));
        if (n == null || n <= 0) {
          throw FormError(l.t('Weka kiasi', 'Enter an amount'));
        }
        final res = await _api.pocketMoneyDeposit(
          widget.studentId,
          amount: n,
          method: method,
          reference: reference.text,
          notes: notes.text,
        );
        if (res['success'] == false) {
          throw FormError(
            s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Imehifadhiwa', 'Saved')
            : s(res['message']);
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      await _load(soft: true);
    }
  }

  Future<void> _spend() async {
    final l = context.read<LocaleProvider>();
    final amount = TextEditingController();
    final item = TextEditingController();
    final notes = TextEditingController();
    final types = _spendTypes;
    var type = s(types.first['value']).isEmpty
        ? 'cash_to_student'
        : s(types.first['value']);

    String typeLabel(String v) {
      for (final t in types) {
        if (s(t['value']) == v) return s(t['label']);
      }
      return v;
    }

    final msg = await showFormSheet(
      context: context,
      title: l.t('Tumia', 'Spend'),
      submitLabel: l.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        AppSheetField(
          label: l.t('Aina', 'Type'),
          value: typeLabel(type),
          placeholder: l.t('Chagua', 'Choose'),
          onTap: () async {
            final p = await pickFromSheet(
              context: ctx,
              title: l.t('Aina', 'Type'),
              options: [
                for (final t in types)
                  AppPickerOption(id: s(t['value']), label: s(t['label'])),
              ],
            );
            if (p != null) set(() => type = p.id);
          },
        ),
        BoardTextField(
          label: l.t('Kiasi', 'Amount'),
          controller: amount,
          keyboardType: TextInputType.number,
        ),
        if (type == 'purchase')
          BoardTextField(
            label: l.t('Bidhaa', 'Item'),
            controller: item,
          ),
        BoardTextField(
          label: l.t('Maelezo', 'Notes'),
          controller: notes,
          maxLines: 3,
        ),
      ],
      onSubmit: () async {
        final n = num.tryParse(amount.text.trim().replaceAll(',', ''));
        if (n == null || n <= 0) {
          throw FormError(l.t('Weka kiasi', 'Enter an amount'));
        }
        if (type == 'purchase' && item.text.trim().isEmpty) {
          throw FormError(l.t('Weka bidhaa', 'Enter the item'));
        }
        final res = await _api.pocketMoneySpend(
          widget.studentId,
          type: type,
          amount: n,
          itemDescription: item.text,
          notes: notes.text,
        );
        if (res['success'] == false) {
          throw FormError(
            s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Imehifadhiwa', 'Saved')
            : s(res['message']);
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      await _load(soft: true);
    }
  }

  IconData _txIcon(String type) {
    switch (type) {
      case 'deposit':
        return Icons.south_west_rounded;
      case 'purchase':
        return Icons.shopping_bag_outlined;
      default:
        return Icons.payments_outlined;
    }
  }

  Color _txColor(String type) {
    switch (type) {
      case 'deposit':
        return _green;
      case 'purchase':
        return _orange;
      default:
        return _blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final student = _student;
    final wallet = _wallet;
    final txs = asMaps(_data?['transactions']);
    final name = s(student['name']);
    final adm = s(student['admission_number']);
    final low = wallet['is_low'] == true;

    return AppScreenScaffold(
      title: name.isEmpty ? l.t('Pochi', 'Pocket money') : name,
      subtitle: adm.isEmpty ? null : adm,
      actions: [
        IconButton(
          tooltip: l.t('Tumia', 'Spend'),
          onPressed: _spend,
          icon: const Icon(Icons.remove_circle_outline, color: Colors.white),
        ),
        IconButton(
          tooltip: l.t('Pokea', 'Receive'),
          onPressed: _deposit,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
        ),
      ],
      body: _loading && _data == null
          ? const SkeletonList()
          : _error != null && _data == null
              ? AppEmptyState(
                  title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
                  actionLabel: l.t('Jaribu tena', 'Try again'),
                  onAction: _load,
                )
              : Column(
                  children: [
                    if (_loading)
                      const LinearProgressIndicator(
                        color: AppColors.primary,
                        minHeight: 2,
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: _stat(
                              l.t('Salio', 'Balance'),
                              _money(wallet['balance']),
                              low ? _red : AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _stat(
                              l.t('Iliyoingia', 'In'),
                              _money(wallet['total_deposited']),
                              _green,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _stat(
                              l.t('Iliyotoka', 'Out'),
                              _money(wallet['total_spent']),
                              _orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          for (final f in _filters)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  s(f['label']),
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                                selected: _type == s(f['value']),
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
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  48,
                                  16,
                                  24,
                                ),
                                children: [
                                  Icon(
                                    Icons.receipt_long_outlined,
                                    size: 40,
                                    color: palette.muted,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    l.t('Hakuna miamala', 'No transactions'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontWeight: FontWeight.w700,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  24,
                                ),
                                itemCount: txs.length,
                                itemBuilder: (_, i) {
                                  final tx = txs[i];
                                  return _PmRow(
                                    icon: _txIcon(s(tx['type'])),
                                    color: _txColor(s(tx['type'])),
                                    title: s(tx['type_label']).isEmpty
                                        ? humanize(s(tx['type']))
                                        : s(tx['type_label']),
                                    subtitle: [
                                      s(tx['method']),
                                      s(tx['item_description']),
                                      _when(
                                        tx['acted_at'] ?? tx['created_at'],
                                      ),
                                    ]
                                        .where((e) => e.isNotEmpty)
                                        .join(' · '),
                                    trailing: _money(tx['amount']),
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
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
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _PmRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTap;

  const _PmRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: color, size: 20),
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
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  trailing,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
