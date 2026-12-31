import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../board/presentation/board_widgets.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/watchman_api.dart';
import 'signature_pad.dart';
import '../../profile/presentation/account_screen.dart';
import 'watchman_services_screen.dart';
import 'watchman_visitors_screen.dart';

const _green = Color(0xFF2E7D32);
const _orange = Color(0xFFEF6C00);
const _blue = Color(0xFF1565C0);

/// Watchman shell — same 5-slot nav as teacher:
/// Home | Services | Register(center) | Visitors | Profile
class WatchmanHomeScreen extends StatefulWidget {
  final int initialTab;
  const WatchmanHomeScreen({super.key, this.initialTab = 0});

  @override
  State<WatchmanHomeScreen> createState() => _WatchmanHomeScreenState();
}

class _WatchmanHomeScreenState extends State<WatchmanHomeScreen> {
  late int _index = widget.initialTab == 2 ? 0 : widget.initialTab.clamp(0, 4);
  final _homeKey = GlobalKey<_WatchmanHomeTabState>();
  final _visitorsKey = GlobalKey<WatchmanVisitorsScreenState>();

  @override
  void initState() {
    super.initState();
    if (widget.initialTab == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openRegister();
      });
    }
  }

  void _goHome() => setState(() => _index = 0);

  Future<void> _openRegister() async {
    final msg = await showVisitorRegisterSheet(context);
    if (!mounted) return;
    if (msg != null) {
      showAppToast(context, msg);
      await Future.wait([
        if (_homeKey.currentState != null) _homeKey.currentState!.reload(),
        if (_visitorsKey.currentState != null)
          _visitorsKey.currentState!.reload(),
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    void openVisitors() => setState(() => _index = 3);
    void openProfile() => setState(() => _index = 4);

    // Nav: 0 Home, 1 Services, 2 Register(center), 3 Visitors, 4 Profile
    // Stack skips the center action slot.
    final stackIndex = switch (_index) {
      1 => 1,
      3 => 2,
      4 => 3,
      _ => 0,
    };

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: stackIndex,
        children: [
          _WatchmanHomeTab(
            key: _homeKey,
            onRegister: _openRegister,
            onOpenVisitors: openVisitors,
            onOpenProfile: openProfile,
            onOpenServices: () => setState(() => _index = 1),
          ),
          WatchmanServicesScreen(
            embedded: true,
            onBack: _goHome,
            onRegister: _openRegister,
            onOpenVisitors: openVisitors,
            onOpenProfile: openProfile,
          ),
          WatchmanVisitorsScreen(
            key: _visitorsKey,
            embedded: true,
            onBack: _goHome,
            onRegister: _openRegister,
          ),
          AccountScreen(
            embedded: true,
            onBack: _goHome,
            title: l.t('Wasifu', 'Profile'),
          ),
        ],
      ),
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
        items: [
          NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
          NavSpec(Icons.apps_rounded, l.t('Huduma', 'Services')),
          NavSpec(
            Icons.person_add_alt_1_rounded,
            l.t('Sajili', 'Register'),
            center: true,
          ),
          NavSpec(Icons.badge_outlined, l.t('Wageni', 'Visitors')),
          NavSpec(Icons.person_outline_rounded, l.t('Wasifu', 'Profile')),
        ],
        index: _index,
        onTap: (i) {
          if (i == 2) {
            _openRegister();
            return;
          }
          setState(() => _index = i);
          if (i == 0) _homeKey.currentState?.reload();
          if (i == 3) _visitorsKey.currentState?.reload();
        },
      ),
    );
  }
}

class _WatchmanHomeTab extends StatefulWidget {
  final VoidCallback onRegister;
  final VoidCallback onOpenVisitors;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenServices;

  const _WatchmanHomeTab({
    super.key,
    required this.onRegister,
    required this.onOpenVisitors,
    required this.onOpenProfile,
    required this.onOpenServices,
  });

