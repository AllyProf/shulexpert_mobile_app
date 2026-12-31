import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../auth/data/auth_provider.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../profile/presentation/account_screen.dart';
import '../data/board_api.dart';
import '../data/board_provider.dart';
import 'board_meetings_screen.dart';
import 'board_messages_screen.dart';
import 'board_widgets.dart';

class _Service {
  final IconData icon;
  final Color color;
  final String label;
  final String route;
  final int badge;
  const _Service(
    this.icon,
    this.color,
    this.label,
    this.route, {
    this.badge = 0,
  });
}

List<_Service> _services(BoardProvider b, LocaleProvider l) => [
  if (b.can('can_view_messages'))
    _Service(
      Icons.mail_rounded,
      const Color(0xFF1565C0),
      l.t('Ujumbe', 'Messages'),
      '/board/messages',
      badge: b.unreadMessages,
    ),
  if (b.can('can_view_members'))
    _Service(
      Icons.groups_rounded,
      const Color(0xFF2E7D32),
      l.t('Wajumbe', 'Members'),
      '/board/members',
    ),
  if (b.can('can_view_committees'))
    _Service(
      Icons.account_tree_rounded,
      const Color(0xFF7E57C2),
      l.t('Kamati', 'Committees'),
      '/board/committees',
    ),
  if (b.can('can_view_meetings'))
    _Service(
      Icons.event_rounded,
      AppColors.primary,
      l.t('Mikutano', 'Meetings'),
      '/board/meetings',
    ),
  if (b.can('can_view_minutes'))
    _Service(
      Icons.description_rounded,
      const Color(0xFFEF6C00),
      l.t('Muhtasari', 'Minutes'),
      '/board/minutes',
    ),
  if (b.can('can_view_resolutions'))
    _Service(
      Icons.gavel_rounded,
      const Color(0xFF00897B),
      l.t('Maazimio', 'Resolutions'),
      '/board/resolutions',
    ),
  if (b.can('can_view_action_items'))
    _Service(
      Icons.task_alt_rounded,
      const Color(0xFFC62828),
      l.t('Majukumu', 'Action items'),
      '/board/action-items',
    ),
  if (b.can('can_view_documents'))
    _Service(
      Icons.folder_rounded,
      const Color(0xFF455A64),
      l.t('Nyaraka', 'Documents'),
      '/board/documents',
    ),
  // Staff-only portals — hide unless board profile grants access.
  if (b.canViewSgpm)
    _Service(
      Icons.checklist_rounded,
      const Color(0xFF1565C0),
      l.t('Kazi (SGPM)', 'SGPM Tasks'),
      '/staff/sgpm',
    ),
  if (b.canViewScorecard)
    _Service(
      Icons.insights_rounded,
      const Color(0xFF2E7D32),
      l.t('Utendaji', 'Scorecard'),
      '/staff/scorecard',
    ),
  _Service(
    Icons.calculate_rounded,
    AppColors.primary,
    l.t('Zana za Hisabati', 'Mathematics Toolkit'),
    '/math-toolkit',
  ),
  _Service(
    Icons.edit_note_rounded,
    const Color(0xFF00897B),
    l.t('Daftari langu', 'My Notebook'),
    '/notebook',
  ),
  _Service(
    Icons.view_in_ar_rounded,
    const Color(0xFF5E35B1),
    l.t('Kujifunza kwa 3D', 'Interactive Learning'),
    '/learning',
  ),
];

/// Board home tabs. Bottom nav lives in [BoardShell] so module routes keep it.
class BoardHomeScreen extends StatelessWidget {
  const BoardHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tab =
        (int.tryParse(GoRouterState.of(context).uri.queryParameters['tab'] ??
                '0') ??
            0)
            .clamp(0, 4);
    void goHome() => context.go('/board?tab=0');
    void openMessages() => context.go('/board?tab=2');

    final pages = <Widget>[
      _BoardHomeTab(onOpenMessages: openMessages),
      BoardServicesScreen(embedded: true, onBack: goHome),
      BoardMessagesScreen(embedded: true, onBack: goHome),
      BoardMeetingsScreen(embedded: true, onBack: goHome),
      AccountScreen(embedded: true, onBack: goHome),
    ];

    return KeyedSubtree(key: ValueKey(tab), child: pages[tab]);
  }
}

/// Services tab – same layout as the parent services menu.
class BoardServicesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const BoardServicesScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<BoardServicesScreen> createState() => _BoardServicesScreenState();
}

