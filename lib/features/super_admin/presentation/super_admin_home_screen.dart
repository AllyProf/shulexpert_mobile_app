import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../profile/presentation/account_screen.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/super_admin_api.dart';
import '../data/super_admin_provider.dart';
import 'super_admin_inquiries_screen.dart';
import 'super_admin_school_requests_screen.dart';
import 'super_admin_shell.dart';
import 'super_admin_tickets_screen.dart';

class SuperAdminHomeScreen extends StatefulWidget {
  final int initialTab;
  const SuperAdminHomeScreen({super.key, this.initialTab = 0});

  @override
  State<SuperAdminHomeScreen> createState() => _SuperAdminHomeScreenState();
}

class _SuperAdminHomeScreenState extends State<SuperAdminHomeScreen>
    with WidgetsBindingObserver {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialTab.clamp(0, 4);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AuthProvider>().refreshCapabilities();
      context.read<SuperAdminProvider>().refreshUnread();
    });
  }

  @override
  void didUpdateWidget(covariant SuperAdminHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab.clamp(0, 4);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<AuthProvider>().refreshCapabilities();
      context.read<SuperAdminProvider>().refreshUnread();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final sa = context.watch<SuperAdminProvider>();
    void goHome() => setState(() => _index = 0);
    void openTickets() => setState(() => _index = 1);
    void openInquiries() => setState(() => _index = 2);
    void openProfile() => setState(() => _index = 4);

    final pages = <Widget>[
      _SuperAdminHomeTab(
        onOpenInquiries: openInquiries,
        onOpenProfile: openProfile,
        onOpenTickets: openTickets,
      ),
      SuperAdminTicketsScreen(embedded: true, onBack: goHome),
      SuperAdminInquiriesScreen(embedded: true, onBack: goHome),
      SuperAdminSchoolRequestsScreen(embedded: true, onBack: goHome),
      AccountScreen(
        embedded: true,
        onBack: goHome,
        title: locale.t('Wasifu', 'Profile'),
      ),
    ];

    final hideNav = RoleBottomNav.keyboardOpen(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: hideNav
          ? null
          : RoleBottomNav(
              items: superAdminNavSpecs(
                locale,
                pending: sa.pendingRequests,
                tickets: sa.openTickets,
              ),
              index: _index,
              onTap: (i) {
                setState(() => _index = i);
                context.read<SuperAdminProvider>().refreshUnread();
              },
            ),
    );
  }
}

class _SuperAdminHomeTab extends StatefulWidget {
  final VoidCallback onOpenInquiries;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenTickets;
  const _SuperAdminHomeTab({
    required this.onOpenInquiries,
    required this.onOpenProfile,
    required this.onOpenTickets,
  });

  @override
  State<_SuperAdminHomeTab> createState() => _SuperAdminHomeTabState();
}

