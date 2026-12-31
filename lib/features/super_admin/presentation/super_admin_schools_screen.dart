import 'package:flutter/material.dart';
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

class SuperAdminSchoolsScreen extends StatefulWidget {
  const SuperAdminSchoolsScreen({super.key});

  @override
  State<SuperAdminSchoolsScreen> createState() =>
      _SuperAdminSchoolsScreenState();
}

class _SuperAdminSchoolsScreenState extends State<SuperAdminSchoolsScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _searchOpen = false;
  String _environment = '';
  String _status = '';
  String _schoolType = '';
  String _ownership = '';
  String _sms = '';
  String _blocked = '';
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;
  bool _loadingMore = false;
  int _page = 1;
  int _lastPage = 1;
  String? _error;

  bool get _hasMore => _page < _lastPage;
  bool get _filterOn =>
      _environment.isNotEmpty ||
      _status.isNotEmpty ||
      _schoolType.isNotEmpty ||
      _ownership.isNotEmpty ||
      _sms.isNotEmpty ||
      _blocked.isNotEmpty;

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
      final res = await context.read<SuperAdminApi>().schools(
            page: page,
            search: _query,
            environment: _environment,
            status: _status,
            schoolType: _schoolType,
            ownership: _ownership,
            smsEnabled: _sms,
            blocked: _blocked,
          );
      if (!mounted) return;
      final chunk = extractSaList(res);
      final data = extractSaData(res);
      final meta = extractSaMeta(res);
      final last = asInt(meta['last_page'] ?? meta['lastPage']);
      setState(() {
        _summary = asMap(data['summary'] ?? res['summary']);
        _rows = more ? [..._rows, ...chunk] : chunk;
        _page = page;
        _lastPage = last ?? (chunk.length < 20 ? page : page + 1);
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
      if (more) showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _pickFilter() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chuja', 'Filter'),
      options: [
        AppPickerOption(id: '', label: l.t('Zote', 'All')),
        AppPickerOption(id: 'env:Live', label: l.t('Hai', 'Live')),
        AppPickerOption(id: 'env:Demo', label: 'Demo'),
        AppPickerOption(id: 'st:Active', label: l.t('Inatumika', 'Active')),
        AppPickerOption(id: 'st:Inactive', label: l.t('Haifanyi kazi', 'Inactive')),
        AppPickerOption(id: 'bl:true', label: l.t('Zilizozuiliwa', 'Blocked')),
        AppPickerOption(id: 'bl:false', label: l.t('Hazijazuiliwa', 'Not blocked')),
        AppPickerOption(id: 'ty:Primary', label: l.t('Msingi', 'Primary')),
        AppPickerOption(id: 'ty:Secondary', label: l.t('Sekondari', 'Secondary')),
        AppPickerOption(id: 'ty:Advanced', label: l.t('Advanced', 'Advanced')),
        AppPickerOption(id: 'ow:Public', label: l.t('Umma', 'Public')),
        AppPickerOption(id: 'ow:Private', label: l.t('Binafsi', 'Private')),
        AppPickerOption(id: 'sms:true', label: l.t('SMS imeanzishwa', 'SMS on')),
        AppPickerOption(id: 'sms:false', label: l.t('SMS imezimwa', 'SMS off')),
      ],
    );
    if (picked == null) return;
    setState(() {
      _environment = '';
      _status = '';
      _schoolType = '';
      _ownership = '';
      _sms = '';
      _blocked = '';
      final id = picked.id;
      if (id.startsWith('env:')) _environment = id.substring(4);
      if (id.startsWith('st:')) _status = id.substring(3);
      if (id.startsWith('ty:')) _schoolType = id.substring(3);
      if (id.startsWith('ow:')) _ownership = id.substring(3);
      if (id.startsWith('sms:')) _sms = id.substring(4);
      if (id.startsWith('bl:')) _blocked = id.substring(3);
    });
    await _load();
  }

  Future<void> _bulkSms(bool on) async {
    final l = context.read<LocaleProvider>();
    final ok = await showAppConfirm(
      context,
      title: on
          ? l.t('Washa SMS zote', 'Turn SMS on for all')
          : l.t('Zima SMS zote', 'Turn SMS off for all'),
      message: on
          ? l.t(
              'Washa SMS kwa kila shule?',
              'Enable outbound SMS for every school?',
            )
          : l.t(
              'Zima SMS kwa kila shule?',
              'Disable outbound SMS for every school?',
            ),
    );
    if (!ok || !mounted) return;
    try {
      final res = await context.read<SuperAdminApi>().bulkSchoolSms(enabled: on);
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? (on ? l.t('SMS imeanzishwa', 'SMS on') : l.t('SMS imezimwa', 'SMS off'))
            : s(res['message']),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final total = asInt(_summary['schools']) ?? _rows.length;
    final active = asInt(_summary['active']);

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
                  hintText: l.t('Jina au namba…', 'Name or registration…'),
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
                        AppEmptyState(
                          title: l.t('Hakuna shule', 'No schools'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      itemCount: _rows.length + (_hasMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        if (i >= _rows.length) {
                          return TextButton(
                            onPressed:
                                _loadingMore ? null : () => _load(more: true),
                            child: Text(l.t('Zaidi', 'Load more')),
                          );
                        }
                        final row = _rows[i];
                        final id = asInt(row['schoolID'] ?? row['id']);
                        final blocked = row['blocked'] == true ||
                            row['login_status'] == 0 ||
                            row['login_status'] == '0';
                        final status = blocked
                            ? l.t('Imezuiliwa', 'Blocked')
                            : s(row['status']).isEmpty
                                ? l.t('Hai', 'Active')
                                : s(row['status']);
                        return AppListCard(
                          compact: true,
                          icon: Icons.apartment_rounded,
                          iconColor: blocked
                              ? const Color(0xFFC62828)
                              : saStatusColor(
                                  s(row['environment']).isEmpty
                                      ? status
                                      : s(row['environment']),
                                ),
                          title: s(row['school_name']),
                          category: s(row['registration_number']),
                          status: status,
                          statusColor: blocked
                              ? const Color(0xFFC62828)
                              : saStatusColor(status),
                          onTap: id == null
                              ? null
                              : () async {
                                  await context.push(
                                    '/super-admin/schools/$id',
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
      title: l.t('Shule', 'Schools'),
      subtitle: active == null
          ? l.t('$total zilizosajiliwa', '$total registered')
          : l.t('$active kati ya $total zinatumika', '$active of $total active'),
      actions: [
        saHeaderIcon(
          icon: _searchOpen ? Icons.close_rounded : Icons.search_rounded,
          tooltip: l.t('Tafuta', 'Search'),
          active: _query.trim().isNotEmpty,
          onPressed: () {
            setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _search.clear();
                if (_query.isNotEmpty) {
                  _query = '';
                  _load();
                }
              }
            });
          },
        ),
        saHeaderIcon(
          icon: Icons.filter_list_rounded,
          tooltip: l.t('Chuja', 'Filter'),
          active: _filterOn,
          onPressed: _pickFilter,
        ),
        saHeaderIcon(
          icon: Icons.more_vert_rounded,
          tooltip: l.t('Zaidi', 'More'),
          onPressed: () async {
            final picked = await pickFromSheet(
              context: context,
              title: l.t('SMS za shule zote', 'SMS for all schools'),
              options: [
                AppPickerOption(
                  id: 'sms_on',
                  label: l.t('Washa SMS zote', 'SMS on for all'),
                  icon: Icons.sms_rounded,
                ),
                AppPickerOption(
                  id: 'sms_off',
                  label: l.t('Zima SMS zote', 'SMS off for all'),
                  icon: Icons.sms_failed_outlined,
                ),
              ],
            );
            if (picked == null) return;
            if (picked.id == 'sms_on') await _bulkSms(true);
            if (picked.id == 'sms_off') await _bulkSms(false);
          },
        ),
        saHeaderIcon(
          icon: Icons.add_rounded,
          tooltip: l.t('Sajili shule', 'Register school'),
          onPressed: () async {
            await context.push('/super-admin/schools/register');
            if (mounted) _load();
          },
        ),
      ],
      body: body,
    );
  }
}
