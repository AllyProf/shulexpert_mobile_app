import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../theme/app_theme.dart';
import 'app_feedback.dart';

/// Random, readable strong password (no look-alike characters).
String generateStrongPassword({int length = 14}) {
  const lower = 'abcdefghjkmnpqrstuvwxyz';
  const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  const digits = '23456789';
  const symbols = '!@#\$%&*?';
  final r = Random.secure();
  String pick(String s) => s[r.nextInt(s.length)];
  final chars = <String>[pick(lower), pick(upper), pick(digits), pick(symbols)];
  final all = lower + upper + digits + symbols;
  while (chars.length < length) {
    chars.add(pick(all));
  }
  chars.shuffle(r);
  return chars.join();
}

/// 0 = empty, 1 = weak, 2 = fair, 3 = good, 4 = strong.
int passwordStrength(String p) {
  if (p.isEmpty) return 0;
  var score = 0;
  if (p.length >= 6) score++;
  if (p.length >= 10) score++;
  if (RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p)) score++;
  if (RegExp(r'\d').hasMatch(p)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
  if (score <= 1) return 1;
  if (score == 2) return 2;
  if (score == 3 || score == 4) return 3;
  return 4;
}

class PasswordStrengthBar extends StatelessWidget {
  final String password;
  const PasswordStrengthBar({super.key, required this.password});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final level = passwordStrength(password);
    final colors = [
      const Color(0xFFE0E0E0),
      AppColors.error,
      const Color(0xFFEF6C00),
      const Color(0xFF9E9D24),
      AppColors.success,
    ];
    final labels = [
      '',
      l.t('Dhaifu', 'Weak'),
      l.t('Wastani', 'Fair'),
      l.t('Nzuri', 'Good'),
      l.t('Imara sana', 'Strong'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 1; i <= 4; i++) ...[
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= level ? colors[level] : const Color(0xFFE9EAEE),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (i < 4) const SizedBox(width: 5),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Text(
          level == 0
              ? l.t(
                  'Tumia herufi 8+, kubwa, ndogo, namba na alama',
                  'Use 8+ chars with upper, lower, numbers & symbols',
                )
              : '${l.t('Nguvu', 'Strength')}: ${labels[level]}',
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: level == 0 ? FontWeight.w500 : FontWeight.w700,
            color: level == 0 ? AppColors.textSecondary : colors[level],
          ),
        ),
      ],
    );
  }
}

/// Current / new / confirm password inputs with show-hide toggles, a strength
/// meter and a one-tap generator.
class ChangePasswordFields extends StatefulWidget {
  final TextEditingController current;
  final TextEditingController next;
  final TextEditingController confirm;

  const ChangePasswordFields({
    super.key,
    required this.current,
    required this.next,
    required this.confirm,
  });

  @override
  State<ChangePasswordFields> createState() => _ChangePasswordFieldsState();
}

class _ChangePasswordFieldsState extends State<ChangePasswordFields> {
  bool _showCurrent = false;
  bool _showNext = false;
  bool _showConfirm = false;

  @override
  void initState() {
    super.initState();
    widget.next.addListener(_rebuild);
    widget.confirm.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.next.removeListener(_rebuild);
    widget.confirm.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _generate() async {
    final l = context.read<LocaleProvider>();
    final p = generateStrongPassword();
    widget.next.text = p;
    widget.confirm.text = p;
    await Clipboard.setData(ClipboardData(text: p));
    if (!mounted) return;
    setState(() {
      _showNext = true;
      _showConfirm = true;
    });
    showAppToast(
      context,
      l.t(
        'Nenosiri limetengenezwa na kunakiliwa',
        'Password generated and copied',
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
      ),
    ),
  );

  Widget _field(
    TextEditingController c,
    bool visible,
    VoidCallback toggle, {
    Widget? extraSuffix,
    String? errorText,
  }) {
    return TextField(
      controller: c,
      obscureText: !visible,
      enableSuggestions: false,
      autocorrect: false,
      decoration: InputDecoration(
        filled: true,
        fillColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF242428)
            : Colors.white,
        errorText: errorText,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?extraSuffix,
            IconButton(
              onPressed: toggle,
              icon: Icon(
                visible
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final mismatch =
        widget.confirm.text.isNotEmpty &&
        widget.confirm.text != widget.next.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(l.t('Nenosiri la sasa', 'Current password')),
        _field(
          widget.current,
          _showCurrent,
          () => setState(() => _showCurrent = !_showCurrent),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _label(l.t('Nenosiri jipya', 'New password'))),
            TextButton.icon(
              onPressed: _generate,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
              label: Text(
                l.t('Tengeneza', 'Generate'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        _field(
          widget.next,
          _showNext,
          () => setState(() => _showNext = !_showNext),
          extraSuffix: widget.next.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l.t('Nakili', 'Copy'),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: widget.next.text),
                    );
                    if (!context.mounted) return;
                    showAppToast(context, l.t('Imenakiliwa', 'Copied'));
                  },
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
        ),
        const SizedBox(height: 10),
        PasswordStrengthBar(password: widget.next.text),
        const SizedBox(height: 16),
        _label(l.t('Thibitisha nenosiri', 'Confirm password')),
        _field(
          widget.confirm,
          _showConfirm,
          () => setState(() => _showConfirm = !_showConfirm),
          errorText: mismatch
              ? l.t('Manenosiri hayafanani', 'Passwords do not match')
              : null,
        ),
      ],
    );
  }
}