class _SuperAdminHomeTabState extends State<_SuperAdminHomeTab>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _mobileBanners = [];
  List<Map<String, dynamic>> _recent = [];
  bool _loading = true;
  String? _error;
  Timer? _agoTick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _agoTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recent.isNotEmpty) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _agoTick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  List<Map<String, dynamic>> _inquiriesFrom(Map<String, dynamic> res) {
    if (res['data'] is List) return asMaps(res['data']);
    final data = asMap(res['data'] ?? res);
    for (final key in const [
      'inquiries',
      'recent_inquiries',
      'items',
      'records',
      'data',
    ]) {
      final rows = asMaps(data[key] ?? res[key]);
      if (rows.isNotEmpty) return rows;
    }
    return const [];
  }

  DateTime? _inquiryTime(Map<String, dynamic> row) {
    for (final key in const [
      'created_at',
      'created',
      'received_at',
      'created_at_iso',
    ]) {
      final raw = s(row[key]);
      if (raw.isEmpty) continue;
      final dt =
          DateTime.tryParse(raw) ??
          DateTime.tryParse(raw.replaceFirst(' ', 'T'));
      if (dt != null) return dt.isUtc ? dt.toLocal() : dt;
    }
    return null;
  }

  String _arrivedAgo(Map<String, dynamic> row, LocaleProvider l) {
    final dt = _inquiryTime(row);
    if (dt == null) {
      final human = s(row['created_human'] ?? row['time_ago']);
      return human;
    }
    var secs = DateTime.now().difference(dt).inSeconds;
    if (secs < 0) secs = 0;
    if (secs < 5) return l.t('sasa hivi', 'just now');
    if (secs < 60) {
      return secs == 1
          ? l.t('sekunde 1 iliyopita', '1 second ago')
          : l.t('$secs sekunde zilizopita', '$secs seconds ago');
    }
    final mins = secs ~/ 60;
    if (mins < 60) {
      return mins == 1
          ? l.t('dakika 1 iliyopita', '1 minute ago')
          : l.t('$mins dakika zilizopita', '$mins minutes ago');
    }
    final hours = mins ~/ 60;
    if (hours < 24) {
      return hours == 1
          ? l.t('saa 1 iliyopita', '1 hour ago')
          : l.t('$hours saa zilizopita', '$hours hours ago');
    }
    final days = hours ~/ 24;
    return days == 1
        ? l.t('siku 1 iliyopita', '1 day ago')
        : l.t('$days siku zilizopita', '$days days ago');
  }

  List<Map<String, dynamic>> _recentFrom(Map<String, dynamic> data) {
    for (final key in const [
      'recent_inquiries',
      'latest_inquiries',
      'inquiries',
      'recentInquiries',
    ]) {
      final rows = asMaps(data[key]);
      if (rows.isNotEmpty) return rows;
    }
    return const [];
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<SuperAdminApi>();
      final res = await api.dashboard();
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      var banners = asMaps(data['mobile_banners'] ?? data['my_mobile_banners']);
      if (banners.isEmpty) {
        try {
          final mine = await api.alertsMine();
          banners = asMaps(mine['data'] ?? mine['mobile_banners']);
        } catch (_) {}
      }
      var recent = _recentFrom(data);
      try {
        final inq = await api.inquiries(page: 1, perPage: 3);
        final fromList = _inquiriesFrom(inq);
        if (fromList.isNotEmpty) recent = fromList;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _data = data;
        if (recent.isNotEmpty || _recent.isEmpty) {
          _recent = recent.take(3).toList();
        }
        _mobileBanners = [
          for (final b in banners)
            if (b['has_mobile_banner'] != false &&
                s(b['mobile_banner_url']).isNotEmpty)
              b,
        ];
        _loading = false;
      });
      final stats = asMap(_data?['stats']);
      final sa = context.read<SuperAdminProvider>();
      final unread = asInt(stats['unread_inquiries']);
      if (unread != null) sa.setUnread(unread);
      final pending = asInt(stats['pending_registration_requests']);
      if (pending != null) sa.setPending(pending);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Widget _mobileBannerStrip(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 32;
    final height = width / 3;
    if (_loading && _mobileBanners.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Shimmer(
            child: SkeletonBox(
              width: double.infinity,
              height: height,
              radius: 16,
            ),
          ),
        ),
      );
    }
    if (_mobileBanners.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SizedBox(
        height: height,
        child: PageView.builder(
          itemCount: _mobileBanners.length,
          itemBuilder: (context, i) {
            final row = _mobileBanners[i];
            final schoolId = asInt(row['schoolID']);
            final userType = s(row['target_user_type']);
            return Padding(
              padding: EdgeInsets.only(
                right: _mobileBanners.length == 1 ? 0 : 8,
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    context.push(
                      Uri(
                        path: '/super-admin/system-alerts',
                        queryParameters: {
                          if (schoolId != null) 'schoolID': '$schoolId',
                          if (userType.isNotEmpty) 'user_type': userType,
                          if (asInt(row['id']) != null)
                            'alert_id': '${asInt(row['id'])}',
                        },
                      ).toString(),
                    );
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AppNetworkImage(
                      s(row['mobile_banner_url']),
                      width: double.infinity,
                      height: height,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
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
    final sa = context.watch<SuperAdminProvider>();
    final stats = asMap(_data?['stats']);
    final recent = _recent.take(3).toList();

    final subtitle = [
      if (auth.positionName.isNotEmpty) auth.positionName,
      if (auth.schoolName.isNotEmpty) auth.schoolName,
    ].join(' · ');

    final unread = asInt(stats['unread_inquiries']) ?? sa.unreadInquiries;

    final metrics = [
      (
        Icons.apartment_rounded,
        AppColors.primary,
        locale.t('Hai', 'Live'),
        '${stats['live_schools'] ?? 0}',
        null,
      ),
      (
        Icons.science_rounded,
        const Color(0xFF1565C0),
        locale.t('Demo', 'Demo'),
        '${stats['demo_schools'] ?? 0}',
        null,
      ),
      (
        Icons.mark_email_unread_rounded,
        const Color(0xFFC62828),
        locale.t('Maswali', 'Unread'),
        '$unread',
        '/super-admin/inquiries',
      ),
      (
        Icons.domain_add_rounded,
        const Color(0xFF2E7D32),
        locale.t('Maombi', 'Requests'),
        '${stats['pending_registration_requests'] ?? 0}',
        '/super-admin/school-requests',
      ),
    ];

    bool hasMod(String key) {
      if (auth.modules.isEmpty) return true;
      return auth.canOpenScreen(key) || auth.canOpenScreen('superadmin_$key');
    }

    final pendingRequests =
        asInt(stats['pending_registration_requests']) ?? sa.pendingRequests;
    final services = <(IconData, Color, String, String, int)>[
      (
        Icons.mail_rounded,
        const Color(0xFF1565C0),
        locale.t('Maswali', 'Inquiries'),
        '/super-admin/inquiries',
        unread,
      ),
      (
        Icons.domain_add_rounded,
        const Color(0xFF2E7D32),
        locale.t('Maombi', 'Requests'),
        '/super-admin/school-requests',
        pendingRequests,
      ),
      (
        Icons.history_rounded,
        const Color(0xFF455A64),
        locale.t('Kumbukumbu', 'Logs'),
        '/super-admin/logs',
        0,
      ),
      (
        Icons.lock_reset_rounded,
        const Color(0xFFEF6C00),
        locale.t('Nenosiri', 'Password'),
        '/super-admin/user-password',
        0,
      ),
      (
        Icons.edit_note_rounded,
        const Color(0xFF00897B),
        locale.t('Daftari langu', 'My Notebook'),
        '/notebook',
        0,
      ),
      if (hasMod('schools'))
        (
          Icons.apartment_rounded,
          const Color(0xFF283593),
          locale.t('Shule', 'Schools'),
          '/super-admin/schools',
          0,
        ),
      if (hasMod('system_alerts'))
        (
          Icons.campaign_rounded,
          const Color(0xFF7E57C2),
          locale.t('Arifa', 'Alerts'),
          '/super-admin/system-alerts',
          0,
        ),
      if (hasMod('support_tickets'))
        (
          Icons.support_agent_rounded,
          const Color(0xFF00897B),
          locale.t('Tiketi', 'Tickets'),
          '/super-admin/tickets',
          sa.openTickets,
        ),
      if (hasMod('sms_config'))
        (
          Icons.sms_rounded,
          const Color(0xFF5D4037),
          locale.t('SMS', 'SMS'),
          '/super-admin/sms-config',
          0,
        ),
      if (hasMod('ai_settings'))
        (
          Icons.auto_awesome_rounded,
          const Color(0xFF6A1B9A),
          locale.t('Mipangilio ya AI', 'AI Settings'),
          '/super-admin/ai-settings',
          0,
        ),
    ];

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: HomeProfileBar(
              unread: unread,
              subtitle: subtitle.isEmpty
                  ? locale.t('Msimamizi mkuu', 'Super Administrator')
                  : subtitle,
              photoUrl: auth.photo,
              onBellTap: widget.onOpenInquiries,
              onContextTap: widget.onOpenProfile,
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: palette.page,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  final auth = context.read<AuthProvider>();
                  final sa = context.read<SuperAdminProvider>();
                  await auth.refreshCapabilities();
                  if (!mounted) return;
                  await _load();
                  if (!mounted) return;
                  await sa.refreshUnread();
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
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
                    _mobileBannerStrip(context),
                    HomeQuickCard(
                      items: [
                        (
                          Icons.mail_outline_rounded,
                          locale.t('Maswali', 'Inquiries'),
                          widget.onOpenInquiries,
                        ),
                        (
                          Icons.domain_add_rounded,
                          locale.t('Maombi', 'Requests'),
                          () => context.push('/super-admin/school-requests'),
                        ),
                        (
                          Icons.person_outline_rounded,
                          locale.t('Wasifu', 'Profile'),
                          widget.onOpenProfile,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _title(context, locale.t('Muhtasari', 'Overview')),
                    const SizedBox(height: 12),
                    HomeTodayMetrics(items: metrics),
                    const SizedBox(height: 20),
                    _title(context, locale.t('Huduma', 'Services')),
                    const SizedBox(height: 12),
                    HomeServicesGrid(
                      cards: true,
                      items: [
                        for (final e in services) (e.$1, e.$2, e.$3, e.$4),
                      ],
                      badges: [for (final e in services) e.$5],
                    ),
                    const SizedBox(height: 20),
                    _title(
                      context,
                      locale.t('Maswali ya hivi karibuni', 'Recent inquiries'),
                    ),
                    const SizedBox(height: 12),
                    if (_error != null && _data == null)
                      AppEmptyState(
                        title: _error!,
                        actionLabel: locale.t('Jaribu tena', 'Try again'),
                        onAction: _load,
                      )
                    else if (!_loading && recent.isEmpty)
                      AppEmptyState(
                        title: locale.t(
                          'Hakuna maswali bado',
                          'No inquiries yet',
                        ),
                      )
                    else
                      for (final row in recent)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppListCard(
                            compact: true,
                            icon: row['is_read'] == true || row['read'] == true
                                ? Icons.mark_email_read_outlined
                                : Icons.mark_email_unread_rounded,
                            iconColor:
                                row['is_read'] == true || row['read'] == true
                                ? palette.muted
                                : AppColors.primary,
                            title: s(row['subject']).isEmpty
                                ? s(row['name'])
                                : s(row['subject']),
                            category: s(row['name']),
                            status:
                                row['is_read'] == true || row['read'] == true
                                ? locale.t('Imesomwa', 'Read')
                                : locale.t('Mpya', 'New'),
                            statusColor:
                                row['is_read'] == true || row['read'] == true
                                ? AppColors.success
                                : AppColors.primary,
                            statusIcon:
                                row['is_read'] == true || row['read'] == true
                                ? Icons.check_circle_rounded
                                : Icons.fiber_manual_record,
                            statusMeta: _arrivedAgo(row, locale),
                            onTap: () {
                              final id = asInt(row['id']);
                              if (id == null) return;
                              context.push('/super-admin/inquiries/$id');
                            },
                          ),
                        ),
                    if (_loading && _data == null)
                      const Shimmer(
                        child: Column(
                          children: [
                            SkeletonCard(),
                            SizedBox(height: 10),
                            SkeletonCard(),
                          ],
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
