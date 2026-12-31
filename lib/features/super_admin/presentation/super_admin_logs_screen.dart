import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import 'super_admin_widgets.dart';

class SuperAdminLogsScreen extends StatefulWidget {
  final bool visitors;
  const SuperAdminLogsScreen({super.key, this.visitors = false});

  @override
  State<SuperAdminLogsScreen> createState() => _SuperAdminLogsScreenState();
}

class _SuperAdminLogsScreenState extends State<SuperAdminLogsScreen> {
  late bool _visitors = widget.visitors;
  final _search = TextEditingController();
  String _query = '';
  bool _searchOpen = false;
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;
  bool _loadingMore = false;
  int _page = 1;
  int _lastPage = 1;
  String? _error;
  bool _photoEnabled = false;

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
      final api = context.read<SuperAdminApi>();
      final page = more ? _page + 1 : 1;
      final res = _visitors
          ? await api.visitors(page: page, search: _query)
          : await api.systemLogs(page: page, search: _query);
      if (!mounted) return;
      final chunk = extractSaList(res);
      final data = extractSaData(res);
      final meta = extractSaMeta(res);
      final last = asInt(meta['last_page'] ?? meta['lastPage']);
      _summary = asMap(data['summary'] ?? res['summary']);
      _photoEnabled = data['login_photo_capture_enabled'] == true ||
          _summary['login_photo_capture_enabled'] == true;
      setState(() {
        _rows = more ? [..._rows, ...chunk] : chunk;
        _page = page;
        _lastPage = last ?? (chunk.length < 20 ? page : page + 1);
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!more) {
          _error = e is FormError ? e.message : friendlyError(e);
        }
        _loading = false;
        _loadingMore = false;
      });
      if (more) showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _togglePhoto(bool enabled) async {
    try {
      await context.read<SuperAdminApi>().setLoginPhotoCapture(enabled);
      if (!mounted) return;
      setState(() => _photoEnabled = enabled);
      showAppToast(
        context,
        enabled
            ? context.read<LocaleProvider>().t('Picha imeanzishwa', 'Photo on')
            : context.read<LocaleProvider>().t('Picha imezimwa', 'Photo off'),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final todayLogs = '${_summary['login_logs_today'] ?? ''}';
    final todayVisitors = '${_summary['web_visitors_today'] ?? ''}';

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
          if (!_visitors)
            SwitchListTile(
              value: _photoEnabled,
              onChanged: _togglePhoto,
              title: Text(
                l.t('Picha ya kuingia', 'Login photo capture'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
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
                          title: l.t('Hakuna kumbukumbu', 'No logs'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      itemCount: _rows.length + (_hasMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        if (i >= _rows.length) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Center(
                              child: _loadingMore
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.primary,
                                      ),
                                    )
                                  : TextButton(
                                      onPressed: () => _load(more: true),
                                      child: Text(
                                        l.t('Zaidi', 'Load more'),
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                            ),
                          );
                        }
                        final row = _rows[i];
                        if (_visitors) {
                          final ip = s(row['ip_address'] ?? row['ip']);
                          final blocked = row['is_blocked'] == true;
                          return AppListCard(
                            compact: true,
                            icon: blocked
                                ? Icons.block_rounded
                                : Icons.public_rounded,
                            iconColor: blocked
                                ? const Color(0xFFC62828)
                                : const Color(0xFF1565C0),
                            title: ip,
                            category: s(
                              row['country'] ??
                                  row['city'] ??
                                  row['user_agent'],
                            ),
                            status: blocked
                                ? l.t('Imezuiwa', 'Blocked')
                                : l.t('Mgeni', 'Visitor'),
                            statusColor: blocked
                                ? const Color(0xFFC62828)
                                : AppColors.success,
                            statusMeta: s(
                              row['last_seen_human'] ??
                                  row['created_human'] ??
                                  row['created_at'],
                            ),
                            onTap: ip.isEmpty
                                ? null
                                : () async {
                                    await context.push(
                                      '/super-admin/logs/visitor?ip=$ip',
                                    );
                                    if (mounted) _load();
                                  },
                          );
                        }
                        final viewPath = saViewPath(row);
                        final id = saId(row) ?? saIdFromPath(viewPath);
                        final user = asMap(row['user'] ?? row['account']);
                        return AppListCard(
                          compact: true,
                          icon: Icons.history_rounded,
                          iconColor: AppColors.primary,
                          title: s(
                            row['username'] ??
                                row['name'] ??
                                user['username'] ??
                                user['name'] ??
                                row['email'] ??
                                user['email'],
                          ),
                          category: [
                            s(row['user_type']),
                            s(row['ip_address'] ?? row['ip']),
                          ].where((e) => e.isNotEmpty).join(' · '),
                          status: s(row['status']).isEmpty
                              ? l.t('Ingia', 'Login')
                              : s(row['status']),
                          statusColor: saStatusColor(s(row['status'])),
                          statusMeta: s(
                            row['created_human'] ??
                                row['logged_at'] ??
                                row['created_at'],
                          ),
                          onTap: id == null && viewPath.isEmpty
                              ? null
                              : () => context.push(
                                    '/super-admin/logs/${id ?? 0}',
                                    extra: viewPath,
                                  ),
                        );
                      },
                    ),
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: _visitors
          ? l.t('Wageni wa tovuti', 'Web visitors')
          : l.t('Kumbukumbu za mfumo', 'System logs'),
      subtitle: _visitors
          ? (todayVisitors.isEmpty
              ? null
              : l.t('Leo $todayVisitors', 'Today $todayVisitors'))
          : (todayLogs.isEmpty
              ? null
              : l.t('Leo $todayLogs', 'Today $todayLogs')),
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
          icon: _visitors ? Icons.login_rounded : Icons.public_rounded,
          tooltip: _visitors
              ? l.t('Kuingia', 'Logins')
              : l.t('Wageni', 'Visitors'),
          active: _visitors,
          onPressed: () {
            setState(() => _visitors = !_visitors);
            _load();
          },
        ),
      ],
      body: body,
    );
  }
}

