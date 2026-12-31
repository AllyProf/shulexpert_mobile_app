import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/language_picker_sheet.dart';
import '../../../core/widgets/password_fields.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_api.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/data/board_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../../parent/data/parent_provider.dart';
import '../../teacher/data/teacher_provider.dart';
import '../../teacher/presentation/teacher_kit.dart' show formatValue, humanize;
import '../data/watchman_api.dart';

/// Watchman profile — same layout language as teacher Wasifu.
class WatchmanProfileScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;

  const WatchmanProfileScreen({super.key, this.embedded = false, this.onBack});

  @override
  State<WatchmanProfileScreen> createState() => _WatchmanProfileScreenState();
}

class _WatchmanProfileScreenState extends State<WatchmanProfileScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final res = await context.read<WatchmanApi>().profile();
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Map<String, dynamic> get _watchman {
    final w = asMap(_data?['watchman']);
    if (w.isNotEmpty) return w;
    return asMap(_data);
  }

  Map<String, dynamic> get _school => asMap(_data?['school']);

  Map<String, dynamic> get _personal => {
    for (final k in const [
      'full_name',
      'first_name',
      'last_name',
      'phone_number',
      'email',
      'status',
    ])
      if (s(_watchman[k]).isNotEmpty) k: _watchman[k],
  };

  Map<String, dynamic> get _schoolInfo => {
    for (final k in const ['school_name', 'schoolID', 'name'])
      if (s(_school[k]).isNotEmpty) k: _school[k],
    if (s(_watchman['schoolID']).isNotEmpty && s(_school['schoolID']).isEmpty)
      'schoolID': _watchman['schoolID'],
  };

  Map<String, dynamic> get _account {
    final auth = context.read<AuthProvider>();
    return {
      if (auth.email.isNotEmpty) 'username': auth.email,
      if (s(_watchman['phone_number']).isNotEmpty)
        'phone_number': _watchman['phone_number'],
      if (s(_watchman['id']).isNotEmpty) 'watchmanID': _watchman['id'],
      'role': 'Watchman',
    };
  }

  Future<void> _changePassword() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<AuthApi>();
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final msg = await showFormSheet(
      context: context,
      title: l.t('Badilisha nenosiri', 'Change password'),
      submitLabel: l.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        ChangePasswordFields(current: current, next: next, confirm: confirm),
      ],
      onSubmit: () async {
        if (current.text.isEmpty || next.text.length < 6) {
          throw FormError(
            l.t(
              'Nenosiri jipya liwe na angalau herufi 6',
              'New password must be at least 6 characters',
            ),
          );
        }
        if (next.text != confirm.text) {
          throw FormError(
            l.t('Manenosiri hayafanani', 'Passwords do not match'),
          );
        }
        final res = await api.changePassword(
          currentPassword: current.text,
          password: next.text,
          confirmation: confirm.text,
        );
        final m = s(res['message']);
        return m.isEmpty
            ? l.t('Nenosiri limebadilishwa', 'Password changed')
            : m;
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      current.dispose();
      next.dispose();
      confirm.dispose();
    });
    if (msg != null && mounted) showAppToast(context, msg);
  }

  Future<void> _logout() async {
    if (!await confirmAction(
      context,
      sw: 'Ondoka kwenye akaunti?',
      en: 'Log out of your account?',
    )) {
      return;
    }
    if (!mounted) return;
    context.read<BoardProvider>().reset();
    context.read<TeacherProvider>().reset();
    context.read<ParentProvider>().reset();
    await context.read<AuthProvider>().logout();
    if (mounted) context.go('/login');
  }

  Widget _actionIcon({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoTable(Map<String, dynamic> data) {
    final palette = context.palette;
    final l = context.read<LocaleProvider>();
    final rows = [
      for (final e in data.entries)
        if (s(e.value).isNotEmpty && e.value is! Map && e.value is! List)
          (humanize(e.key), formatValue(e.value, l)),
    ];
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          l.t('Hakuna taarifa', 'No information'),
          style: TextStyle(color: palette.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 110),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(1.1), 1: FlexColumnWidth(1.6)},
        border: TableBorder(
          horizontalInside: BorderSide(color: palette.divider),
        ),
        children: [
          for (var i = 0; i < rows.length; i++)
            TableRow(
              decoration: BoxDecoration(
                color: i.isEven ? palette.chip : palette.card,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Text(
                    rows[i].$1,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      color: palette.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Text(
                    rows[i].$2,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final w = _watchman;
    final name = s(w['full_name']).isNotEmpty
        ? s(w['full_name'])
        : [
            s(w['first_name']),
            s(w['last_name']),
          ].where((e) => e.isNotEmpty).join(' ');
    final displayName = name.isNotEmpty ? name : auth.userName;
    final meta = [
      s(w['phone_number']).isNotEmpty ? s(w['phone_number']) : auth.email,
      s(w['status']),
      l.t('Watchman', 'Watchman'),
    ].where((e) => e.isNotEmpty).join(' · ');

    return AppScreenScaffold(
      title: l.t('Wasifu wangu', 'My profile'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: _loading
          ? const SkeletonList()
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  Container(
                    color: palette.card,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: AppColors.primary.withValues(
                                alpha: 0.12,
                              ),
                              child: Text(
                                displayName.isNotEmpty
                                    ? displayName[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName.isEmpty ? '—' : displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: palette.text,
                                    ),
                                  ),
                                  Text(
                                    meta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 11,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _actionIcon(
                              icon: Icons.lock_rounded,
                              label: l.t('Nenosiri', 'Password'),
                              onTap: _changePassword,
                            ),
                            _actionIcon(
                              icon: Icons.language_rounded,
                              label: l.t('Lugha', 'Language'),
                              onTap: () => showLanguagePickerSheet(context),
                            ),
                            _actionIcon(
                              icon: Icons.refresh_rounded,
                              label: l.t('Onyesha', 'Refresh'),
                              onTap: _load,
                            ),
                            _actionIcon(
                              icon: Icons.logout_rounded,
                              label: l.t('Toka', 'Logout'),
                              onTap: _logout,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Material(
                    color: palette.card,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: palette.muted,
                      indicatorColor: AppColors.primary,
                      labelStyle: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                      tabs: [
                        Tab(text: l.t('Binafsi', 'Personal')),
                        Tab(text: l.t('Shule', 'School')),
                        Tab(text: l.t('Akaunti', 'Account')),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _infoTable(_personal),
                        _infoTable(_schoolInfo),
                        _infoTable(_account),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
