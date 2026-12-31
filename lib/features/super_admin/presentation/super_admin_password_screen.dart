import 'package:flutter/material.dart';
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

class SuperAdminPasswordScreen extends StatefulWidget {
  const SuperAdminPasswordScreen({super.key});

  @override
  State<SuperAdminPasswordScreen> createState() =>
      _SuperAdminPasswordScreenState();
}

class _SuperAdminPasswordScreenState extends State<SuperAdminPasswordScreen> {
  List<Map<String, dynamic>> _schools = [];
  List<String> _types = const [
    'All',
    'Admin',
    'Teacher',
    'Staff',
    'Watchman',
    'parent',
  ];
  int? _schoolId;
  String _schoolLabel = '';
  String _userType = 'Teacher';
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  bool _loadingUsers = false;
  String? _error;
  String? _sending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<SuperAdminApi>().userPasswordBootstrap();
      if (!mounted) return;
      final data = extractSaData(res);
      _schools = asMaps(
        data['schools'] ?? data['items'] ?? res['schools'],
      );
      final types = data['user_types'] ?? data['types'] ?? res['user_types'];
      if (types is List && types.isNotEmpty) {
        _types = [for (final t in types) '$t'];
      }
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickSchool() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Shule', 'School'),
      options: [
        for (final s in _schools)
          AppPickerOption(
            id: '${asInt(s['schoolID'] ?? s['id']) ?? ''}',
            label: sName(s),
          ),
      ],
    );
    if (picked == null) return;
    setState(() {
      _schoolId = int.tryParse(picked.id);
      _schoolLabel = picked.label;
    });
    await _loadUsers();
  }

  String sName(Map<String, dynamic> s) =>
      this.s(s['school_name'] ?? s['name'] ?? s['label']);

  String s(dynamic v) => v == null ? '' : '$v'.trim();

  Future<void> _pickType() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Aina', 'User type'),
      options: [
        for (final t in _types) AppPickerOption(id: t, label: t),
      ],
    );
    if (picked == null) return;
    setState(() => _userType = picked.id);
    if (_schoolId != null) await _loadUsers();
  }

  Future<void> _loadUsers() async {
    final id = _schoolId;
    if (id == null) return;
    setState(() => _loadingUsers = true);
    try {
      final res = await context.read<SuperAdminApi>().userPasswordUsers(
            schoolId: id,
            userType: _userType,
          );
      if (!mounted) return;
      setState(() {
        _users = extractSaList(res);
        _loadingUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingUsers = false);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _send(Map<String, dynamic> user) async {
    final id = _schoolId;
    if (id == null) return;
    final username = s(user['username'] ?? user['name'] ?? user['login']);
    final phone = s(user['phone'] ?? user['phone_number']);
    if (username.isEmpty || phone.isEmpty) {
      showAppToast(
        context,
        context.read<LocaleProvider>().t(
              'Jina la kuingia au simu haipo',
              'Username or phone is missing',
            ),
        error: true,
      );
      return;
    }
    final l = context.read<LocaleProvider>();
    final ok = await showAppConfirm(
      context,
      title: l.t('Tuma SMS?', 'Send SMS?'),
      message: l.t(
        'Nenosiri litawekwa upya na kutumwa kwa $phone kwa $username.',
        'The password will be reset and sent to $phone for $username.',
      ),
      confirmLabel: l.t('Tuma', 'Send'),
    );
    if (!ok || !mounted) return;
    setState(() => _sending = username);
    try {
      final res = await context.read<SuperAdminApi>().sendUserPasswordSms(
            schoolId: id,
            userType: s(user['user_type']).isEmpty
                ? _userType
                : s(user['user_type']),
            username: username,
            phone: phone,
            message: SuperAdminApi.defaultPasswordSms,
          );
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? context.read<LocaleProvider>().t('SMS imetumwa', 'SMS sent')
            : s(res['message']),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _bootstrap,
      );
    } else {
      body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              children: [
                AppSheetField(
                  label: l.t('Shule', 'School'),
                  value: _schoolLabel.isEmpty ? null : _schoolLabel,
                  placeholder: l.t('Chagua shule', 'Choose school'),
                  onTap: _pickSchool,
                ),
                const SizedBox(height: 10),
                AppSheetField(
                  label: l.t('Aina ya mtumiaji', 'User type'),
                  value: _userType,
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: _pickType,
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingUsers
                ? const SkeletonList()
                : RefreshIndicator(
                    onRefresh: _schoolId == null ? _bootstrap : _loadUsers,
                    child: _users.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height: MediaQuery.sizeOf(context).height * 0.18,
                              ),
                              AppEmptyState(
                                title: _schoolId == null
                                    ? l.t('Chagua shule', 'Choose a school')
                                    : l.t('Hakuna watumiaji', 'No users'),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                            itemCount: _users.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final u = _users[i];
                              final username = s(
                                u['username'] ?? u['name'] ?? u['login'],
                              );
                              final sending = _sending == username;
                              return AppListCard(
                                compact: true,
                                icon: Icons.person_rounded,
                                iconColor: AppColors.primary,
                                title: s(u['full_name']).isEmpty
                                    ? username
                                    : s(u['full_name']),
                                category: username,
                                line2: s(u['phone'] ?? u['phone_number']),
                                trailing: sending
                                    ? l.t('Inatuma…', 'Sending…')
                                    : l.t('Tuma SMS', 'Send SMS'),
                                onTap: sending ? null : () => _send(u),
                              );
                            },
                          ),
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Nenosiri la mtumiaji', 'User password'),
      subtitle: l.t('Tuma taarifa za kuingia', 'Send login credentials'),
      body: ColoredBox(color: palette.page, child: body),
    );
  }
}
