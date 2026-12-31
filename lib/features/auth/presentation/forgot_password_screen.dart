import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_form_fields.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/phone_network_badge.dart';
import '../data/auth_api.dart';

/// Result after a successful password reset (returned via [context.pop]).
class ForgotPasswordResult {
  final String username;
  final String message;
  final String? maskedPhone;

  const ForgotPasswordResult({
    required this.username,
    required this.message,
    this.maskedPhone,
  });
}

enum _FpStep { username, identity, otp, password }

class _Question {
  final String key;
  final String prompt;
  const _Question({required this.key, required this.prompt});
}

/// Full-screen 4-step forgot password: username → identity → OTP → password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  _FpStep _step = _FpStep.username;

  final _userCtrl = TextEditingController();
  final _answerCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _pass2Ctrl = TextEditingController();

  bool _busy = false;
  bool _obscure1 = true;
  bool _obscure2 = true;
  String? _error;
  int? _retryAfter;

  String _username = '';
  String? _challengeToken;
  String? _otpToken;
  String? _resetToken;
  String? _maskedPhone;
  List<_Question> _questions = const [];
  final Map<String, String> _answers = {};
  int _questionIndex = 0;
  String? _liveStatus;
  Timer? _debounce;

  static const _supportPhone = '+255749719998';
  static const _supportPhoneDisplay = '+255 749 719 998';
  static const _emcaUrl = 'https://www.emca.tech';

  @override
  void dispose() {
    _debounce?.cancel();
    _userCtrl.dispose();
    _answerCtrl.dispose();
    _otpCtrl.dispose();
    _passCtrl.dispose();
    _pass2Ctrl.dispose();
    super.dispose();
  }

  int get _stepIndex => switch (_step) {
        _FpStep.username => 0,
        _FpStep.identity => 1,
        _FpStep.otp => 2,
        _FpStep.password => 3,
      };

  Map<String, dynamic> _payload(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map) {
      return {...res, ...Map<String, dynamic>.from(data)};
    }
    return res;
  }

  bool _isRestart(Object e) =>
      e is ApiException && e.errors?['restart'] == true;

  void _restartFlow({String? message}) {
    _debounce?.cancel();
    setState(() {
      _step = _FpStep.username;
      _challengeToken = null;
      _otpToken = null;
      _resetToken = null;
      _maskedPhone = null;
      _questions = const [];
      _answers.clear();
      _questionIndex = 0;
      _liveStatus = null;
      _answerCtrl.clear();
      _otpCtrl.clear();
      _passCtrl.clear();
      _pass2Ctrl.clear();
      _busy = false;
      _error = message;
      _retryAfter = null;
    });
  }

  Future<void> _startChallenge() async {
    final l = context.read<LocaleProvider>();
    final username = _userCtrl.text.trim();
    if (username.isEmpty) {
      setState(
        () => _error = l.t('Weka jina la mtumiaji', 'Enter your username'),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _retryAfter = null;
    });
    try {
      final res = await context.read<AuthApi>().forgotPassword(
            username: username,
          );
      if (!mounted) return;
      final data = _payload(res);
      final rawQs = data['questions'];
      final qs = <_Question>[];
      if (rawQs is List) {
        for (final q in rawQs) {
          if (q is! Map) continue;
          final key = '${q['key'] ?? ''}'.trim();
          final prompt = '${q['prompt'] ?? ''}'.trim();
          if (key.isEmpty) continue;
          qs.add(_Question(key: key, prompt: prompt.isEmpty ? key : prompt));
        }
      }
      if (qs.length < 2) {
        setState(() {
          _busy = false;
          _error = l.t(
            'Wasifu wako hauna taarifa za kutosha za uthibitisho.',
            'Your profile does not have enough identity details.',
          );
        });
        return;
      }
      setState(() {
        _busy = false;
        _username = username;
        _challengeToken = '${data['challenge_token'] ?? ''}'.trim();
        _maskedPhone = '${data['masked_phone'] ?? ''}'.trim();
        _questions = qs;
        _answers.clear();
        _questionIndex = 0;
        _answerCtrl.clear();
        _liveStatus = null;
        _step = _FpStep.identity;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is ApiException ? e.message : friendlyError(e);
        _retryAfter = e is ApiException ? e.retryAfter : null;
      });
    }
  }

  void _onAnswerChanged(String value) {
    _debounce?.cancel();
    final token = _challengeToken;
    if (token == null || token.isEmpty) return;
    if (_questionIndex < 0 || _questionIndex >= _questions.length) return;
    final key = _questions[_questionIndex].key;
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() => _liveStatus = 'empty');
      return;
    }
    if (key == 'phone' && trimmed.length != 10) {
      setState(() => _liveStatus = 'empty');
      return;
    }
    setState(() => _liveStatus = 'checking');
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final res = await context.read<AuthApi>().forgotPasswordCheckAnswer(
              challengeToken: token,
              key: key,
              answer: trimmed,
            );
        if (!mounted) return;
        if (_answerCtrl.text.trim() != trimmed) return;
        final data = _payload(res);
        setState(() {
          _liveStatus = '${data['status'] ?? ''}'.trim().isEmpty
              ? (data['correct'] == true ? 'correct' : 'incorrect')
              : '${data['status']}'.trim();
        });
      } catch (_) {
        if (!mounted) return;
        if (_answerCtrl.text.trim() != trimmed) return;
        setState(() => _liveStatus = 'checking');
      }
    });
  }

  Future<bool> _confirmAnswerCorrect() async {
    final token = _challengeToken;
    if (token == null || token.isEmpty) return false;
    if (_questionIndex < 0 || _questionIndex >= _questions.length) {
      return false;
    }
    final key = _questions[_questionIndex].key;
    final answer = _answerCtrl.text.trim();
    if (answer.isEmpty) return false;
    if (_liveStatus == 'correct') return true;
    try {
      final res = await context.read<AuthApi>().forgotPasswordCheckAnswer(
            challengeToken: token,
            key: key,
            answer: answer,
          );
      if (!mounted) return false;
      final data = _payload(res);
      final status = '${data['status'] ?? ''}'.trim().isEmpty
          ? (data['correct'] == true ? 'correct' : 'incorrect')
          : '${data['status']}'.trim();
      setState(() => _liveStatus = status);
      return status == 'correct';
    } catch (_) {
      return false;
    }
  }

  Future<void> _nextIdentity() async {
    final l = context.read<LocaleProvider>();
    if (_questionIndex < 0 || _questionIndex >= _questions.length) return;
    final key = _questions[_questionIndex].key;
    final answer = _answerCtrl.text.trim();
    if (answer.isEmpty) {
      setState(
        () => _error = l.t('Jibu swali hili', 'Answer this question'),
      );
      return;
    }
    if (key == 'phone' && answer.length != 10) {
      setState(
        () => _error = l.t(
          'Weka namba ya simu yenye tarakimu 10.',
          'Enter a 10-digit phone number.',
        ),
      );
      return;
    }
    _debounce?.cancel();
    final ok = await _confirmAnswerCorrect();
    if (!mounted) return;
    if (!ok) {
      setState(
        () => _error = l.t(
          'Jibu si sahihi. Rekebisha kisha uendelee.',
          'That answer is incorrect. Fix it to continue.',
        ),
      );
      return;
    }
    _answers[key] = answer;

    if (_questionIndex < _questions.length - 1) {
      setState(() {
        _questionIndex += 1;
        _answerCtrl.clear();
        _liveStatus = null;
        _error = null;
      });
      return;
    }

    final token = _challengeToken;
    if (token == null || token.isEmpty) {
      _restartFlow(
        message: l.t(
          'Kikao kimeisha. Anza tena.',
          'Session expired. Start again.',
        ),
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await context.read<AuthApi>().forgotPasswordVerifyIdentity(
            challengeToken: token,
            answers: Map<String, String>.from(_answers),
          );
      if (!mounted) return;
      final data = _payload(res);
      setState(() {
        _busy = false;
        _otpToken = '${data['otp_token'] ?? ''}'.trim();
        final phone = '${data['masked_phone'] ?? ''}'.trim();
        _maskedPhone = phone.isEmpty ? _maskedPhone : phone;
        _otpCtrl.clear();
        _step = _FpStep.otp;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_isRestart(e)) {
        _restartFlow(
          message: e is ApiException ? e.message : friendlyError(e),
        );
        return;
      }
      Object? left;
      if (e is ApiException) left = e.errors?['attempts_left'];
      setState(() {
        _busy = false;
        _error = e is ApiException ? e.message : friendlyError(e);
        if (left != null) {
          _error =
              '$_error ${l.t('Jaribio zilizobaki', 'Attempts left')}: $left';
        }
        _questionIndex = 0;
        _answerCtrl.text = _answers[_questions.first.key] ?? '';
        _liveStatus = null;
      });
    }
  }

  Future<void> _verifyOtp() async {
    final l = context.read<LocaleProvider>();
    final otp = _otpCtrl.text.trim();
    final token = _otpToken;
    if (otp.isEmpty) {
      setState(() => _error = l.t('Weka OTP', 'Enter the OTP'));
      return;
    }
    if (token == null || token.isEmpty) {
      _restartFlow(
        message: l.t(
          'Kikao kimeisha. Anza tena.',
          'Session expired. Start again.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await context.read<AuthApi>().forgotPasswordVerifyOtp(
            otpToken: token,
            otp: otp,
          );
      if (!mounted) return;
      final data = _payload(res);
      setState(() {
        _busy = false;
        _resetToken = '${data['reset_token'] ?? ''}'.trim();
        _passCtrl.clear();
        _pass2Ctrl.clear();
        _step = _FpStep.password;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_isRestart(e)) {
        _restartFlow(
          message: e is ApiException ? e.message : friendlyError(e),
        );
        return;
      }
      Object? left;
      if (e is ApiException) left = e.errors?['attempts_left'];
      setState(() {
        _busy = false;
        _error = e is ApiException ? e.message : friendlyError(e);
        if (left != null) {
          _error =
              '$_error ${l.t('Jaribio zilizobaki', 'Attempts left')}: $left';
        }
      });
    }
  }

  bool get _ruleLen =>
      _passCtrl.text.length >= 8 && _passCtrl.text.length <= 72;
  bool get _ruleLower => RegExp(r'[a-z]').hasMatch(_passCtrl.text);
  bool get _ruleUpper => RegExp(r'[A-Z]').hasMatch(_passCtrl.text);
  bool get _ruleDigit => RegExp(r'[0-9]').hasMatch(_passCtrl.text);
  bool get _ruleSpecial => RegExp(r'[^A-Za-z0-9]').hasMatch(_passCtrl.text);

  int get _strengthScore =>
      [_ruleLen, _ruleLower, _ruleUpper, _ruleDigit, _ruleSpecial]
          .where((e) => e)
          .length;

  Future<void> _setPassword() async {
    final l = context.read<LocaleProvider>();
    final pass = _passCtrl.text;
    final confirm = _pass2Ctrl.text;
    final token = _resetToken;

    if (_strengthScore < 5) {
      setState(
        () => _error = l.t(
          'Nenosiri halikidhi sheria zote 5.',
          'Password must meet all 5 rules.',
        ),
      );
      return;
    }
    if (pass != confirm) {
      setState(
        () => _error = l.t(
          'Nenosiri halilingani.',
          'Passwords do not match.',
        ),
      );
      return;
    }
    if (token == null || token.isEmpty) {
      _restartFlow(
        message: l.t(
          'Kikao kimeisha. Anza tena.',
          'Session expired. Start again.',
        ),
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await context.read<AuthApi>().forgotPasswordSetPassword(
            resetToken: token,
            password: pass,
            passwordConfirmation: confirm,
          );
      if (!mounted) return;
      final data = _payload(res);
      final msg = '${res['message'] ?? data['message'] ?? ''}'.trim();
      final rawMasked = '${data['masked_phone'] ?? ''}'.trim();
      final masked = rawMasked.isEmpty ? (_maskedPhone ?? '') : rawMasked;
      if (context.canPop()) {
        context.pop(
          ForgotPasswordResult(
            username: _username,
            message: msg.isEmpty
                ? l.t(
                    'Nenosiri limesasishwa. Sasa unaweza kuingia.',
                    'Password updated. You can now log in.',
                  )
                : msg,
            maskedPhone: masked.isEmpty ? null : masked,
          ),
        );
      } else {
        context.go('/login');
      }
    } catch (e) {
      if (!mounted) return;
      if (_isRestart(e)) {
        _restartFlow(
          message: e is ApiException ? e.message : friendlyError(e),
        );
        return;
      }
      setState(() {
        _busy = false;
        _error = e is ApiException ? e.message : friendlyError(e);
      });
    }
  }

  String _title(LocaleProvider l) {
    switch (_step) {
      case _FpStep.username:
        return l.t('Umesahau nenosiri?', 'Forgot password?');
      case _FpStep.identity:
        return l.t('Maswali ya usalama', 'Security questions');
      case _FpStep.otp:
        return l.t('Thibitisha OTP', 'Verify OTP');
      case _FpStep.password:
        return l.t('Nenosiri jipya', 'New password');
    }
  }

  String _subtitle(LocaleProvider l) {
    switch (_step) {
      case _FpStep.username:
        return l.t(
          'Weka jina la mtumiaji ili kuendelea',
          'Enter your username to continue',
        );
      case _FpStep.identity:
        final n = _questionIndex + 1;
        final total = _questions.length;
        return l.t('Swali $n kati ya $total', 'Question $n of $total');
      case _FpStep.otp:
        final phone = (_maskedPhone ?? '').isEmpty ? '***' : _maskedPhone!;
        return l.t('OTP imetumwa kwa $phone', 'OTP sent to $phone');
      case _FpStep.password:
        return l.t(
          'Tengeneza nenosiri jipya salama',
          'Create a strong new password',
        );
    }
  }

  TextStyle get _fieldStyle {
    final palette = context.palette;
    return TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: palette.text,
    );
  }

  InputDecoration _loginLikeDecoration({
    String? hint,
    Widget? suffix,
  }) {
    final palette = context.palette;
    return appFieldDecoration(hint: hint, suffix: suffix, context: context)
        .copyWith(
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

  TextInputType _keyboardFor(String key) {
    switch (key) {
      case 'phone':
        return TextInputType.phone;
      case 'date_of_birth':
        return TextInputType.datetime;
      case 'first_name':
      case 'last_name':
        // Person-name IME — Android otherwise keeps a number pad after username.
        return TextInputType.name;
      default:
        return TextInputType.name;
    }
  }

  Widget _stepProgress(LocaleProvider l) {
    final labels = [
      l.t('Akaunti', 'Account'),
      l.t('Utambulisho', 'Identity'),
      l.t('OTP', 'OTP'),
      l.t('Nenosiri', 'Password'),
    ];
    final active = _stepIndex;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.only(bottom: 18),
                  color: i <= active
                      ? AppColors.primary
                      : context.palette.border,
                ),
              ),
            Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i <= active
                        ? AppColors.primary
                        : context.palette.chip,
                    shape: BoxShape.circle,
                  ),
                  child: i < active
                      ? const Icon(Icons.check_rounded,
                          size: 16, color: Colors.white)
                      : Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: i <= active
                                ? Colors.white
                                : context.palette.muted,
                          ),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  labels[i],
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: i <= active
                        ? AppColors.primary
                        : context.palette.muted,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _liveBadge(LocaleProvider l) {
    final status = _liveStatus;
    if (status == null || status == 'empty') return const SizedBox.shrink();
    Color color;
    String text;
    switch (status) {
      case 'checking':
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l.t('Inakagua…', 'Checking…'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        );
      case 'correct':
        color = const Color(0xFF2E7D32);
        text = l.t('Sahihi', 'Correct');
        break;
      case 'incorrect':
        color = AppColors.error;
        text = l.t('Sio sahihi', 'Incorrect');
        break;
      case 'expired':
        color = AppColors.error;
        text = l.t('Kimeisha muda', 'Expired');
        break;
      case 'rate_limited':
        color = const Color(0xFFEF6C00);
        text = l.t('Subiri kidogo', 'Slow down');
        break;
      default:
        return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontWeight: FontWeight.w700,
          fontSize: 13,
          color: color,
        ),
      ),
    );
  }

  Widget _strengthMeter(LocaleProvider l) {
    final score = _strengthScore;
    final color = score <= 2
        ? AppColors.error
        : score < 5
            ? const Color(0xFFEF6C00)
            : const Color(0xFF2E7D32);
    Widget row(bool ok, String sw, String en) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                size: 16,
                color: ok ? const Color(0xFF2E7D32) : context.palette.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.t(sw, en),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.muted,
                  ),
                ),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: score / 5,
            minHeight: 6,
            backgroundColor: context.palette.border,
            color: color,
          ),
        ),
        const SizedBox(height: 10),
        row(_ruleLen, 'Angalau herufi 8 (hadi 72)',
            'At least 8 characters (max 72)'),
        row(_ruleLower, 'Herufi ndogo (a–z)', 'Lowercase letter (a–z)'),
        row(_ruleUpper, 'Herufi kubwa (A–Z)', 'Uppercase letter (A–Z)'),
        row(_ruleDigit, 'Nambari (0–9)', 'Number (0–9)'),
        row(_ruleSpecial, 'Alama maalum (!@#…)', 'Special character (!@#…)'),
      ],
    );
  }

  Future<void> _callSupport() async {
    final l = context.read<LocaleProvider>();
    final uri = Uri(scheme: 'tel', path: _supportPhone);
    final ok = await launchUrl(uri);
    if (!ok && mounted) {
      showAppToast(
        context,
        l.t(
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

  Widget _poweredBy(BuildContext context) {
    final palette = context.palette;
    return Center(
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
    );
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25),
      firstDate: DateTime(1940),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    _answerCtrl.text = '$y-$m-$d';
    _onAnswerChanged(_answerCtrl.text);
    setState(() {});
  }

  Widget _primaryBtn({
    required String label,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.45),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: _busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  Widget _form(LocaleProvider l) {
    switch (_step) {
      case _FpStep.username:
        final blocked = _retryAfter != null && _retryAfter! > 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppFieldLabel(l.t('Jina la mtumiaji', 'Username')),
            TextField(
              controller: _userCtrl,
              autofocus: true,
              enabled: !_busy,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [],
              onSubmitted: (_) {
                if (!_busy && !blocked) _startChallenge();
              },
              decoration: _loginLikeDecoration(
                hint: l.t(
                  'Namba ya simu au jina la mtumiaji',
                  'Phone number or username',
                ),
              ),
              style: _fieldStyle,
            ),
            const SizedBox(height: 20),
            _primaryBtn(
              label: l.t('Endelea', 'Continue'),
              onPressed: (_busy || blocked) ? null : _startChallenge,
            ),
          ],
        );

      case _FpStep.identity:
        final q = _questions[_questionIndex];
        final isPhone = q.key == 'phone';
        final isDob = q.key == 'date_of_birth';
        final isLast = _questionIndex >= _questions.length - 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              q.prompt,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: context.palette.text,
              ),
            ),
            const SizedBox(height: 14),
            AppFieldLabel(l.t('Jibu', 'Answer')),
            PhoneNetworkField(
              controller: _answerCtrl,
              builder: (context, networkSuffix) => TextField(
                key: ValueKey('fp-answer-${q.key}'),
                controller: _answerCtrl,
                autofocus: true,
                enabled: !_busy,
                keyboardType: _keyboardFor(q.key),
                textCapitalization:
                    (q.key == 'first_name' || q.key == 'last_name')
                        ? TextCapitalization.words
                        : TextCapitalization.none,
                textInputAction: TextInputAction.done,
                autocorrect: q.key == 'first_name' || q.key == 'last_name',
                enableSuggestions:
                    q.key == 'first_name' || q.key == 'last_name',
                autofillHints: const [],
                onChanged: _onAnswerChanged,
                onSubmitted: (_) {
                  if (!_busy && _liveStatus == 'correct') _nextIdentity();
                },
                maxLength: isPhone ? 10 : null,
                inputFormatters: isPhone
                    ? [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ]
                    : (q.key == 'first_name' || q.key == 'last_name')
                        ? [
                            FilteringTextInputFormatter.allow(
                              RegExp(r"[A-Za-zÀ-ÿ '\-]"),
                            ),
                          ]
                        : null,
                decoration: _loginLikeDecoration(
                  hint: isPhone
                      ? l.t('mf. 0616775800', 'e.g. 0616775800')
                      : isDob
                          ? 'YYYY-MM-DD'
                          : l.t('Weka jibu', 'Type your answer'),
                  suffix: isDob
                      ? IconButton(
                          onPressed: _busy ? null : _pickDob,
                          icon: const Icon(Icons.calendar_today_rounded),
                        )
                      : isPhone
                          ? networkSuffix
                          : null,
                ).copyWith(
                  counterText: isPhone ? '' : null,
                  suffixIconConstraints:
                      isPhone ? kPhoneNetworkSuffixConstraints : null,
                ),
                style: _fieldStyle,
              ),
            ),
            _liveBadge(l),
            const SizedBox(height: 20),
            _primaryBtn(
              label: isLast
                  ? l.t('Thibitisha', 'Verify')
                  : l.t('Endelea', 'Continue'),
              onPressed: (_busy || _liveStatus != 'correct')
                  ? null
                  : _nextIdentity,
            ),
          ],
        );

      case _FpStep.otp:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppFieldLabel(l.t('OTP', 'OTP')),
            TextField(
              controller: _otpCtrl,
              autofocus: true,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              maxLength: 8,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) {
                if (!_busy) _verifyOtp();
              },
              decoration: _loginLikeDecoration(hint: '123456')
                  .copyWith(counterText: ''),
              style: _fieldStyle.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 4,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 20),
            _primaryBtn(
              label: l.t('Thibitisha OTP', 'Verify OTP'),
              onPressed: _busy ? null : _verifyOtp,
            ),
          ],
        );

      case _FpStep.password:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppFieldLabel(l.t('Nenosiri jipya', 'New password')),
            TextField(
              controller: _passCtrl,
              autofocus: true,
              enabled: !_busy,
              obscureText: _obscure1,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.newPassword],
              onChanged: (_) => setState(() {}),
              decoration: _loginLikeDecoration(
                hint: l.t('Weka nenosiri', 'Enter password'),
                suffix: IconButton(
                  onPressed: () => setState(() => _obscure1 = !_obscure1),
                  icon: Icon(
                    _obscure1
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: context.palette.muted,
                  ),
                ),
              ),
              style: _fieldStyle,
            ),
            const SizedBox(height: 16),
            AppFieldLabel(l.t('Thibitisha nenosiri', 'Confirm password')),
            TextField(
              controller: _pass2Ctrl,
              enabled: !_busy,
              obscureText: _obscure2,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) {
                if (!_busy) _setPassword();
              },
              decoration: _loginLikeDecoration(
                hint: l.t('Rudia nenosiri', 'Re-enter password'),
                suffix: IconButton(
                  onPressed: () => setState(() => _obscure2 = !_obscure2),
                  icon: Icon(
                    _obscure2
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: context.palette.muted,
                  ),
                ),
              ),
              style: _fieldStyle,
            ),
            const SizedBox(height: 16),
            _strengthMeter(l),
            const SizedBox(height: 20),
            _primaryBtn(
              label: l.t('Weka nenosiri', 'Set password'),
              onPressed: _busy ? null : _setPassword,
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    return AppScreenScaffold(
      title: _title(l),
      subtitle: _subtitle(l),
      actions: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: l.t('Msaada', 'Support'),
          onPressed: _callSupport,
          icon: const Icon(
            Icons.headset_mic_outlined,
            color: Colors.white,
            size: 22,
          ),
        ),
      ],
      body: Column(
        children: [
          _stepProgress(l),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: _form(l),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      color: AppColors.error,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _poweredBy(context),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