class SuperAdminLogDetailScreen extends StatefulWidget {
  final int logId;
  final String? viewPath;
  const SuperAdminLogDetailScreen({
    super.key,
    required this.logId,
    this.viewPath,
  });

  @override
  State<SuperAdminLogDetailScreen> createState() =>
      _SuperAdminLogDetailScreenState();
}

class _SuperAdminLogDetailScreenState extends State<SuperAdminLogDetailScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _acting = false;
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
      final res = await context.read<SuperAdminApi>().systemLog(
            widget.logId,
            viewPath: widget.viewPath,
          );
      if (!mounted) return;
      final data = extractSaData(res);
      final nested = asMap(data['log'] ?? data['view']);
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

  bool _hasAction(String key) => saHasAction(_data ?? const {}, key);

  Future<void> _toggleBlock() async {
    final row = _data ?? const <String, dynamic>{};
    final ip = s(row['ip_address'] ?? row['ip']);
    if (ip.isEmpty) return;
    final l = context.read<LocaleProvider>();
    final unblock =
        _hasAction('unblock_ip') || row['is_blocked'] == true;
    final ok = await showAppConfirm(
      context,
      title: unblock
          ? l.t('Fungua IP?', 'Unblock IP?')
          : l.t('Zuia IP?', 'Block IP?'),
      message: ip,
      confirmLabel: unblock ? l.t('Fungua', 'Unblock') : l.t('Zuia', 'Block'),
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    try {
      final api = context.read<SuperAdminApi>();
      if (unblock) {
        await api.unblockIp(ip);
      } else {
        await api.blockIp(ip);
      }
      if (!mounted) return;
      showAppToast(
        context,
        unblock
            ? l.t('Imefunguliwa', 'Unblocked')
            : l.t('Imezuiwa', 'Blocked'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final row = _data ?? const <String, dynamic>{};
    final user = asMap(row['user'] ?? row['account']);
    final activities = asMaps(row['activities']);
    final hasPhoto = row['has_photo'] == true ||
        s(row['photo_url'] ?? row['photo']).isNotEmpty;
    final photo = s(row['photo_url'] ?? row['photo']);
    final lat = double.tryParse('${row['latitude'] ?? ''}');
    final lng = double.tryParse('${row['longitude'] ?? ''}');
    final hasGps = row['has_gps'] == true || (lat != null && lng != null);
    final mapsUrl = s(row['maps_url']);
    final canUnblock =
        _hasAction('unblock_ip') || row['is_blocked'] == true;
    final canBlock = _hasAction('block_ip') ||
        (!canUnblock && s(row['ip_address'] ?? row['ip']).isNotEmpty);
    final username = s(
      row['username'] ??
          row['name'] ??
          user['username'] ??
          user['name'] ??
          row['email'],
    );

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            saTable(context, l.t('Mtumiaji', 'User'), [
              (l.t('Jina', 'User'), username),
              (l.t('Aina', 'Type'), s(row['user_type'] ?? user['user_type'])),
              (l.t('IP', 'IP'), s(row['ip_address'] ?? row['ip'])),
              (l.t('Kifaa', 'Device'), s(row['device'] ?? row['user_agent'])),
              (l.t('Kivinjari', 'Browser'), s(row['browser'])),
              (l.t('OS', 'OS'), s(row['os'] ?? row['operating_system'])),
              (
                l.t('Tarehe', 'Date'),
                s(row['created_human'] ?? row['logged_at'] ?? row['created_at']),
              ),
            ]),
            if (hasGps && lat != null && lng != null) ...[
              const SizedBox(height: 18),
              Text(
                l.t('Ramani', 'Map').toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.4,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 180,
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: LatLng(lat, lng),
                      initialZoom: 15,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.pinchZoom |
                            InteractiveFlag.drag,
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.shulexpert.shule_xpert',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: LatLng(lat, lng),
                            width: 36,
                            height: 36,
                            child: const Icon(
                              Icons.place_rounded,
                              color: AppColors.primary,
                              size: 36,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (mapsUrl.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => launchUrl(
                      Uri.parse(mapsUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(l.t('Fungua ramani', 'Open map')),
                  ),
                ),
            ],
            if (activities.isNotEmpty) ...[
              const SizedBox(height: 18),
              saTable(
                context,
                l.t('Shughuli', 'Activities'),
                [
                  for (final a in activities)
                    (
                      s(a['time'] ?? a['method']).isEmpty
                          ? l.t('Hatua', 'Step')
                          : s(a['time'] ?? a['method']),
                      [
                        s(a['friendly_description'] ?? a['description']),
                        [
                          s(a['method']),
                          s(a['url']),
                        ].where((e) => e.isNotEmpty).join(' '),
                      ].where((e) => e.isNotEmpty).join('\n'),
                    ),
                ],
              ),
            ],
            if (hasPhoto && photo.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                l.t('Picha', 'Photo').toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.4,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  photo,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Kumbukumbu', 'Log detail'),
      subtitle: username.isEmpty ? null : username,
      bottomBar: _data == null || (!canBlock && !canUnblock)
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
                    onPressed: _acting ? null : _toggleBlock,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: canUnblock
                          ? Colors.white
                          : AppColors.primary,
                      foregroundColor: canUnblock
                          ? AppColors.primary
                          : Colors.white,
                      elevation: 0,
                      side: canUnblock
                          ? const BorderSide(
                              color: AppColors.primary,
                              width: 1.5,
                            )
                          : BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _acting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            canUnblock
                                ? l.t('Fungua IP', 'Unblock IP')
                                : l.t('Zuia IP', 'Block IP'),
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

class SuperAdminVisitorDetailScreen extends StatefulWidget {
  final String ip;
  const SuperAdminVisitorDetailScreen({super.key, required this.ip});

  @override
  State<SuperAdminVisitorDetailScreen> createState() =>
      _SuperAdminVisitorDetailScreenState();
}

class _SuperAdminVisitorDetailScreenState
    extends State<SuperAdminVisitorDetailScreen> {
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
      final res =
          await context.read<SuperAdminApi>().visitorDetails(widget.ip);
      if (!mounted) return;
      setState(() {
        _data = extractSaData(res);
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
    final blocked = row['is_blocked'] == true;

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            saTable(context, l.t('Mgeni', 'Visitor'), [
              (l.t('IP', 'IP'), s(row['ip_address'] ?? widget.ip)),
              (l.t('Nchi', 'Country'), s(row['country'])),
              (l.t('Jiji', 'City'), s(row['city'])),
              (l.t('Kifaa', 'Agent'), s(row['user_agent'])),
              (
                l.t('Ziara', 'Hits'),
                s(row['hits'] ?? row['visits'] ?? row['count']),
              ),
              (
                l.t('Mwisho', 'Last seen'),
                s(row['last_seen_human'] ?? row['last_seen']),
              ),
            ]),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: widget.ip,
      subtitle: l.t('Mgeni wa tovuti', 'Web visitor'),
      actions: [
        IconButton(
          tooltip: blocked ? l.t('Fungua', 'Unblock') : l.t('Zuia', 'Block'),
          onPressed: () async {
            final ok = await showAppConfirm(
              context,
              title: blocked
                  ? l.t('Fungua IP?', 'Unblock IP?')
                  : l.t('Zuia IP?', 'Block IP?'),
              message: widget.ip,
              confirmLabel:
                  blocked ? l.t('Fungua', 'Unblock') : l.t('Zuia', 'Block'),
            );
            if (!ok || !mounted) return;
            final api = context.read<SuperAdminApi>();
            try {
              if (blocked) {
                await api.unblockIp(widget.ip);
              } else {
                await api.blockIp(widget.ip);
              }
              if (!mounted) return;
              showAppToast(
                context,
                blocked
                    ? l.t('Imefunguliwa', 'Unblocked')
                    : l.t('Imezuiwa', 'Blocked'),
              );
              await _load();
            } catch (e) {
              if (!mounted) return;
              showAppToast(context, friendlyError(e), error: true);
            }
          },
          icon: Icon(
            blocked ? Icons.lock_open_rounded : Icons.block_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: body,
    );
  }
}
