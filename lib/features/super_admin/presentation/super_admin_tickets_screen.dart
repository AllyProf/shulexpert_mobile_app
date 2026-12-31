import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/services/offline_ticket_queue.dart';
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
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/super_admin_api.dart';
import '../data/super_admin_provider.dart';
import 'super_admin_widgets.dart';

typedef _TicketFilter = ({
  IconData icon,
  String title,
  Map<String, String> options,
  String value,
  void Function(String value) apply,
});

class SuperAdminTicketsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const SuperAdminTicketsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<SuperAdminTicketsScreen> createState() =>
      _SuperAdminTicketsScreenState();
}

class _SuperAdminTicketsScreenState extends State<SuperAdminTicketsScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _searchOpen = false;
  String _status = '';
  String _priority = '';
  String _category = '';
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _summary = {};
  Map<String, String> _statuses = const {};
  Map<String, String> _priorities = const {};
  Map<String, String> _categories = const {};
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

  Map<String, String> _optMap(dynamic raw) {
    if (raw is Map) {
      return {for (final e in raw.entries) '${e.key}': '${e.value}'};
    }
    return const {};
  }

  List<Map<String, dynamic>> _listFrom(dynamic v) {
    if (v is List) return asMaps(v);
    if (v is Map) {
      final m = Map<String, dynamic>.from(v);
      return asMaps(m['data'] ?? m['tickets'] ?? m['items'] ?? m['records']);
    }
    return const [];
  }

  List<Map<String, dynamic>> _ticketsFrom(Map<String, dynamic> res) {
    final data = extractSaData(res);
    for (final raw in [
      data['tickets'],
      data['support_tickets'],
      res['tickets'],
      res['support_tickets'],
      if (res['data'] is List) res['data'],
      data['items'],
    ]) {
      final rows = _listFrom(raw);
      if (rows.isNotEmpty) return rows;
    }
    for (final key in const ['tickets', 'support_tickets']) {
      final node = data[key] ?? res[key];
      if (node is Map &&
          (node.containsKey('data') ||
              node.containsKey('current_page') ||
              node.containsKey('meta'))) {
        return _listFrom(node);
      }
    }
    return const [];
  }

  Map<String, dynamic> _ticketsMeta(Map<String, dynamic> res) {
    final data = extractSaData(res);
    for (final raw in [data['tickets'], data['support_tickets'], data, res]) {
      final m = asMap(raw);
      if (m['current_page'] != null || m['last_page'] != null) return m;
      final meta = asMap(m['meta'] ?? m['pagination']);
      if (meta['current_page'] != null || meta['last_page'] != null) {
        return meta;
      }
    }
    return extractSaMeta(res);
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
      final res = await context.read<SuperAdminApi>().supportTickets(
        page: page,
        status: _status,
        priority: _priority,
        category: _category,
        search: _query,
      );
      if (!mounted) return;
      final chunk = _ticketsFrom(res);
      final data = extractSaData(res);
      final meta = _ticketsMeta(res);
      final options = asMap(data['options'] ?? res['options']);
      final last = asInt(meta['last_page'] ?? meta['lastPage']);
      setState(() {
        _rows = more ? [..._rows, ...chunk] : chunk;
        _page = page;
        _lastPage = last ?? (chunk.length < 25 ? page : page + 1);
        _summary = asMap(data['summary'] ?? res['summary']);
        _statuses = _optMap(options['statuses']);
        _priorities = _optMap(options['priorities']);
        _categories = _optMap(options['categories']);
        _loading = false;
        _loadingMore = false;
      });
      final queue = asInt(_summary['queue']);
      if (queue != null) {
        context.read<SuperAdminProvider>().setOpenTickets(queue);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!more) _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  List<_TicketFilter> _filters(LocaleProvider l) => [
    (
      icon: Icons.flag_rounded,
      title: l.t('Hali', 'Status'),
      options: _statuses,
      value: _status,
      apply: (v) => _status = v,
    ),
    (
      icon: Icons.priority_high_rounded,
      title: l.t('Kipaumbele', 'Priority'),
      options: _priorities,
      value: _priority,
      apply: (v) => _priority = v,
    ),
    (
      icon: Icons.category_rounded,
      title: l.t('Aina', 'Category'),
      options: _categories,
      value: _category,
      apply: (v) => _category = v,
    ),
  ];

  /// First what to filter by, then the choice.
  Future<void> _pickFilter() async {
    final l = context.read<LocaleProvider>();
    final all = l.t('Zote', 'All');
    final filters = _filters(l);
    final which = await pickFromSheet(
      context: context,
      title: l.t('Chuja tiketi', 'Filter tickets'),
      options: [
        for (final (i, f) in filters.indexed)
          AppPickerOption(
            id: '$i',
            label: f.title,
            icon: f.icon,
            subtitle: f.value.isEmpty ? all : f.options[f.value] ?? f.value,
          ),
      ],
    );
    if (which == null || !mounted) return;
    final filter = filters[int.parse(which.id)];
    final picked = await pickFromSheet(
      context: context,
      title: filter.title,
      options: [
        AppPickerOption(id: '', label: all, selected: filter.value.isEmpty),
        for (final e in filter.options.entries)
          AppPickerOption(
            id: e.key,
            label: e.value,
            selected: e.key == filter.value,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    _applyFilter(filter, picked.id);
  }

  void _applyFilter(_TicketFilter filter, String value) {
    filter.apply(value);
    _load();
  }

  /// The filters in use, each with a tap to remove it.
  Widget _activeFilters(LocaleProvider l) {
    final active = _filters(l).where((f) => f.value.isNotEmpty).toList();
    if (active.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Wrap(
          spacing: 8,
          children: [
            for (final f in active)
              InputChip(
                label: Text('${f.title}: ${f.options[f.value] ?? f.value}'),
                labelStyle: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
                backgroundColor: palette.card,
                side: BorderSide(color: palette.border),
                deleteIconColor: palette.muted,
                deleteButtonTooltipMessage: l.t('Ondoa', 'Remove'),
                onPressed: _pickFilter,
                onDeleted: () => _applyFilter(f, ''),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final queue = '${_summary['queue'] ?? ''}';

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
          _activeFilters(l),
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
                          title: l.t('Hakuna tiketi', 'No tickets'),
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
                            onPressed: _loadingMore
                                ? null
                                : () => _load(more: true),
                            child: Text(l.t('Zaidi', 'Load more')),
                          );
                        }
                        final row = _rows[i];
                        final school = asMap(row['school']);
                        final id = saId(row);
                        final path = saViewPath(row);
                        final status = s(row['status_label'] ?? row['status']);
                        final statusKey = s(row['status']);
                        final subject = s(row['subject']);
                        return AppListCard(
                          compact: true,
                          icon: saTicketStatusIcon(statusKey),
                          iconColor: saStatusColor(statusKey),
                          title: subject.isEmpty
                              ? s(
                                  row['ticket_no'] ??
                                      row['reference'] ??
                                      row['code'] ??
                                      '#${id ?? ''}',
                                )
                              : subject,
                          category: s(
                            school['school_name'] ??
                                row['created_by_name'] ??
                                row['school_name'],
                          ),
                          line2: s(row['priority_label'] ?? row['priority']),
                          status: status,
                          statusColor: saStatusColor(statusKey),
                          statusIcon: saTicketStatusIcon(statusKey),
                          statusMeta: s(
                            row['created_human'] ?? row['created_at_label'],
                          ),
                          onTap: id == null && path.isEmpty
                              ? null
                              : () async {
                                  await context.push(
                                    '/super-admin/tickets/${id ?? 0}',
                                    extra: path,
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
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      title: l.t('Tiketi za msaada', 'Support tickets'),
      subtitle: queue.isEmpty
          ? l.t('Foleni', 'Queue')
          : l.t('$queue kwenye foleni', '$queue in queue'),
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
          icon: Icons.filter_list_rounded,
          tooltip: l.t('Chuja', 'Filter'),
          active: _filters(l).any((f) => f.value.isNotEmpty),
          onPressed: _pickFilter,
        ),
      ],
      body: body,
    );
  }
}

class SuperAdminTicketDetailScreen extends StatefulWidget {
  final int ticketId;
  final String? viewPath;
  const SuperAdminTicketDetailScreen({
    super.key,
    required this.ticketId,
    this.viewPath,
  });

  @override
  State<SuperAdminTicketDetailScreen> createState() =>
      _SuperAdminTicketDetailScreenState();
}

class _SuperAdminTicketDetailScreenState
    extends State<SuperAdminTicketDetailScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  bool _internal = false;
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<SuperAdminApi>().supportTicket(
        widget.ticketId,
        viewPath: widget.viewPath,
      );
      if (!mounted) return;
      final data = extractSaData(res);
      final nested = asMap(data['ticket']);
      setState(() {
        _data = nested.isNotEmpty ? nested : data;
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

  Future<void> _reply() async {
    if (!await confirmAction(
      context,
      sw: 'Tuma jibu hili?',
      en: 'Send this reply?',
    )) {
      return;
    }
    if (!mounted) return;
    final text = _message.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final res = await context.read<SuperAdminApi>().replySupportTicket(
        widget.ticketId,
        message: text,
        isInternal: _internal,
      );
      if (!mounted) return;
      _message.clear();
      final data = extractSaData(res);
      final nested = asMap(data['ticket']);
      setState(() {
        _data = nested.isNotEmpty ? nested : (data.isNotEmpty ? data : _data);
        _sending = false;
        _internal = false;
      });
      showAppToast(
        context,
        context.read<LocaleProvider>().t('Jibu limetumwa', 'Reply sent'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      if (isNetworkError(e)) {
        await OfflineTicketQueue.instance.enqueueReply(
          ticketId: widget.ticketId,
          message: text,
          isInternal: _internal,
        );
        if (!mounted) return;
        _message.clear();
        showAppToast(
          context,
          context.read<LocaleProvider>().t(
            'Hakuna intaneti — jibu linasubiri kutumwa',
            'Offline — reply is waiting to send',
          ),
          animate: false,
        );
        return;
      }
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _setStatus() async {
    final l = context.read<LocaleProvider>();
    const opts = {
      'open': 'Open',
      'in_progress': 'In Progress',
      'waiting': 'Waiting',
      'resolved': 'Resolved',
      'closed': 'Closed',
    };
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Hali', 'Status'),
      options: [
        for (final e in opts.entries)
          AppPickerOption(id: e.key, label: e.value),
      ],
    );
    if (picked == null) return;
    try {
      await context.read<SuperAdminApi>().setSupportTicketStatus(
        widget.ticketId,
        status: picked.id,
      );
      if (!mounted) return;
      showAppToast(context, l.t('Hali imesasishwa', 'Status updated'));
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
    final row = _data ?? const <String, dynamic>{};
    final school = asMap(row['school']);
    final replies = asMaps(row['replies']);
    final canReply = saHasAction(row, 'reply') || _data != null;
    final statusKey = s(row['status']);
    final statusLabel = s(row['status_label'] ?? row['status']);
    final statusColor = saStatusColor(statusKey);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Tiketi haipo', 'Ticket not found'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                children: [
                  Material(
                    color: statusColor.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: statusColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: InkWell(
                      onTap: _setStatus,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              saTicketStatusIcon(statusKey),
                              color: statusColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                statusLabel.isEmpty
                                    ? l.t('Hali', 'Status')
                                    : statusLabel,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: statusColor,
                                ),
                              ),
                            ),
                            Text(
                              l.t('Badilisha', 'Change'),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  saTable(context, l.t('Tiketi', 'Ticket'), [
                    (
                      l.t('Shule', 'School'),
                      s(school['school_name'] ?? row['school_name']),
                    ),
                    (l.t('Aliyeunda', 'Opened by'), s(row['created_by_name'])),
                    (
                      l.t('Aina', 'Category'),
                      s(row['category_label'] ?? row['category']),
                    ),
                    (
                      l.t('Kipaumbele', 'Priority'),
                      s(row['priority_label'] ?? row['priority']),
                    ),
                    (l.t('Maelezo', 'Description'), s(row['description'])),
                  ]),
                  if (replies.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      l.t('Majibu', 'Thread').toUpperCase(),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        letterSpacing: 0.4,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final r in replies)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppListCard(
                          compact: true,
                          icon: r['is_internal'] == true
                              ? Icons.lock_rounded
                              : Icons.chat_bubble_outline_rounded,
                          iconColor: r['is_internal'] == true
                              ? const Color(0xFFEF6C00)
                              : AppColors.primary,
                          title: s(r['user_name']),
                          status: r['is_internal'] == true
                              ? l.t('Ndani', 'Internal')
                              : s(r['user_type']),
                          statusColor: r['is_internal'] == true
                              ? const Color(0xFFEF6C00)
                              : AppColors.primary,
                          statusIcon: r['is_internal'] == true
                              ? Icons.lock_rounded
                              : Icons.verified_rounded,
                          statusMeta: s(
                            r['created_human'] ?? r['created_at_label'],
                          ),
                          footer: Text(
                            s(r['message']),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13,
                              height: 1.35,
                              color: palette.text,
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (canReply)
            Material(
              color: palette.card,
              shape: Border(top: BorderSide(color: palette.border)),
              child: SafeArea(
                top: false,
                minimum: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  12 + RoleNavInset.clearOf(context),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _message,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 5000,
                      decoration: InputDecoration(
                        hintText: l.t('Andika jibu…', 'Write a reply…'),
                        filled: true,
                        fillColor: palette.page,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        counterText: '',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _internal,
                      onChanged: (v) => setState(() => _internal = v),
                      title: Text(
                        l.t('Dokezo la ndani', 'Internal note'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 50,
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _sending ? null : _reply,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _sending
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                l.t('Tuma', 'Send'),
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
            ),
        ],
      );
    }

    return AppScreenScaffold(
      title: s(row['subject']).isEmpty
          ? l.t('Tiketi', 'Ticket')
          : s(row['subject']),
      subtitle: statusLabel.isEmpty ? null : statusLabel,
      actions: [
        if (_data != null)
          IconButton(
            tooltip: l.t('Hali', 'Status'),
            onPressed: _setStatus,
            icon: Icon(saTicketStatusIcon(statusKey), color: Colors.white),
          ),
      ],
      body: body,
    );
  }
}
