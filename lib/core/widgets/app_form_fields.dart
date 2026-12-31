import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../theme/app_theme.dart';
import 'app_loading.dart';
import 'country_dial_codes.dart';
import 'phone_network_badge.dart';

const double kAppFieldHeight = 54;
const Color _kFieldBorder = Color(0xFFDADADA);

InputDecoration appFieldDecoration({
  String? hint,
  Widget? prefix,
  Widget? suffix,
  String? counterText,
  BuildContext? context,
}) {
  final dark =
      context != null && Theme.of(context).brightness == Brightness.dark;
  final borderColor = dark ? const Color(0xFF3A3A40) : _kFieldBorder;
  final hintColor = dark ? const Color(0xFF9A9AA0) : AppColors.textHint;
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(
      fontFamily: 'Century Gothic',
      color: hintColor,
      fontWeight: FontWeight.w400,
    ),
    prefixIcon: prefix,
    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    suffixIcon: suffix,
    counterText: counterText,
    filled: dark,
    fillColor: dark ? const Color(0xFF1A1A1D) : null,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: outline(borderColor),
    enabledBorder: outline(borderColor),
    focusedBorder: outline(AppColors.primary, 1.4),
    errorBorder: outline(AppColors.error),
    focusedErrorBorder: outline(AppColors.error, 1.4),
    errorStyle: const TextStyle(fontFamily: 'Century Gothic', fontSize: 12),
  );
}

class AppFieldLabel extends StatelessWidget {
  final String text;
  final bool optional;

  const AppFieldLabel(this.text, {super.key, this.optional = false});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (optional)
              TextSpan(
                text: '  ${locale.t('si lazima', 'optional')}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textHint,
                ),
              ),
          ],
        ),
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: context.palette.text.withValues(alpha: 0.75),
        ),
      ),
    );
  }
}

class AppFormSection extends StatelessWidget {
  final String title;
  final String? note;

  const AppFormSection(this.title, {super.key, this.note});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (note != null) ...[
            const SizedBox(width: 6),
            Text(
              '· $note',
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                color: context.palette.muted,
              ),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(child: Divider(color: context.palette.divider)),
        ],
      ),
    );
  }
}

class AppSelectField extends StatelessWidget {
  final String? value;
  final String placeholder;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final IconData icon;

  const AppSelectField({
    super.key,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.onClear,
    this.icon = Icons.keyboard_arrow_down_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: kAppFieldHeight,
          padding: const EdgeInsets.only(left: 16, right: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kFieldBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  hasValue ? value! : placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    color: hasValue ? context.palette.text : AppColors.textHint,
                  ),
                ),
              ),
              if (hasValue && onClear != null)
                InkWell(
                  onTap: onClear,
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.textHint,
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              Icon(icon, size: 20, color: context.palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class AppPhoneField extends StatelessWidget {
  final TextEditingController controller;
  final DialCountry country;
  final ValueChanged<DialCountry>? onCountryChanged;
  final FormFieldValidator<String>? validator;

  const AppPhoneField({
    super.key,
    required this.controller,
    this.country = kDefaultDialCountry,
    this.onCountryChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final isTz = country.dialCode == '255';
    final dialText = Text(
      '+${country.dialCode}',
      style: TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: context.palette.text,
      ),
    );
    Widget dialInner() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(country.flag, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 6),
            dialText,
            if (onCountryChanged != null)
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 20,
                color: context.palette.muted,
              ),
          ],
        );
    final dial = onCountryChanged == null
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: dialInner(),
          )
        : InkWell(
            onTap: () async {
              final picked = await showCountryDialPicker(
                context: context,
                selected: country,
              );
              if (picked != null) onCountryChanged!(picked);
            },
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
              child: dialInner(),
            ),
          );

    return PhoneNetworkField(
      controller: controller,
      builder: (context, networkSuffix) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        style: const TextStyle(fontFamily: 'Century Gothic', fontSize: 15),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          // +255 is already shown, so "0754..." or a pasted "255754..." must
          // not push out the last digits.
          if (isTz)
            FilteringTextInputFormatter.deny(
              RegExp(r'^(?:0+|255(?=\d{9}$))'),
            ),
          LengthLimitingTextInputFormatter(isTz ? 9 : 15),
        ],
        validator: validator,
        decoration: appFieldDecoration(
          hint: isTz ? 'xxx xxx xxx' : 'Phone number',
          prefix: dial,
          suffix: isTz ? networkSuffix : null,
        ).copyWith(suffixIconConstraints: kPhoneNetworkSuffixConstraints),
      ),
    );
  }
}

class AppFormBottomBar extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  final Widget? top;

  const AppFormBottomBar({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.top,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final safeBottom = media.viewInsets.bottom > 0
        ? 0.0
        : media.viewPadding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + safeBottom),
      decoration: BoxDecoration(
        color: context.palette.card,
        border: Border(top: BorderSide(color: context.palette.divider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (top != null) ...[top!, const SizedBox(height: 10)],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: loading ? null : onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: AppSpinner(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
