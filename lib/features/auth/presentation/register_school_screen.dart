import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_email_field.dart';
import '../../../core/widgets/app_form_fields.dart';
import '../../../core/widgets/country_dial_codes.dart';
import '../../../core/widgets/professional_loading_overlay.dart';
import '../../../core/widgets/searchable_picker_sheet.dart';
import '../../../core/widgets/app_loading.dart';
import '../data/register_form_options.dart';
import '../data/register_provider.dart';

class RegisterSchoolScreen extends StatefulWidget {
  const RegisterSchoolScreen({super.key});

  @override
  State<RegisterSchoolScreen> createState() => _RegisterSchoolScreenState();
}

class _RegisterSchoolScreenState extends State<RegisterSchoolScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _codeController = TextEditingController();

  DialCountry _country = kDefaultDialCountry;
  String? _region;
  String? _district;
  String? _schoolType;
  int _step = 0;
  bool _otpSheetOpen = false;
  bool _registered = false;

  static const _supportPhone = '+255749719998';
  static const _supportPhoneDisplay = '+255 749 719 998';
  static const _emcaUrl = 'https://www.emca.tech';

  String get _fullPhone {
    var national = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    if (national.startsWith('0')) national = national.substring(1);
    if (national.startsWith(_country.dialCode)) return national;
    return '${_country.dialCode}$national';
  }

  Future<void> _openEmcaSite() async {
    final uri = Uri.parse(_emcaUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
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

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_onCodeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RegisterProvider>().loadOptions();
    });
  }

  void _onCodeChanged() {
    if (_codeController.text.length == 6) {
      _submit();
    }
  }

  @override
  void dispose() {
    _codeController.removeListener(_onCodeChanged);
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_formKey.currentState!.validate()) return;
    if (_region == null || _district == null || _schoolType == null) {
      showAppToast(
        context,
        context.read<LocaleProvider>().t(
          'Jaza sehemu zote',
          'Fill in all fields',
        ),
        error: true,
      );
      return;
    }

    final reg = context.read<RegisterProvider>();
    FocusScope.of(context).unfocus();
    _codeController.clear();
    final ok = await reg.sendCode(
      name: _nameController.text,
      phone: _fullPhone,
      email: _emailController.text,
      region: _region!,
      district: _district!,
      address: _addressController.text,
      schoolType: _schoolType!,
    );
    if (!mounted) return;
    if (ok) {
      setState(() => _step = 1);
      _openOtpSheet();
      return;
    }

    final message =
        reg.error ??
        context.read<LocaleProvider>().t(
          'Imeshindwa kutuma msimbo',
          'Failed to send verification code',
        );
    showAppToast(context, message, error: true);
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    if (code.length != 6) return;

    final reg = context.read<RegisterProvider>();
    final locale = context.read<LocaleProvider>();
    final message = await reg.submit(
      name: _nameController.text,
      phone: _fullPhone,
      email: _emailController.text,
      region: _region!,
      district: _district!,
      address: _addressController.text,
      schoolType: _schoolType!,
      verificationCode: code,
    );

    if (!mounted) return;
    if (message != null) {
      _registered = true;
      if (_otpSheetOpen) Navigator.of(context).pop();
      showAppToast(context, message);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(locale.t('Hongera!', 'Congratulations!')),
          content: Text(
            locale.t(
              'Shule yako imesajiliwa kikamilifu.',
              'Your school has been registered successfully.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/login');
              },
              child: Text(locale.t('Ingia', 'Go to Login')),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _resendCode() async {
    final reg = context.read<RegisterProvider>();
    final locale = context.read<LocaleProvider>();
    _codeController.clear();
    final ok = await reg.sendCode(
      name: _nameController.text,
      phone: _fullPhone,
      email: _emailController.text,
      region: _region!,
      district: _district!,
      address: _addressController.text,
      schoolType: _schoolType!,
    );
    if (!mounted) return;
    if (ok) {
      showAppToast(
        context,
        locale.t('Namba imetumwa tena', 'Code resent'),
      );
    }
  }

  Future<void> _openOtpSheet() async {
    final reg = context.read<RegisterProvider>();
    final phone =
        reg.phoneDisplay ??
        '(+${_country.dialCode}) ${_phoneController.text.trim()}';
    _otpSheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChangeNotifierProvider.value(
        value: reg,
        child: _OtpSheet(
          controller: _codeController,
          phoneDisplay: phone,
          onResend: _resendCode,
        ),
      ),
    );
    _otpSheetOpen = false;
    if (!mounted || _registered) return;
    setState(() {
      _step = 0;
      _codeController.clear();
    });
    reg.resetCodeStep();
  }

  Future<void> _pickRegion(
    RegisterFormOptions options,
    FormFieldState<String> field,
  ) async {
    final locale = context.read<LocaleProvider>();
    final picked = await showSearchablePickerSheet(
      context: context,
      title: locale.t('Chagua Mkoa', 'Choose Region'),
      selectedValue: _region,
      options: options.regions
          .map((r) => PickerOption(value: r, label: r))
          .toList(),
    );
    if (picked != null && mounted) {
      setState(() {
        _region = picked;
        _district = null;
      });
      field.didChange(picked);
    }
  }

  Future<void> _pickDistrict(
    RegisterFormOptions options,
    FormFieldState<String> field,
  ) async {
    if (_region == null) {
      showAppToast(
        context,
        context.read<LocaleProvider>().t(
          'Chagua mkoa kwanza',
          'Select a region first',
        ),
        error: true,
      );
      return;
    }
    final locale = context.read<LocaleProvider>();
    final districts = options.districtsFor(_region);
    final picked = await showSearchablePickerSheet(
      context: context,
      title: locale.t('Chagua Wilaya', 'Choose District'),
      selectedValue: _district,
      options: districts.map((d) => PickerOption(value: d, label: d)).toList(),
    );
    if (picked != null && mounted) {
      setState(() => _district = picked);
      field.didChange(picked);
    }
  }

  Future<void> _pickSchoolType(
    RegisterFormOptions options,
    FormFieldState<String> field,
  ) async {
    final locale = context.read<LocaleProvider>();
    final picked = await showSearchablePickerSheet(
      context: context,
      title: locale.t('Chagua Aina ya Shule', 'Choose School Type'),
      selectedValue: _schoolType,
      options: options.schoolTypes
          .map((t) => PickerOption(value: t.key, label: t.label))
          .toList(),
    );
    if (picked != null && mounted) {
      setState(() => _schoolType = picked);
      field.didChange(picked);
    }
  }

  String? _schoolTypeLabel(RegisterFormOptions options) {
    if (_schoolType == null) return null;
    for (final t in options.schoolTypes) {
      if (t.key == _schoolType) return t.label;
    }
    return _schoolType;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final reg = context.watch<RegisterProvider>();
    final options = reg.options;
    final busy = reg.sendingCode || reg.submitting;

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
                  padding: const EdgeInsets.fromLTRB(8, 4, 16, 16),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: busy ? null : () => context.pop(),
                        icon: const Icon(
                          Icons.arrow_back_ios_new,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              locale.t('Jisajili Shule', 'Register School'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              _step == 0
                                  ? locale.t(
                                      'Jaza taarifa za shule',
                                      'Fill in school details',
                                    )
                                  : locale.t(
                                      'Thibitisha namba ya simu',
                                      'Verify phone number',
                                    ),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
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
                  child: reg.loadingOptions
                      ? const Center(
                          child: AppSpinner(color: AppColors.primary),
                        )
                      : options == null
                      ? _ErrorState(
                          message:
                              reg.error ??
                              locale.t('Imeshindwa kupakia', 'Failed to load'),
                          onRetry: () => reg.loadOptions(),
                          locale: locale,
                        )
                      : !options.registrationOpen
                      ? _ErrorState(
                          message: locale.t(
                            'Usajili umefungwa kwa sasa',
                            'Registration is currently closed',
                          ),
                          onRetry: () => context.pop(),
                          locale: locale,
                          retryLabel: locale.t('Rudi', 'Go back'),
                        )
                      : Column(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  18,
                                  20,
                                  24,
                                ),
                                child: _buildFormStep(locale, options, reg),
                              ),
                            ),
                            AppFormBottomBar(
                              label: locale.t(
                                'Tuma namba ya uthibitisho',
                                'Send verification code',
                              ),
                              loading: reg.sendingCode,
                              onPressed: _sendCode,
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
          if (busy && !_otpSheetOpen)
            ProfessionalLoadingOverlay(
              message: reg.sendingCode
                  ? locale.t('Inatuma msimbo…', 'Sending code…')
                  : locale.t(
                      'Inawasilisha usajili…',
                      'Submitting registration…',
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildFormStep(
    LocaleProvider locale,
    RegisterFormOptions options,
    RegisterProvider reg,
  ) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppFormSection(locale.t('Msimamizi', 'Administrator')),
          AppFieldLabel(locale.t('Jina kamili', 'Full name')),
          TextFormField(
            controller: _nameController,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            decoration: appFieldDecoration(
              hint: locale.t('mf. Asha Juma', 'e.g. Asha Juma'),
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? locale.t('Jina linahitajika', 'Name is required')
                : null,
          ),
          const SizedBox(height: 16),
          AppFieldLabel(locale.t('Namba ya simu', 'Phone number')),
          AppPhoneField(
            controller: _phoneController,
            country: _country,
            onCountryChanged: (c) => setState(() => _country = c),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return locale.t('Namba inahitajika', 'Phone is required');
              }
              final digits = v.replaceAll(RegExp(r'\D'), '');
              if (_country.dialCode == '255') {
                if (!RegExp(r'^[678]\d{8}$').hasMatch(digits) &&
                    !RegExp(r'^0[678]\d{8}$').hasMatch(digits)) {
                  return locale.t(
                    'Weka namba 9 (ianze na 6, 7 au 8)',
                    'Enter 9 digits starting with 6, 7 or 8',
                  );
                }
              } else if (digits.length < 6) {
                return locale.t('Namba si sahihi', 'Invalid phone number');
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          AppFieldLabel(locale.t('Barua pepe', 'Email'), optional: true),
          AppEmailField(
            controller: _emailController,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return null;
              if (!v.contains('@')) {
                return locale.t(
                  'Weka barua pepe sahihi',
                  'Enter a valid email',
                );
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          AppFormSection(locale.t('Shule', 'School')),
          AppFieldLabel(locale.t('Aina ya shule', 'School type')),
          _SelectFormField(
            value: _schoolTypeLabel(options),
            initialValue: _schoolType,
            placeholder: locale.t('Chagua aina', 'Choose type'),
            validator: (v) => v == null
                ? locale.t('Chagua aina ya shule', 'Select school type')
                : null,
            onTap: (field) => _pickSchoolType(options, field),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppFieldLabel(locale.t('Mkoa', 'Region')),
                    _SelectFormField(
                      value: _region,
                      initialValue: _region,
                      placeholder: locale.t('Chagua', 'Choose'),
                      validator: (v) => v == null
                          ? locale.t('Chagua mkoa', 'Select region')
                          : null,
                      onTap: (field) => _pickRegion(options, field),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppFieldLabel(locale.t('Wilaya', 'District')),
                    _SelectFormField(
                      key: ValueKey('district-$_region'),
                      value: _district,
                      initialValue: _district,
                      placeholder: locale.t('Chagua', 'Choose'),
                      validator: (v) => v == null
                          ? locale.t('Chagua wilaya', 'Select district')
                          : null,
                      onTap: (field) => _pickDistrict(options, field),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppFieldLabel(locale.t('Anuani', 'Address')),
          TextFormField(
            controller: _addressController,
            textInputAction: TextInputAction.done,
            decoration: appFieldDecoration(
              hint: locale.t('Mtaa, jengo', 'Street, building'),
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? locale.t('Anuani inahitajika', 'Address is required')
                : null,
          ),
          if (reg.error != null) ...[
            const SizedBox(height: 12),
            Text(
              reg.error!,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
          ],
          const SizedBox(height: 18),
          Center(
            child: InkWell(
              onTap: _openEmcaSite,
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      color: AppColors.textHint,
                      fontWeight: FontWeight.w500,
                    ),
                    children: [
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
    );
  }
}

class _OtpSheet extends StatelessWidget {
  final TextEditingController controller;
  final String phoneDisplay;
  final Future<void> Function() onResend;

  const _OtpSheet({
    required this.controller,
    required this.phoneDisplay,
    required this.onResend,
  });

  String _mmss(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final reg = context.watch<RegisterProvider>();
    final palette = context.palette;
    final muted = TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 14,
      color: palette.muted,
    );

    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final safeBottom = keyboard > 0 ? 0.0 : media.viewPadding.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + safeBottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    locale.t('Weka msimbo wa OTP', 'Enter OTP code'),
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Material(
                  color: palette.chip,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: reg.submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.close_rounded, size: 20),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                text: locale.t(
                  'Msimbo wa OTP umetumwa kwa ',
                  'An OTP code was sent to ',
                ),
                children: [
                  TextSpan(
                    text: phoneDisplay,
                    style: TextStyle(color: palette.text),
                  ),
                ],
              ),
              style: muted,
            ),
            const SizedBox(height: 18),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: 10,
              ),
              decoration: appFieldDecoration(hint: '------', counterText: ''),
            ),
            if (reg.error != null && !reg.submitting) ...[
              const SizedBox(height: 10),
              Text(
                reg.error!,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13,
                  color: AppColors.error,
                ),
              ),
            ],
            const SizedBox(height: 18),
            if (reg.submitting)
              Center(
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: AppSpinner(
                          strokeWidth: 2.2,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        locale.t(
                          'Inathibitisha msimbo…',
                          'Verifying your code…',
                        ),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    locale.t(
                      'Hukupokea msimbo? ',
                      "Didn't receive the OTP code? ",
                    ),
                    style: muted,
                  ),
                  if (reg.resendSecondsLeft > 0)
                    Text.rich(
                      TextSpan(
                        text: locale.t(
                          'Tuma tena baada ya ',
                          'Resend code in ',
                        ),
                        children: [
                          TextSpan(
                            text: _mmss(reg.resendSecondsLeft),
                            style: const TextStyle(color: AppColors.primary),
                          ),
                        ],
                      ),
                      style: muted,
                    )
                  else
                    GestureDetector(
                      onTap: reg.canResend ? onResend : null,
                      child: Text(
                        locale.t('Tuma tena', 'Resend code'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SelectFormField extends StatelessWidget {
  final String? value;
  final String? initialValue;
  final String placeholder;
  final FormFieldValidator<String> validator;
  final void Function(FormFieldState<String> field) onTap;

  const _SelectFormField({
    super.key,
    required this.value,
    required this.initialValue,
    required this.placeholder,
    required this.validator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: initialValue,
      validator: validator,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField(
            value: value,
            placeholder: placeholder,
            onTap: () => onTap(field),
          ),
          if (field.hasError)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Text(
                field.errorText!,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12,
                  color: AppColors.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final LocaleProvider locale;
  final String? retryLabel;

  const _ErrorState({
    required this.message,
    required this.onRetry,
    required this.locale,
    this.retryLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onRetry,
              child: Text(retryLabel ?? locale.t('Jaribu tena', 'Try again')),
            ),
          ],
        ),
      ),
    );
  }
}
