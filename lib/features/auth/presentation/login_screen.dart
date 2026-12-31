import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_form_fields.dart';
import '../../../core/widgets/language_picker_sheet.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../splash/presentation/splash_screen.dart';
import '../data/auth_provider.dart';
import '../data/saved_account.dart';
import '../../../core/widgets/school_logo_avatar.dart';
import '../../../core/widgets/app_loading.dart';
import 'forgot_password_flow.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _preferChangePassword = false;
  SavedAccount? _savedAccount;
  bool _loadingSaved = true;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  bool _fingerprintPrompted = false;
  VoidCallback? _splashBioWait;

  static const _supportPhone = '+255749719998';
  static const _supportPhoneDisplay = '+255 749 719 998';
  static const _emcaUrl = 'https://www.emca.tech';

  bool get _isQuickLogin => _savedAccount != null;

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(_onFocusChanged);
    _passwordFocus.addListener(_onFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepareLoginScreen());
  }

  Future<void> _prepareLoginScreen() async {
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) {
      await auth.logout();
    }
    if (!mounted) return;
    await _loadSavedAccount();
  }

  Future<void> _loadSavedAccount() async {
    final bio = BiometricAuthService.instance;
    final results = await Future.wait([
      context.read<AuthProvider>().loadSavedAccount(),
      bio.isAvailable(),
      bio.isEnabled(),
      bio.hasCredentials(),
    ]);
    final saved = results[0] as SavedAccount?;
    final available = results[1] as bool;
    final enabled = results[2] as bool;
    final hasCreds = results[3] as bool;
    if (!mounted) return;
    setState(() {
      _savedAccount = saved;
      _loadingSaved = false;
      _biometricAvailable = available;
      _biometricEnabled = enabled && hasCreds;
      if (saved != null) {
        _emailController.text = saved.email;
      }
    });
    if (available && enabled && hasCreds && saved != null) {
      _splashBioWait = () {
        if (!mounted || _fingerprintPrompted) return;
        if (SplashStatus.instance.active) return;
        _fingerprintPrompted = true;
        final wait = _splashBioWait;
        if (wait != null) SplashStatus.instance.removeListener(wait);
        _splashBioWait = null;
        _loginWithBiometric();
      };
      SplashStatus.instance.addListener(_splashBioWait!);
      _splashBioWait!();
    }
  }

  Future<void> _switchAccount() async {
    await context.read<AuthProvider>().clearSavedAccount();
    await BiometricAuthService.instance.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('fingerprint_prompt_shown');
    await prefs.remove('fingerprint_prompt_declined');
    if (!mounted) return;
    setState(() {
      _savedAccount = null;
      _biometricEnabled = false;
      _emailController.clear();
      _passwordController.clear();
    });
    _emailFocus.requestFocus();
  }

  void _onFocusChanged() => setState(() {});

  @override
  void dispose() {
    final wait = _splashBioWait;
    if (wait != null) SplashStatus.instance.removeListener(wait);
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  String get _deviceName {
    if (kIsWeb) return 'web_${DateTime.now().millisecondsSinceEpoch}';
    return '${Platform.operatingSystem}_${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> _loginWithBiometric() async {
    final locale = context.read<LocaleProvider>();
    final auth = context.read<AuthProvider>();
    final bio = BiometricAuthService.instance;

    final ok = await bio.authenticate(
      reason: locale.t('Ingia kwa alama ya kidole', 'Sign in with fingerprint'),
    );
    if (!ok || !mounted) return;

    final creds = await bio.loadCredentials();
    if (!mounted) return;
    if (creds == null) {
      showAppToast(
        context,
        locale.t('Weka nenosiri kwanza', 'Sign in with password first'),
        error: true,
      );
      return;
    }

    final success = await auth.login(creds.email, creds.password, _deviceName);
    if (success && mounted) {
      context.go('/home');
      return;
    }
    if (!success && mounted) await _showLoginError(auth);
  }

  /// Short toast for a wrong password or no network. When the account itself
  /// may not use the app, a dialog says why and offers help.
  Future<void> _showLoginError(AuthProvider auth) async {
    final l = context.read<LocaleProvider>();
    final problem = auth.loginProblem;
    if (problem == null || !problem.isAccessDenied) {
      final msg = (auth.errorMessage ?? '').trim();
      showAppToast(
        context,
        msg.isEmpty ? l.t('Imeshindwa kuingia', 'Could not sign in') : msg,
        error: true,
      );
      return;
    }
    final callSupport = await showCupertinoDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(problem.title),
        content: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(problem.message),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('Piga msaada', 'Call support')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('Sawa', 'OK')),
          ),
        ],
      ),
    );
    if (callSupport == true && mounted) await _callSupport();
  }

  /// First-login iOS-style prompt — shown until the user enables or declines.
  Future<void> _offerFingerprintEnable(
    BiometricAuthService bio, {
    required String email,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('fingerprint_prompt_declined') == true) return;
    if (!mounted) return;

    final l = context.read<LocaleProvider>();
    final enable = await showCupertinoDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(
          l.t(
            '"ShuleXpert" Inataka Kutumia Alama ya Kidole',
            '"ShuleXpert" Would Like to Use Fingerprint',
          ),
        ),
        content: Text(
          l.t(
            'Ikiwa ungependa kuingia haraka bila nenosiri, ruhusu alama ya kidole.',
            'If you would like to sign in faster without your password, please allow fingerprint.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('Usiruhusu', "Don't Allow")),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('Sawa', 'OK')),
          ),
        ],
      ),
    );

    if (enable == true) {
      await bio.saveCredentials(email: email, password: password);
      return;
    }
    if (enable == false) {
      await prefs.setBool('fingerprint_prompt_declined', true);
    }
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final preferChange = _preferChangePassword;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    auth.setHoldLoginRoute(true);
    final success = await auth.login(
      email,
      password,
      _deviceName,
      preferChangePassword: preferChange,
    );

    if (success) {
      _preferChangePassword = false;
      final bio = BiometricAuthService.instance;
      final available = await bio.isAvailable();
      final alreadyOn = await bio.isEnabled();
      await bio.stashCredentials(email: email, password: password);

      if (alreadyOn) {
        await bio.saveCredentials(email: email, password: password);
      } else if (available) {
        await _offerFingerprintEnable(bio, email: email, password: password);
      }

      auth.releaseLoginRoute();
      if (!mounted) return;
      context.go(
        auth.needsPasswordChange ? '/force-password' : auth.landingRoute,
      );
      return;
    }

    auth.releaseLoginRoute();

    if (mounted) await _showLoginError(auth);
  }

  Future<void> _forgotPassword(LocaleProvider locale) async {
    final result = await context.push<ForgotPasswordResult>('/forgot-password');
    if (!mounted || result == null) return;

    setState(() {
      _emailController.text = result.username;
      _passwordController.clear();
      _preferChangePassword = false;
    });

    showAppToast(
      context,
      result.message.isEmpty
          ? locale.t(
              'Nenosiri limesasishwa. Ingia kwa nenosiri jipya.',
              'Password updated. Sign in with your new password.',
            )
          : result.message,
      duration: const Duration(seconds: 5),
    );
    _passwordFocus.requestFocus();
  }

  InputDecoration _loginFieldDecoration(
    BuildContext context, {
    String? hint,
    Widget? suffix,
  }) {
    final palette = context.palette;
    return appFieldDecoration(hint: hint, suffix: suffix).copyWith(
      filled: true,
      fillColor: palette.card,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
      ),
    );
  }

  Future<void> _callSupport() async {
    final locale = context.read<LocaleProvider>();
    final uri = Uri(scheme: 'tel', path: _supportPhone);
    final ok = await launchUrl(uri);
    if (!ok && mounted) {
      showAppToast(
        context,
        locale.t(
          'Imeshindwa kufungua simu. Piga $_supportPhoneDisplay',
          'Could not open dialer. Call $_supportPhoneDisplay',
        ),
        error: true,
      );
    }
  }

  Future<void> _openEmcaSite() async {
    final uri = Uri.parse(_emcaUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final locale = context.watch<LocaleProvider>();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: AppColors.primary,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Column(
            children: [
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => showLanguagePickerSheet(context),
                            child: Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    locale.isSwahili ? '🇹🇿' : '🇬🇧',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    locale.isSwahili ? 'Swahili' : 'English',
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: locale.t('Msaada', 'Support'),
                            onPressed: _callSupport,
                            icon: const Icon(
                              Icons.headset_mic_outlined,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isQuickLogin
                                  ? locale.t('Karibu tena', 'Welcome back')
                                  : locale.t(
                                      'Shule yako kwenye simu',
                                      'Your school in your pocket',
                                    ),
                              maxLines: 2,
                              softWrap: true,
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                fontStyle: FontStyle.italic,
                                color: Colors.white,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: context.palette.page,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: _loadingSaved
                      ? const Center(
                          child: AppSpinner(color: AppColors.primary),
                        )
                      : _buildForm(auth, locale, bottomInset),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildForm(
    AuthProvider auth,
    LocaleProvider locale,
    double bottomInset,
  ) {
    final showFingerprint =
        _isQuickLogin && _biometricAvailable && _biometricEnabled;

    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final palette = context.palette;
    final fieldStyle = TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: palette.text,
    );

    final keyboardOpen = bottomInset > 0;
    return SingleChildScrollView(
      physics: keyboardOpen
          ? const ClampingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(24, 18, 24, 16 + bottomSafe),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                  if (_isQuickLogin) _QuickLoginHeader(account: _savedAccount!),
                  const SizedBox(height: 8),
                  if (!_isQuickLogin) ...[
                    AppFieldLabel(locale.t('Jina la mtumiaji', 'Username')),
                    TextFormField(
                      controller: _emailController,
                      focusNode: _emailFocus,
                      autofocus: false,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                  style: fieldStyle,
                  decoration: _loginFieldDecoration(
                    context,
                    hint: locale.t(
                      'Namba ya simu au jina la mtumiaji',
                      'Phone number or username',
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return locale.t(
                        'Jina la mtumiaji linahitajika',
                        'Username is required',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
              ],
              AppFieldLabel(locale.t('Nenosiri', 'Password')),
              TextFormField(
                controller: _passwordController,
                focusNode: _passwordFocus,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _login(),
                style: fieldStyle,
                decoration: _loginFieldDecoration(
                  context,
                  hint: locale.t('Weka nenosiri', 'Enter password'),
                  suffix: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                      color: palette.muted,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return locale.t(
                      'Nenosiri linahitajika',
                      'Password is required',
                    );
                  }
                  return null;
                },
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: auth.isLoading ? null : _login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              locale.t('Ingia', 'Login'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (showFingerprint) ...[
                    const SizedBox(width: 12),
                    Tooltip(
                      message: locale.t(
                        'Ingia kwa alama ya kidole',
                        'Sign in with fingerprint',
                      ),
                      child: Material(
                        color: palette.card,
                        clipBehavior: Clip.antiAlias,
                        shape: CircleBorder(
                          side: BorderSide(
                            color: AppColors.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: auth.isLoading ? null : _loginWithBiometric,
                          child: const SizedBox(
                            width: 52,
                            height: 52,
                            child: Icon(
                              Icons.fingerprint_rounded,
                              color: AppColors.primary,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (_isQuickLogin)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => _forgotPassword(locale),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        locale.t('Umesahau nenosiri?', 'Forgot password?'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    Flexible(
                      child: _TextLink(
                        lead: locale.t('Si wewe?', 'Not you?'),
                        action: locale.t('Badilisha', 'Switch account'),
                        onTap: _switchAccount,
                      ),
                    ),
                  ],
                )
              else
                Center(
                  child: TextButton(
                    onPressed: () => _forgotPassword(locale),
                    child: Text(
                      locale.t('Umesahau nenosiri?', 'Forgot password?'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              Center(
                child: InkWell(
                  onTap: _openEmcaSite,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          color: palette.muted,
                          fontWeight: FontWeight.w500,
                        ),
                        children: const [
                          TextSpan(text: 'Powered by EmCa Tech · '),
                          TextSpan(
                            text: 'www.emca.tech',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}

class _TextLink extends StatelessWidget {
  final String lead;
  final String action;
  final VoidCallback onTap;

  const _TextLink({
    required this.lead,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Text.rich(
          TextSpan(
            text: '$lead ',
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13,
              color: palette.muted,
            ),
            children: [
              TextSpan(
                text: action,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickLoginHeader extends StatelessWidget {
  final SavedAccount account;

  const _QuickLoginHeader({required this.account});

  String get _initials {
    final parts = account.name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) {
      return account.email.isNotEmpty ? account.email[0].toUpperCase() : '?';
    }
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final photo = account.photoUrl.trim();
    return Column(
      children: [
        // Same avatar treatment as home: white circle + profile photo.
        SchoolLogoAvatar(
          logoUrl: photo.isEmpty ? null : photo,
          size: 62,
          background: Colors.white,
          borderColor: palette.border,
          alignment: Alignment.topCenter,
          fallback: Text(
            _initials,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          account.name.isNotEmpty ? account.name : account.email,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: palette.text,
          ),
        ),
        if (account.schoolName.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            account.schoolName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13,
              color: palette.muted,
            ),
          ),
        ],
      ],
    );
  }
}