class _BoardServicesScreenState extends State<BoardServicesScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final locale = context.watch<LocaleProvider>();
    final board = context.watch<BoardProvider>();
    final items = _services(board, locale)
        .where((e) => e.label.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return AppScreenScaffold(
      title: locale.t('Huduma za bodi', 'Board services'),
      subtitle: locale.t('Menyu ya portal', 'Portal menu'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: locale.t('Tafuta…', 'Search…'),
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
            child: items.isEmpty
                ? AppEmptyState(
                    title: locale.t('Hakuna huduma', 'No services'),
                    subtitle: locale.t(
                      'Hakuna huduma zinazolingana na utafutaji.',
                      'No services match your search.',
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: items.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.68,
                        ),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      return Pressable(
                        delay: Duration(milliseconds: 35 * (i % 10)),
                        onTap: () => context.push(item.route),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                          decoration: BoxDecoration(
                            color: palette.chip,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Badge(
                                isLabelVisible: item.badge > 0,
                                label: Text('${item.badge}'),
                                child: Icon(
                                  item.icon,
                                  color: item.color,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.label,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: palette.text,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Home tab – mirrors the parent dashboard layout.
class _BoardHomeTab extends StatefulWidget {
  final VoidCallback onOpenMessages;
  const _BoardHomeTab({required this.onOpenMessages});

  @override
  State<_BoardHomeTab> createState() => _BoardHomeTabState();
}

class _BoardHomeTabState extends State<_BoardHomeTab> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<BoardApi>().dashboard();
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  bool _isMeetingEnded(Map<String, dynamic> m) {
    final st = s(m['status']).toLowerCase();
    if (st.contains('end') ||
        st.contains('complet') ||
        st.contains('close') ||
        st.contains('cancel') ||
        st.contains('done')) {
      return true;
    }
    final dateStr = s(m['meeting_date']).trim();
    if (dateStr.isEmpty) return false;
    final timeStr = s(m['end_time'] ?? m['start_time']).trim();
    final combined = timeStr.isNotEmpty ? '${dateStr}T$timeStr' : dateStr;
    final parsed = DateTime.tryParse(combined) ?? DateTime.tryParse(dateStr);
    if (parsed == null) return false;
    final cutoff = timeStr.isEmpty
        ? DateTime(parsed.year, parsed.month, parsed.day, 23, 59, 59)
        : parsed;
    return cutoff.isBefore(DateTime.now());
  }

  Widget _title(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: context.palette.text,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final locale = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final board = context.watch<BoardProvider>();

    final data = _data ?? const <String, dynamic>{};
    final stats = asMap(data['stats']);
    final meetings = asMaps(data['upcoming_meetings']);
    final actions = asMaps(data['my_action_items']);
    final minutes = asMaps(data['pending_minutes']);
    final resolutions = asMaps(data['recent_resolutions']);
    final next = meetings.isNotEmpty ? meetings.first : null;

    final subtitle = [
      if (auth.positionName.isNotEmpty) auth.positionName,
      if (auth.schoolName.isNotEmpty) auth.schoolName,
    ].join(' · ');

    final quick = [
      if (board.can('can_view_meetings'))
        (
          Icons.event_outlined,
          locale.t('Mikutano', 'Meetings'),
          () => context.push('/board/meetings'),
        ),
      if (board.can('can_view_messages'))
        (
          Icons.mail_outline_rounded,
          locale.t('Ujumbe', 'Messages'),
          widget.onOpenMessages,
        ),
      if (board.can('can_view_documents'))
        (
          Icons.folder_outlined,
          locale.t('Nyaraka', 'Documents'),
          () => context.push('/board/documents'),
        ),
    ];

    final metrics = [
      (
        Icons.event_rounded,
        AppColors.primary,
        locale.t('Mikutano', 'Meetings'),
        '${stats['upcoming_meetings'] ?? 0}',
        '/board/meetings',
      ),
      (
        Icons.task_alt_rounded,
        AppColors.primaryLight,
        locale.t('Majukumu', 'Open'),
        '${stats['open_actions'] ?? 0}',
        '/board/action-items',
      ),
      (
        Icons.person_pin_rounded,
        const Color(0xFF1565C0),
        locale.t('Yangu', 'Mine'),
        '${stats['my_actions'] ?? 0}',
        '/board/action-items',
      ),
      (
        Icons.folder_rounded,
        const Color(0xFF455A64),
        locale.t('Nyaraka', 'Docs'),
        '${stats['documents'] ?? 0}',
        '/board/documents',
      ),
    ];

    final services = [
      for (final t in _services(board, locale))
        (t.icon, t.color, t.label, t.route),
    ];

    Widget listSection(
      String title,
      List<Map<String, dynamic>> rows,
      Widget Function(Map<String, dynamic>) card,
    ) {
      if (rows.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title(context, title),
            const SizedBox(height: 12),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: card(r),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: HomeProfileBar(
              unread: board.unreadMessages,
              subtitle: subtitle.isEmpty
                  ? locale.t('Mjumbe wa Bodi', 'Board member')
                  : subtitle,
              onBellTap: widget.onOpenMessages,
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: palette.page,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              clipBehavior: Clip.antiAlias,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  await board.loadProfile();
                  await _load();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
                  children: [
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          color: AppColors.primary,
                          minHeight: 2,
                        ),
                      ),
                    const SystemAlertsStrip(),
                    if (quick.isNotEmpty) ...[
                      HomeQuickCard(items: quick),
                      const SizedBox(height: 14),
                    ],
                    if (next != null) ...[
                      Builder(
                        builder: (_) {
                          final ended = _isMeetingEnded(next);
                          final bannerColor = ended
                              ? const Color(0xFFC62828)
                              : const Color(0xFF2E7D32);
                          final sub = [
                            s(next['title']),
                            '${s(next['meeting_date'])} ${s(next['start_time'])}'
                                .trim(),
                          ].where((e) => e.isNotEmpty).join(' · ');
                          return Material(
                            color: bannerColor,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () => context.push(
                                '/board/meetings/${next['meetingID']}',
                              ),
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  11,
                                  10,
                                  11,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      ended
                                          ? Icons.event_busy_rounded
                                          : Icons.event_available_rounded,
                                      size: 18,
                                      color: Colors.white.withValues(
                                        alpha: 0.95,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            ended
                                                ? locale.t(
                                                    'Mkutano umemalizika',
                                                    'Meeting ended',
                                                  )
                                                : locale.t(
                                                    'Mkutano ujao',
                                                    'Next meeting',
                                                  ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                          if (sub.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              sub,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Century Gothic',
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white.withValues(
                                                  alpha: 0.9,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      height: 30,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        locale.t('Fungua', 'Open'),
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: bannerColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 18),
                    _title(context, locale.t('Muhtasari', 'Overview')),
                    const SizedBox(height: 12),
                    HomeTodayMetrics(items: metrics),
                    const SizedBox(height: 20),
                    _title(context, locale.t('Huduma', 'Services')),
                    const SizedBox(height: 12),
                    HomeServicesGrid(items: services),
                    listSection(
                      locale.t('Mikutano ijayo', 'Upcoming meetings'),
                      meetings,
                      (m) => _BoardResultStyleCard(
                        icon: Icons.event_rounded,
                        iconColor: _isMeetingEnded(m)
                            ? const Color(0xFFC62828)
                            : AppColors.primary,
                        title: s(m['title']),
                        subtitle: [
                          s(m['meeting_type']),
                          '${s(m['meeting_date'])} ${s(m['start_time'])}'
                              .trim(),
                        ].where((e) => e.isNotEmpty).join(' · '),
                        actionLabel: locale.t('Angalia', 'View'),
                        onTap: () =>
                            context.push('/board/meetings/${m['meetingID']}'),
                      ),
                    ),
                    listSection(
                      locale.t('Majukumu yangu', 'My action items'),
                      actions,
                      (a) => AppListCard(
                        icon: Icons.task_alt_rounded,
                        iconColor: const Color(0xFFC62828),
                        title: s(a['title']),
                        category: s(a['priority']),
                        meta: s(a['due_date']),
                        status: s(a['status']),
                        statusColor: boardStatusColor(s(a['status'])),
                        onTap: () => context.push('/board/action-items'),
                      ),
                    ),
                    listSection(
                      locale.t('Muhtasari unasubiri', 'Pending minutes'),
                      minutes,
                      (m) => _BoardResultStyleCard(
                        icon: Icons.description_rounded,
                        iconColor: const Color(0xFFEF6C00),
                        title: s(m['title']),
                        subtitle: [
                          s(asMap(m['meeting'])['title']),
                          s(m['status']),
                        ].where((e) => e.isNotEmpty).join(' · '),
                        actionLabel: locale.t('Angalia', 'View'),
                        onTap: () => context.push('/board/minutes'),
                      ),
                    ),
                    listSection(
                      locale.t('Maazimio ya karibuni', 'Recent resolutions'),
                      resolutions,
                      (r) => AppListCard(
                        icon: Icons.gavel_rounded,
                        iconColor: const Color(0xFF00897B),
                        title: s(r['title']),
                        category: s(r['resolution_number']),
                        meta: s(r['resolution_date']),
                        status: s(r['status']),
                        statusColor: boardStatusColor(s(r['status'])),
                        onTap: () => context.push('/board/resolutions'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardResultStyleCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  const _BoardResultStyleCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 22, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? '—' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: ink,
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
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
