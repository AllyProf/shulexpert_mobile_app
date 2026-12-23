import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/language_picker_sheet.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/password_fields.dart';
import '../../../core/widgets/school_logo_avatar.dart';
import '../../auth/data/auth_api.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/data/board_provider.dart';
import '../../teacher/data/teacher_provider.dart';
import '../../parent/data/parent_provider.dart';
import '../../transport/data/transport_tracker_service.dart';
import '../../auth/data/user_role.dart';
import '../../board/presentation/board_widgets.dart';
import '../../teacher/presentation/teacher_modules.dart'
    show TeacherProfileScreen;
import '../../watchman/presentation/watchman_profile_screen.dart';

/// Shared Account / Profile tab — My Profile chrome for every role.
/// Teachers get the full TANGE [TeacherProfileScreen].
class AccountScreen extends StatefulWidget {
  final bool embedded;
  final String? title;
  final VoidCallback? onBack;

  const AccountScreen({
    super.key,
    this.embedded = false,
    this.title,
    this.onBack,
  });

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  bool _appLock = false;
  bool _bioLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBio());
  }

  Future<void> _loadBio() async {
    final bio = BiometricAuthService.instance;
    final available = await bio.isAvailable();
    final enabled = await bio.isEnabled();
    final hasCreds = await bio.hasCredentials();
    await AppLockService.instance.init();
    if (!mounted) return;
    setState(() {
      _bioAvailable = available;
      _bioEnabled = enabled && hasCreds;
      _appLock = AppLockService.instance.isEnabled;
      _bioLoading = false;
    });
  }

  Future<void> _toggleBio(bool value) async {
    final locale = context.read<LocaleProvider>();
    final auth = context.read<AuthProvider>();
    final bio = BiometricAuthService.instance;
    try {
      if (value) {
        final available = await bio.isAvailable();
        if (!available) {
          if (!mounted) return;
          setState(() => _bioEnabled = false);
          showAppToast(
            context,
            locale.t(
              'Kifaa hakina alama ya kidole',
              'This device has no fingerprint sensor',
            ),
            error: true,
          );
          return;
        }
        var has = await bio.hasCredentials();
        if (!has) {
          final password = await _askPassword(locale);
          if (password == null || password.isEmpty) {
            if (mounted) setState(() => _bioEnabled = false);
            return;
          }
          final loginId = auth.email.trim().isNotEmpty
              ? auth.email.trim()
              : auth.userName.trim();
          if (loginId.isEmpty) {
            if (!mounted) return;
            setState(() => _bioEnabled = false);
            showAppToast(
              context,
              locale.t(
                'Haikuweza kuhifadhi akaunti ya kuingia',
                'Could not save login credentials',
              ),
              error: true,
            );
            return;
          }
          await bio.stashCredentials(email: loginId, password: password);
          has = true;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          if (!mounted) return;
        }
        final result = await bio.authenticateDetailed(
          reason: locale.t(
            'Thibitisha alama ya kidole',
            'Confirm your fingerprint',
          ),
        );
        if (!mounted) return;
        if (!result.ok) {
          setState(() => _bioEnabled = false);
          if (result.fail == BioAuthFail.cancelled) return;
          showAppToast(
            context,
            locale.t(
              'Imeshindwa kuthibitisha alama ya kidole. Jaribu tena',
              'Could not confirm fingerprint. Try again',
            ),
            error: true,
          );
          return;
        }
        await bio.setEnabled(true);
      } else {
        await bio.setEnabled(false);
        await AppLockService.instance.setEnabled(false);
        _appLock = false;
      }
      if (!mounted) return;
      setState(() => _bioEnabled = value);
      showAppToast(
        context,
        value
            ? locale.t('Alama ya kidole imewashwa', 'Fingerprint login enabled')
            : locale.t('Alama ya kidole imezimwa', 'Fingerprint login disabled'),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _bioEnabled = false);
      showAppToast(
        context,
        locale.t('Hitilafu ya alama ya kidole', 'Fingerprint setup failed'),
        error: true,
      );
    }
  }

  Future<String?> _askPassword(LocaleProvider locale) async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 16,
          ),
          child: Material(
            color: ctx.palette.sheet,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ctx.palette.divider,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    locale.t('Weka nenosiri', 'Enter password'),
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: locale.t('Nenosiri', 'Password'),
                    ),
                    onSubmitted: (v) => Navigator.pop(ctx, v),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      child: Text(
                        locale.t('Endelea', 'Continue'),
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
        );
      },
    );
    controller.dispose();
    return result;
  }

  Future<void> _toggleAppLock(bool value) async {
    final locale = context.read<LocaleProvider>();
    if (value && !_bioEnabled) {
      showAppToast(
        context,
        locale.t(
          'Washa alama ya kidole kwanza',
          'Enable fingerprint login first',
        ),
        error: true,
      );
      return;
    }
    await AppLockService.instance.setEnabled(value);
    if (!mounted) return;
    setState(() => _appLock = value);
  }

  Future<void> _changePassword() {
    final locale = context.read<LocaleProvider>();
    final api = context.read<AuthApi>();
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    return showFormSheet(
      context: context,
      title: locale.t('Badilisha nenosiri', 'Change password'),
      submitLabel: locale.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        ChangePasswordFields(current: current, next: next, confirm: confirm),
      ],
      onSubmit: () async {
        if (current.text.isEmpty || next.text.length < 6) {
          throw FormError(
            locale.t(
              'Nenosiri jipya liwe na angalau herufi 6',
              'New password must be at least 6 characters',
            ),
          );
        }
        if (next.text != confirm.text) {
          throw FormError(
            locale.t('Manenosiri hayafanani', 'Passwords do not match'),
          );
        }
        final res = await api.changePassword(
          currentPassword: current.text,
          password: next.text,
          confirmation: confirm.text,
        );
        await BiometricAuthService.instance.clear();
        await AppLockService.instance.setEnabled(false);
        final msg = res['message']?.toString() ?? '';
        return msg.isEmpty
            ? locale.t('Nenosiri limebadilishwa', 'Password changed')
            : msg;
      },
    ).then((msg) {
      if (msg != null && context.mounted) showAppToast(context, msg);
    });
  }

  Future<void> _logout() async {
    context.read<BoardProvider>().reset();
    context.read<TeacherProvider>().reset();
    context.read<ParentProvider>().reset();
    context.read<TransportTrackerService>().stop();
    await context.read<AuthProvider>().logout();
    if (mounted) context.go('/login');
  }

  void _openProfileDetails() {
    final auth = context.read<AuthProvider>();
    if (auth.isWatchman) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const WatchmanProfileScreen(),
        ),
      );
      return;
    }
    if (auth.role == UserRole.parent) {
      context.push('/parent-permissions');
      return;
    }
    showAppToast(
      context,
      context.read<LocaleProvider>().t(
        'Taarifa za wasifu',
        'Profile details',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    // Academic / teacher: use the real My Profile (TANGE) screen + bottom nav.
    if (auth.isTeacher) {
      return TeacherProfileScreen(
        embedded: widget.embedded,
        onBack: widget.onBack,
      );
    }

    final locale = context.watch<LocaleProvider>();
    final themeMode = context.watch<ThemeModeProvider>();
    final palette = context.palette;
    final photo = (auth.photo ?? '').trim();
    final roleLabel = locale.t(auth.role.labelSw(), auth.role.labelEn());
    final title = widget.title ??
        (auth.isWatchman ||
                auth.isHostel ||
                auth.isTransport ||
                auth.isStaff
            ? locale.t('Wasifu wangu', 'My profile')
            : locale.t('Wasifu wangu', 'My profile'));

    final personalRows = <(String, String)>[
      if (auth.userName.trim().isNotEmpty)
        (locale.t('Jina', 'Name'), auth.userName),
      if (auth.email.trim().isNotEmpty)
        (locale.t('Barua pepe', 'Email'), auth.email),
      if (auth.schoolName.trim().isNotEmpty)
        (locale.t('Shule', 'School'), auth.schoolName),
      (locale.t('Wadhifa', 'Role'), roleLabel),
      if (auth.role == UserRole.parent && auth.children.isNotEmpty)
        (
          locale.t('Watoto', 'Children'),
          '${auth.children.length}',
        ),
      if (auth.contextLabel.trim().isNotEmpty)
        (locale.t('Muktadha', 'Context'), auth.contextLabel),
    ];

    return AppScreenScaffold(
      title: title,
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: DefaultTabController(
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
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            SchoolLogoAvatar(
                              logoUrl: photo.isEmpty ? null : photo,
                              size: 56,
                              background: AppColors.primary.withValues(
                                alpha: 0.12,
                              ),
                              fallback: Icon(
                                Icons.person_rounded,
                                color: AppColors.primary,
                                size: 28,
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3897F0),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.userName.isEmpty ? '—' : auth.userName,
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
                              [
                                if (auth.email.trim().isNotEmpty) auth.email,
                                roleLabel,
                                if (auth.schoolName.trim().isNotEmpty)
                                  auth.schoolName,
                              ].join(' · '),
                              maxLines: 2,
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
                      if (auth.role == UserRole.parent ||
                          auth.isHostel ||
                          auth.isStaff)
                        _actionIcon(
                          icon: Icons.fingerprint_rounded,
                          label: locale.t(
                            'Ingia kwa kidole',
                            'Fingerprint login',
                          ),
                          active: _bioEnabled,
                          onTap: _bioLoading
                              ? () {}
                              : () => _toggleBio(!_bioEnabled),
                        )
                      else
                        _actionIcon(
                          icon: Icons.edit_rounded,
                          label: locale.t('Hariri', 'Edit'),
                          onTap: _openProfileDetails,
                        ),
                      if (auth.role == UserRole.parent)
                        _actionIcon(
                          icon: Icons.payments_rounded,
                          label: locale.t('Malipo', 'Pay'),
                          onTap: () => context.push('/parent-payments'),
                        ),
                      _actionIcon(
                        icon: Icons.lock_rounded,
                        label: locale.t('Nenosiri', 'Password'),
                        onTap: _changePassword,
                      ),
                      _actionIcon(
                        icon: Icons.language_rounded,
                        label: locale.t('Lugha', 'Language'),
                        onTap: () => showLanguagePickerSheet(context),
                      ),
                      _actionIcon(
                        icon: Icons.logout_rounded,
                        label: locale.t('Toka', 'Logout'),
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
                  Tab(text: locale.t('Binafsi', 'Personal')),
                  Tab(text: locale.t('Mipangilio', 'Settings')),
                  Tab(text: locale.t('Usalama', 'Security')),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _infoTable(personalRows),
                  _settingsTab(locale, themeMode, palette),
                  _securityTab(locale, palette),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionIcon({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) {
    final color = active ? const Color(0xFF2E7D32) : AppColors.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: active ? color : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoTable(List<(String, String)> rows) {
    final locale = context.read<LocaleProvider>();
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          locale.t('Hakuna taarifa', 'No information'),
          style: TextStyle(color: context.palette.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.1),
          1: FlexColumnWidth(1.6),
        },
        border: TableBorder(
          horizontalInside: BorderSide(
            color: context.palette.border.withValues(alpha: 0.9),
          ),
        ),
        children: [
          for (var i = 0; i < rows.length; i++)
            TableRow(
              decoration: BoxDecoration(
                color: i.isEven
                    ? context.palette.chip
                    : context.palette.card,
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
                      color: context.palette.muted,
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
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _settingsTab(
    LocaleProvider locale,
    ThemeModeProvider themeMode,
    AppPalette palette,
  ) {
    final appearance = themeMode.followsSystem
        ? locale.t('Fuata kifaa', 'Follow device')
        : themeMode.isDarkOf(context)
            ? locale.t('Giza', 'Dark')
            : locale.t('Nyeupe', 'Light');
    final rows = <(String, String, VoidCallback)>[
      (
        locale.t('Lugha', 'Language'),
        locale.isSwahili ? 'Kiswahili' : 'English',
        () => showLanguagePickerSheet(context),
      ),
      (
        locale.t('Muonekano', 'Appearance'),
        appearance,
        () async {
          final picked = await showAppPickerSheet(
            context: context,
            title: locale.t('Muonekano', 'Appearance'),
            options: [
              AppPickerOption(
                id: 'light',
                label: locale.t('Nyeupe', 'Light'),
              ),
              AppPickerOption(
                id: 'dark',
                label: locale.t('Giza', 'Dark'),
              ),
              AppPickerOption(
                id: 'system',
                label: locale.t('Fuata kifaa', 'Follow device'),
              ),
            ],
          );
          if (picked == null || !mounted) return;
          await themeMode.setMode(switch (picked.id) {
            'dark' => ThemeMode.dark,
            'system' => ThemeMode.system,
            _ => ThemeMode.light,
          });
        },
      ),
      (
        locale.t('Kuhusu', 'About'),
        'ShuleXpert',
        () => context.push('/about'),
      ),
    ];

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 0),
      itemBuilder: (context, i) {
        final row = rows[i];
        return Material(
          color: i.isEven ? palette.chip : palette.card,
          child: ListTile(
            dense: true,
            title: Text(
              row.$1,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11,
                color: palette.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  row.$2,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.edit_outlined, size: 16, color: palette.muted),
              ],
            ),
            onTap: row.$3,
          ),
        );
      },
    );
  }

  Widget _securityTab(LocaleProvider locale, AppPalette palette) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Material(
          color: palette.chip,
          child: ListTile(
            dense: true,
            title: Text(
              locale.t('Badilisha nenosiri', 'Change password'),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
            trailing: Icon(Icons.edit_outlined, size: 16, color: palette.muted),
            onTap: _changePassword,
          ),
        ),
        if (!_bioLoading)
          Material(
            color: palette.card,
            child: SwitchListTile(
              dense: true,
              value: _bioEnabled,
              onChanged: _bioAvailable
                  ? _toggleBio
                  : (_) {
                      showAppToast(
                        context,
                        locale.t(
                          'Kifaa hakina alama ya kidole',
                          'This device has no fingerprint sensor',
                        ),
                        error: true,
                      );
                    },
              title: Text(
                locale.t(
                  'Ingia kwa alama ya kidole',
                  'Fingerprint login',
                ),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
              activeThumbColor: AppColors.primary,
            ),
          ),
        if (!_bioLoading && _bioAvailable && _bioEnabled)
          Material(
            color: palette.chip,
            child: SwitchListTile(
              dense: true,
              value: _appLock,
              onChanged: _toggleAppLock,
              title: Text(
                locale.t(
                  'Funga programu baada ya muda',
                  'Lock app when idle',
                ),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
              activeThumbColor: AppColors.primary,
            ),
          ),
      ],
    );
  }
}