  @override
  State<_WatchmanHomeTab> createState() => _WatchmanHomeTabState();
}

class _WatchmanHomeTabState extends State<_WatchmanHomeTab> {
  Map<String, dynamic>? _hub;
  bool _loading = true;
  String? _error;

  Future<void> reload() => _load(soft: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _hub == null) setState(() => _loading = true);
    try {
      final hub = await context.read<WatchmanApi>().visitorsHub();
      if (!mounted) return;
      if (hub['success'] == false) {
        throw FormError(
          s(hub['message']).isEmpty ? s(hub['error']) : s(hub['message']),
        );
      }
      setState(() {
        _hub = asMap(hub['data'] ?? hub);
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

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final summary = asMap(_hub?['summary']);
    final date = s(_hub?['date']);
    final total = '${summary['total_today'] ?? 0}';
    final onSite = '${summary['on_site'] ?? 0}';
    final done = '${summary['completed'] ?? 0}';

    final metrics = [
      (Icons.groups_rounded, _blue, l.t('Jumla', 'Total'), total, null),
      (Icons.login_rounded, _orange, l.t('Ndani', 'On site'), onSite, null),
      (Icons.logout_rounded, _green, l.t('Wametoka', 'Done'), done, null),
    ];

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: HomeProfileBar(
              subtitle: l.t('Watchman', 'Watchman'),
              onBellTap: () => _load(soft: true),
              onContextTap: widget.onOpenProfile,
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
              child: _loading && _hub == null
                  ? const SkeletonList(
                      padding: EdgeInsets.fromLTRB(16, 18, 16, 110),
                    )
                  : _hub == null
                  ? AppEmptyState(
                      title: _error ??
                          l.t('Kuna tatizo', 'Something went wrong'),
                      actionLabel: l.t('Jaribu tena', 'Try again'),
                      onAction: _load,
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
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
                          const SystemAlertsStrip(),
                          HomeQuickCard(
                            items: [
                              (
                                Icons.person_add_alt_1_rounded,
                                l.t('Sajili', 'Register'),
                                widget.onRegister,
                              ),
                              (
                                Icons.badge_outlined,
                                l.t('Wageni', 'Visitors'),
                                widget.onOpenVisitors,
                              ),
                              (
                                Icons.apps_rounded,
                                l.t('Huduma', 'Services'),
                                widget.onOpenServices,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          HomeAdviceCard(
                            title: s(_hub?['title']).isEmpty
                                ? l.t('Usajili wa Wageni', 'Visitor register')
                                : s(_hub?['title']),
                            message: date.isEmpty
                                ? l.t(
                                    'Fungua orodha ya wageni wa leo.',
                                    "Open today's visitor list.",
                                  )
                                : l.t(
                                    'Wageni wa leo · $date',
                                    "Today's visitors · $date",
                                  ),
                            more: l.t('Angalia wageni', 'View visitors'),
                            icon: Icons.badge_rounded,
                            accent: AppColors.primary,
                            onTap: widget.onOpenVisitors,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            l.t('Muhtasari', 'Overview'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          HomeTodayMetrics(items: metrics),
                          const SizedBox(height: 20),
                          Text(
                            l.t('Vitendo', 'Actions'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _ActionTile(
                            icon: Icons.badge_outlined,
                            color: _blue,
                            title: l.t('Wageni leo', 'Visitors today'),
                            subtitle: l.t(
                              '$total wageni · $onSite ndani',
                              '$total guests · $onSite on site',
                            ),
                            onTap: widget.onOpenVisitors,
                          ),
                          const SizedBox(height: 8),
                          _ActionTile(
                            icon: Icons.person_add_alt_1_rounded,
                            color: AppColors.primary,
                            title: l.t('Sajili mgeni', 'Register visitor'),
                            subtitle: l.t(
                              'Ongeza mgeni mpya wa leo',
                              'Add a new guest for today',
                            ),
                            onTap: widget.onRegister,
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

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: palette.text,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Native bottom-sheet form — same pattern as permissions / board forms.
Future<String?> showVisitorRegisterSheet(BuildContext context) async {
  final api = context.read<WatchmanApi>();
  final l = context.read<LocaleProvider>();
  final name = TextEditingController();
  final contact = TextEditingController(text: '255');
  final occupation = TextEditingController();
  final reason = TextEditingController();
  final office = TextEditingController();
  final sigKey = GlobalKey<SignaturePadState>();
  String? historyLabel;
  var lastSearch = <Map<String, dynamic>>[];

  try {
    return await showFormSheet(
      context: context,
      title: l.t('Sajili mgeni', 'Register visitor'),
      submitLabel: l.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        AppSheetField(
          label: l.t('Tafuta mgeni wa awali', 'Find previous guest'),
          value: historyLabel,
          placeholder: l.t('Andika jina au simu…', 'Type name or phone…'),
          icon: Icons.person_search_rounded,
          onTap: () async {
            final p = await showAsyncSearchPickerSheet(
              context: ctx,
              title: l.t('Wageni wa awali', 'Previous guests'),
              searchHint: l.t('Jina au simu', 'Name or phone'),
              emptyHint: l.t(
                'Andika angalau herufi 2',
                'Type at least 2 characters',
              ),
              minChars: 2,
              onSearch: (q) async {
                final res = await api.searchVisitors(q);
                lastSearch = asMaps(res['data'] ?? res);
                return [
                  for (var i = 0; i < lastSearch.length; i++)
                    AppPickerOption(
                      id: '$i',
                      label: s(lastSearch[i]['name']),
                      subtitle: [
                        s(lastSearch[i]['contact']),
                        s(lastSearch[i]['occupation']),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      icon: Icons.person_outline_rounded,
                    ),
                ];
              },
            );
            if (p == null) return;
            final i = int.tryParse(p.id) ?? -1;
            if (i < 0 || i >= lastSearch.length) return;
            final match = lastSearch[i];
            set(() {
              name.text = s(match['name']);
              if (s(match['contact']).isNotEmpty) {
                contact.text = s(match['contact']);
              }
              if (s(match['occupation']).isNotEmpty) {
                occupation.text = s(match['occupation']);
              }
              if (s(match['officeVisited']).isNotEmpty) {
                office.text = s(match['officeVisited']);
              }
              historyLabel = s(match['name']);
            });
          },
        ),
        BoardTextField(
          label: '${l.t('Jina', 'Name')} *',
          controller: name,
          hint: l.t('Jina kamili', 'Full name'),
        ),
        BoardTextField(
          label: l.t('Mawasiliano', 'Contact'),
          controller: contact,
          keyboardType: TextInputType.phone,
        ),
        BoardTextField(
          label: l.t('Kazi', 'Occupation'),
          controller: occupation,
        ),
        BoardTextField(
          label: l.t('Sababu', 'Reason'),
          controller: reason,
        ),
        BoardTextField(
          label: l.t('Ofisi', 'Office visited'),
          controller: office,
        ),
        SignaturePad(key: sigKey),
      ],
      onSubmit: () async {
        final n = name.text.trim();
        if (n.isEmpty) {
          throw FormError(l.t('Jina linahitajika', 'Name is required'));
        }
        final sig = await sigKey.currentState?.toDataUrl();
        final res = await api.saveVisitors([
          {
            'name': n,
            'contact': contact.text.trim(),
            'occupation': occupation.text.trim(),
            'reason': reason.text.trim(),
            'office_visited': office.text.trim(),
            'signature': ?sig,
          },
        ]);
        return s(res['message']).isEmpty
            ? l.t('Wageni wamesajiliwa', 'Visitors recorded')
            : s(res['message']);
      },
    );
  } finally {
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      name.dispose();
      contact.dispose();
      occupation.dispose();
      reason.dispose();
      office.dispose();
    });
  }
}
