import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import '../data/super_admin_provider.dart';

class SuperAdminInquiriesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const SuperAdminInquiriesScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<SuperAdminInquiriesScreen> createState() =>
      _SuperAdminInquiriesScreenState();
}

class _SuperAdminInquiriesScreenState extends State<SuperAdminInquiriesScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _searchOpen = false;
  String _status = 'all';
  String _period = 'all';
  List<Map<String, dynamic>> _rows = [];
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

  List<Map<String, dynamic>> _extractList(Map<String, dynamic> res) {
    final raw = res['data'];
    if (raw is List) return asMaps(raw);
    final data = asMap(raw ?? res);
    return asMaps(
      data['items'] ??
          data['inquiries'] ??
          data['records'] ??
          data['data'] ??
          res['items'],
    );
  }

  Map<String, dynamic> _extractMeta(Map<String, dynamic> res) {
    final data = asMap(res['data'] ?? res);
    return asMap(data['meta'] ?? data['pagination'] ?? res['meta']);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _rows = [];
    });
    try {
      final api = context.read<SuperAdminApi>();
      var page = 1;
      final all = <Map<String, dynamic>>[];
      while (true) {
        final res = await api.inquiries(
          page: page,
          perPage: 100,
          period: _period,
          status: _status,
          search: _query,
        );
        if (!mounted) return;
        all.addAll(_extractList(res));
        final meta = _extractMeta(res);
        final last = asInt(meta['last_page'] ?? meta['lastPage']);
        final current =
            asInt(meta['current_page'] ?? meta['currentPage']) ?? page;
        if (last == null) {
          if (_extractList(res).length < 100) break;
        } else if (current >= last) {
          break;
        }
        page += 1;
        if (page > 50) break;
      }
      if (!mounted) return;
      setState(() {
        _rows = all;
        _loading = false;
      });
      context.read<SuperAdminProvider>().refreshUnread();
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
        AppPickerOption(id: 'all', label: l.t('Zote', 'All')),
        AppPickerOption(id: 'unread', label: l.t('Haijasomwa', 'Unread')),
        AppPickerOption(id: 'read', label: l.t('Imesomwa', 'Read')),
      ],
    );
    if (picked == null) return;
    setState(() => _status = picked.id);
    await _load();
  }

  Future<void> _pickPeriod() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Kipindi', 'Period'),
      options: [
        AppPickerOption(id: 'all', label: l.t('Zote', 'All')),
        AppPickerOption(id: 'today', label: l.t('Leo', 'Today')),
        AppPickerOption(id: 'month', label: l.t('Mwezi', 'This month')),
        AppPickerOption(id: 'year', label: l.t('Mwaka', 'This year')),
      ],
    );
    if (picked == null) return;
    setState(() => _period = picked.id);
    await _load();
  }

  bool _isUnread(Map<String, dynamic> row) {
    if (row['is_read'] == true || row['read'] == true) return false;
    if (row['is_unread'] == true || row['unread'] == true) return true;
    final st = s(row['status']).toLowerCase();
    if (st == 'read') return false;
    if (st == 'unread') return true;
    return row['read_at'] == null || s(row['read_at']).isEmpty;
  }

  Widget _headerIcon({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(icon, color: Colors.white),
          if (active)
            const Positioned(
              right: -1,
              top: -1,
              child: CircleAvatar(
                radius: 4,
                backgroundColor: Color(0xFFFFCC80),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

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
                onChanged: (v) => _query = v,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: l.t('Tafuta…', 'Search…'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: _load,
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
                          title: l.t('Hakuna maswali', 'No inquiries'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      itemCount: _rows.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final row = _rows[i];
                        final unread = _isUnread(row);
                        final id = asInt(row['id']);
                        return AppListCard(
                          compact: true,
                          icon: unread
                              ? Icons.mark_email_unread_rounded
                              : Icons.mark_email_read_outlined,
                          iconColor: unread
                              ? AppColors.primary
                              : palette.muted,
                          title: s(row['subject']).isEmpty
                              ? s(row['name'])
                              : s(row['subject']),
                          category: s(row['name']),
                          status: unread
                              ? l.t('Mpya', 'New')
                              : l.t('Imesomwa', 'Read'),
                          statusColor: unread
                              ? AppColors.primary
                              : AppColors.success,
                          statusIcon: unread
                              ? Icons.fiber_manual_record
                              : Icons.check_circle_rounded,
                          statusMeta: s(
                            row['created_human'] ?? row['created_at'],
                          ),
                          onTap: id == null
                              ? null
                              : () async {
                                  await context.push(
                                    '/super-admin/inquiries/$id',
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
      title: l.t('Maswali ya wateja', 'Customer inquiries'),
      subtitle: l.t('Inbox ya portal', 'Portal inbox'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        _headerIcon(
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
        _headerIcon(
          icon: Icons.filter_list_rounded,
          tooltip: l.t('Hali', 'Status'),
          active: _status != 'all',
          onPressed: _pickStatus,
        ),
        _headerIcon(
          icon: Icons.calendar_month_rounded,
          tooltip: l.t('Kipindi', 'Period'),
          active: _period != 'all',
          onPressed: _pickPeriod,
        ),
      ],
      body: body,
    );
  }
}
