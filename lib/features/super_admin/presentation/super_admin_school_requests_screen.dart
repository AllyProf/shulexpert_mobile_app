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
import '../data/super_admin_provider.dart';
import 'super_admin_widgets.dart';

class SuperAdminSchoolRequestsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const SuperAdminSchoolRequestsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<SuperAdminSchoolRequestsScreen> createState() =>
      _SuperAdminSchoolRequestsScreenState();
}

class _SuperAdminSchoolRequestsScreenState
    extends State<SuperAdminSchoolRequestsScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _searchOpen = false;
  String _status = 'pending';
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _blocked = [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;
  String? _error;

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<SuperAdminApi>();
      final first = await api.registrationRequests(
        page: 1,
        perPage: 100,
        status: _status,
        search: _query,
      );
      if (!mounted) return;
      final data = extractSaData(first);
      _summary = asMap(data['summary'] ?? first['summary']);
      _blocked = asMaps(
        data['blocked_otp_phones'] ?? first['blocked_otp_phones'],
      );
      final all = [...extractSaList(first)];
      final meta = extractSaMeta(first);
      final last = asInt(meta['last_page'] ?? meta['lastPage']) ?? 1;
      for (var page = 2; page <= last && page <= 50; page++) {
        final res = await api.registrationRequests(
          page: page,
          perPage: 100,
          status: _status,
          search: _query,
        );
        if (!mounted) return;
        all.addAll(extractSaList(res));
      }
      setState(() {
        _rows = all;
        _loading = false;
      });
      context.read<SuperAdminProvider>().refreshBadges();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickStatus() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Hali', 'Status'),
      options: [
        AppPickerOption(id: 'pending', label: l.t('Yanayosubiri', 'Pending')),
        AppPickerOption(id: 'ready', label: l.t('Tayari', 'Ready')),
        AppPickerOption(id: 'rejected', label: l.t('Yaliyokataliwa', 'Rejected')),
        AppPickerOption(id: 'all', label: l.t('Zote', 'All')),
      ],
    );
    if (picked == null) return;
    setState(() => _status = picked.id);
    await _load();
  }

  Future<void> _release(int id) async {
    try {
      await context.read<SuperAdminApi>().releaseOtpBlock(id);
      if (!mounted) return;
      showAppToast(context, context.read<LocaleProvider>().t('Imetolewa', 'Released'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  String _statusOf(Map<String, dynamic> row) {
    final st = s(row['status']).toLowerCase();
    if (st.isNotEmpty) return st;
    if (row['is_ready'] == true) return 'ready';
    if (row['is_rejected'] == true) return 'rejected';
    return 'pending';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final pending = asInt(_summary['pending']) ??
        context.watch<SuperAdminProvider>().pendingRequests;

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
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  if (_rows.isEmpty)
                    AppEmptyState(
                      title: l.t('Hakuna maombi', 'No requests'),
                    )
                  else
                    for (final row in _rows) ...[
                      AppListCard(
                        compact: true,
                        icon: Icons.domain_add_rounded,
                        iconColor: saStatusColor(_statusOf(row)),
                        title: s(
                          row['school_name'] ??
                              row['institution_name'] ??
                              row['name'],
                        ),
                        category: [
                          s(row['region']),
                          s(row['contact_name'] ?? row['contact']),
                        ].where((e) => e.isNotEmpty).join(' · '),
                        status: _statusOf(row).toUpperCase(),
                        statusColor: saStatusColor(_statusOf(row)),
                        statusMeta: s(
                          row['created_human'] ?? row['created_at'],
                        ),
                        onTap: () async {
                          final id = saId(row);
                          if (id == null) return;
                          await context.push(
                            '/super-admin/school-requests/$id',
                          );
                          if (mounted) _load();
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                  if (_blocked.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      l.t('Simu zilizozuiliwa OTP', 'Blocked OTP phones')
                          .toUpperCase(),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        letterSpacing: 0.4,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final b in _blocked)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppListCard(
                          icon: Icons.phonelink_lock_rounded,
                          iconColor: const Color(0xFFC62828),
                          title: s(b['phone'] ?? b['phone_number']),
                          category: s(b['reason'] ?? b['school_name']),
                          trailing: l.t('Toa', 'Release'),
                          onTap: () {
                            final id = saId(b);
                            if (id != null) _release(id);
                          },
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Maombi ya shule', 'School requests'),
      subtitle: pending > 0
          ? l.t('$pending yanayosubiri', '$pending pending')
          : l.t('Usajili wa shule', 'School registration'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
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
          tooltip: l.t('Hali', 'Status'),
          active: _status != 'pending',
          onPressed: _pickStatus,
        ),
      ],
      body: body,
    );
  }
}
