import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import 'super_admin_widgets.dart';

class SuperAdminSmsConfigScreen extends StatefulWidget {
  const SuperAdminSmsConfigScreen({super.key});

  @override
  State<SuperAdminSmsConfigScreen> createState() =>
      _SuperAdminSmsConfigScreenState();
}

class _SuperAdminSmsConfigScreenState extends State<SuperAdminSmsConfigScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _searchOpen = false;
  String _month = '';
  String _enabled = '';
  String _environment = '';
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _summary = {};
  List<AppPickerOption> _months = const [];
  bool _loading = true;
  bool _loadingMore = false;
  int _page = 1;
  int _lastPage = 1;
  String? _error;

  bool get _hasMore => _page < _lastPage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (more) {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final page = more ? _page + 1 : 1;
      final res = await context.read<SuperAdminApi>().smsConfig(
        page: page,
        month: _month,
        search: _query,
        smsEnabled: _enabled,
        environment: _environment,
      );
      if (!mounted) return;
      final chunk = extractSaList(res);
      final data = extractSaData(res);
      final meta = extractSaMeta(res);
      final options = asMap(data['options'] ?? res['options']);
      final months = asMaps(options['months']);
      final last = asInt(meta['last_page'] ?? meta['lastPage']);
      setState(() {
        _rows = more ? [..._rows, ...chunk] : chunk;
        _page = page;
        _lastPage = last ?? (chunk.length < 50 ? page : page + 1);
        _summary = asMap(data['summary'] ?? res['summary']);
        _months = [
          for (final m in months)
            AppPickerOption(
              id: s(m['value'] ?? m['month']),
              label: s(m['label'] ?? m['value']),
            ),
        ];
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!more) _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final near = '${_summary['near_limit'] ?? ''}';

    Widget body;
    if (_loading && _rows.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && _rows.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = Column(
        children: [
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                controller: _search,
                autofocus: true,
                onSubmitted: (_) {
                  _query = _search.text;
                  _load();
                },
                decoration: InputDecoration(
                  hintText: l.t('Tafuta…', 'Search…'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: palette.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.2,
                        ),
                        AppEmptyState(title: l.t('Hakuna shule', 'No schools')),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      itemCount: _rows.length + (_hasMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        if (i >= _rows.length) {
                          return TextButton(
                            onPressed: _loadingMore
                                ? null
                                : () => _load(more: true),
                            child: Text(l.t('Zaidi', 'Load more')),
                          );
                        }
                        final row = _rows[i];
                        final id = asInt(row['schoolID'] ?? row['id']);
                        final on = row['sms_enabled'] == true;
                        final nearLimit = row['near_limit'] == true;
                        return AppListCard(
                          compact: true,
                          icon: Icons.sms_rounded,
                          iconColor: on
                              ? (nearLimit
                                    ? AppColors.warning
                                    : AppColors.success)
                              : palette.muted,
                          title: s(row['school_name']),
                          category: [
                            s(row['senderID']),
                            s(row['environment']),
                          ].where((e) => e.isNotEmpty).join(' · '),
                          status: on
                              ? l.t('SMS imeanzishwa', 'SMS on')
                              : l.t('SMS imezimwa', 'SMS off'),
                          statusColor: on ? AppColors.success : palette.muted,
                          statusMeta: row['unlimited'] == true
                              ? l.t('Bila kikomo', 'Unlimited')
                              : '${row['sent_year'] ?? 0}/${row['sms_yearly_quota'] ?? '—'}',
                          onTap: id == null
                              ? null
                              : () async {
                                  await context.push(
                                    '/super-admin/sms-config/$id',
                                  );
                                  if (mounted) _load();
                                },
                        );
                      },
                    ),
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Mipangilio ya SMS', 'SMS configuration'),
      subtitle: near.isEmpty
          ? l.t('Sender ID na quota', 'Sender ID and quota')
          : l.t('$near karibu na kikomo', '$near near limit'),
      actions: [
        saHeaderIcon(
          icon: _searchOpen ? Icons.close_rounded : Icons.search_rounded,
          tooltip: l.t('Tafuta', 'Search'),
          active: _query.trim().isNotEmpty,
          onPressed: () {
            setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen && _query.isNotEmpty) {
                _search.clear();
                _query = '';
                _load();
              }
            });
          },
        ),
        saHeaderIcon(
          icon: Icons.calendar_month_rounded,
          tooltip: l.t('Mwezi', 'Month'),
          active: _month.isNotEmpty,
          onPressed: () async {
            if (_months.isEmpty) return;
            final picked = await pickFromSheet(
              context: context,
              title: l.t('Mwezi', 'Month'),
              options: _months,
            );
            if (picked == null) return;
            setState(() => _month = picked.id);
            await _load();
          },
        ),
        saHeaderIcon(
          icon: Icons.tune_rounded,
          tooltip: l.t('SMS', 'SMS'),
          active: _enabled.isNotEmpty || _environment.isNotEmpty,
          onPressed: () async {
            final picked = await pickFromSheet(
              context: context,
              title: l.t('Chuja', 'Filter'),
              options: [
                AppPickerOption(id: '', label: l.t('Zote', 'All')),
                AppPickerOption(id: 'on', label: l.t('SMS on', 'SMS on')),
                AppPickerOption(id: 'off', label: l.t('SMS off', 'SMS off')),
                AppPickerOption(id: 'Demo', label: 'Demo'),
                AppPickerOption(id: 'Live', label: 'Live'),
              ],
            );
            if (picked == null) return;
            setState(() {
              if (picked.id == 'on' || picked.id == 'off') {
                _enabled = picked.id == 'on' ? 'true' : 'false';
                _environment = '';
              } else if (picked.id == 'Demo' || picked.id == 'Live') {
                _environment = picked.id;
                _enabled = '';
              } else {
                _enabled = '';
                _environment = '';
              }
            });
            await _load();
          },
        ),
      ],
      body: body,
    );
  }
}

class SuperAdminSmsConfigEditScreen extends StatefulWidget {
  final int schoolId;
  const SuperAdminSmsConfigEditScreen({super.key, required this.schoolId});

  @override
  State<SuperAdminSmsConfigEditScreen> createState() =>
      _SuperAdminSmsConfigEditScreenState();
}

class _SuperAdminSmsConfigEditScreenState
    extends State<SuperAdminSmsConfigEditScreen> {
  Map<String, dynamic>? _school;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final _sender = TextEditingController();
  bool _enabled = true;
  bool _unlimited = false;
  final _quota = TextEditingController();
  int _senderMax = 11;
  String _senderPattern = r'^[A-Za-z0-9 ]+$';
  String _senderHint = 'BISHOP A SC';
  String? _senderError;

  Map<String, dynamic> _senderRules(Map<String, dynamic> data) {
    final form = asMap(
      data['form'] ?? asMap(data['options'])['form'] ?? asMap(_school)['form'],
    );
    return asMap(form['senderID'] ?? form['sender_id']);
  }

  void _applySenderRules(Map<String, dynamic> data) {
    final rules = _senderRules(data);
    final max = asInt(rules['max'] ?? rules['maxlength'] ?? rules['maxLength']);
    if (max != null && max > 0) _senderMax = max;
    final pattern = s(rules['pattern'] ?? rules['regex'] ?? rules['rule']);
    if (pattern.isNotEmpty) {
      var p = pattern;
      if (p.startsWith('/') && p.lastIndexOf('/') > 0) {
        p = p.substring(1, p.lastIndexOf('/'));
      }
      _senderPattern = p;
    }
    final hint = s(rules['hint'] ?? rules['example'] ?? rules['placeholder']);
    if (hint.isNotEmpty) _senderHint = hint;
  }

  bool _senderOk(String value) {
    if (value.isEmpty) return true;
    if (value.length > _senderMax) return false;
    try {
      return RegExp(_senderPattern).hasMatch(value);
    } catch (_) {
      return RegExp(r'^[A-Za-z0-9 ]+$').hasMatch(value);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _sender.dispose();
    _quota.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<SuperAdminApi>().smsConfigSchool(
        widget.schoolId,
      );
      if (!mounted) return;
      final data = extractSaData(res);
      final school = asMap(data['school'] ?? res['school'] ?? data);
      _school = school;
      _applySenderRules(data);
      _applySenderRules(res);
      _sender.text = s(school['senderID']);
      _enabled = school['sms_enabled'] != false;
      _unlimited =
          school['unlimited'] == true || school['sms_yearly_quota'] == null;
      _quota.text = school['sms_yearly_quota'] == null
          ? ''
          : '${school['sms_yearly_quota']}';
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final sender = _sender.text;
    if (!_senderOk(sender)) {
      setState(() {
        _senderError = context.read<LocaleProvider>().t(
          'Sender ID: herufi, namba na nafasi, hadi $_senderMax',
          'Sender ID: letters, numbers and spaces, max $_senderMax',
        );
      });
      return;
    }
    setState(() => _senderError = null);
    if (!await confirmAction(
      context,
      sw: 'Hifadhi mipangilio ya SMS?',
      en: 'Save SMS settings?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      await context.read<SuperAdminApi>().saveSmsConfig(
        schoolId: widget.schoolId,
        senderId: sender,
        smsEnabled: _enabled,
        yearlyQuota: _unlimited ? null : int.tryParse(_quota.text.trim()),
        unlimited: _unlimited,
      );
      if (!mounted) return;
      showAppToast(
        context,
        context.read<LocaleProvider>().t(
          'SMS imehifadhiwa',
          'SMS settings saved',
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      final fields = formFieldErrors(e);
      final senderErr = fields['senderID'] ?? fields['sender_id'];
      if (senderErr != null) {
        setState(() => _senderError = senderErr);
        return;
      }
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final school = _school ?? const <String, dynamic>{};

    Widget body;
    if (_loading && _school == null) {
      body = const SkeletonList();
    } else if (_school == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      InputDecoration fieldDeco({String? hint}) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: palette.page,
        counterText: '',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      );
      final switchTheme = Theme.of(context).copyWith(
        switchTheme: SwitchThemeData(
          trackColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.primary;
            }
            return palette.border;
          }),
          thumbColor: WidgetStateProperty.resolveWith((states) {
            return Colors.white;
          }),
        ),
      );
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          saTable(context, l.t('Matumizi', 'Usage'), [
            (
              l.t('Mwezi huu', 'This month'),
              '${school['sent_this_month'] ?? school['sent_month'] ?? 0}',
            ),
            (
              l.t('Mwaka huu', 'This year'),
              '${school['sent_this_year'] ?? school['sent_year'] ?? 0}',
            ),
            (
              l.t('Iliyobaki', 'Remaining'),
              school['remaining'] == null ? '—' : '${school['remaining']}',
            ),
          ]),
          const SizedBox(height: 18),
          Text(
            l.t('Sender ID', 'Sender ID').toUpperCase(),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 12,
              letterSpacing: 0.4,
              color: palette.muted,
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _sender,
                    maxLength: _senderMax,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(_senderMax),
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9 ]'),
                      ),
                    ],
                    onChanged: (_) => setState(() => _senderError = null),
                    decoration:
                        fieldDeco(
                          hint: l.t('Mf. $_senderHint', 'e.g. $_senderHint'),
                        ).copyWith(
                          suffixText: '${_sender.text.length}/$_senderMax',
                          suffixStyle: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w700,
                            color: palette.muted,
                          ),
                          errorText: _senderError,
                          errorStyle: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.error,
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.error,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.error,
                              width: 1.5,
                            ),
                          ),
                        ),
                  ),
                  Theme(
                    data: switchTheme,
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _enabled,
                          onChanged: (v) => setState(() => _enabled = v),
                          title: Text(
                            l.t('Washa SMS', 'Enable SMS'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _unlimited,
                          onChanged: (v) => setState(() => _unlimited = v),
                          title: Text(
                            l.t('Bila kikomo', 'Unlimited quota'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_unlimited)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                        controller: _quota,
                        keyboardType: TextInputType.number,
                        decoration: fieldDeco(
                          hint: l.t('Kikomo cha mwaka', 'Yearly quota'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AppListCard(
            compact: true,
            icon: Icons.bar_chart_rounded,
            iconColor: AppColors.primary,
            title: l.t('Historia ya mwaka', 'Year history'),
            category: l.t('Mwezi kwa mwezi', 'Month by month'),
            onTap: () => context.push(
              '/super-admin/sms-config/${widget.schoolId}/history',
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: s(school['school_name']).isEmpty
          ? l.t('SMS', 'SMS')
          : s(school['school_name']),
      subtitle: l.t('Hariri sender ID', 'Edit sender ID'),
      bottomBar: _school == null
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: palette.card,
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            l.t('Hifadhi', 'Save'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ),
              ),
            ),
      body: body,
    );
  }
}

class SuperAdminSmsHistoryScreen extends StatefulWidget {
  final int schoolId;
  const SuperAdminSmsHistoryScreen({super.key, required this.schoolId});

  @override
  State<SuperAdminSmsHistoryScreen> createState() =>
      _SuperAdminSmsHistoryScreenState();
}

class _SuperAdminSmsHistoryScreenState
    extends State<SuperAdminSmsHistoryScreen> {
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
      final res = await context.read<SuperAdminApi>().smsConfigHistory(
        widget.schoolId,
      );
      if (!mounted) return;
      setState(() {
        _data = extractSaData(res);
        if (_data!.isEmpty) _data = res;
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

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final row = _data ?? const <String, dynamic>{};
    final history = asMaps(row['history']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_error != null && _data == null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          saTable(context, l.t('Mwaka', 'Year'), [
            (l.t('Shule', 'School'), s(row['school_name'])),
            (l.t('Mwaka', 'Year'), '${row['year'] ?? ''}'),
            (l.t('Kikomo', 'Quota'), '${row['quota'] ?? '—'}'),
            (l.t('Imetumwa', 'Sent'), '${row['sent_year'] ?? 0}'),
            (l.t('Iliyobaki', 'Remaining'), '${row['remaining'] ?? '—'}'),
          ]),
          const SizedBox(height: 16),
          for (final m in history)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppListCard(
                compact: true,
                icon: Icons.bar_chart_rounded,
                iconColor: AppColors.primary,
                title: s(m['label'] ?? m['month']),
                category: l.t(
                  'Imefeli ${m['failed'] ?? 0}',
                  'Failed ${m['failed'] ?? 0}',
                ),
                trailing: '${m['sent'] ?? 0}',
              ),
            ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Historia ya SMS', 'SMS history'),
      subtitle: s(row['school_name']),
      body: body,
    );
  }
}
