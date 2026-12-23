import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_form_fields.dart';

const List<String> kEmailDomains = [
  'gmail.com',
  'yahoo.com',
  'outlook.com',
  'hotmail.com',
  'icloud.com',
];

class AppEmailField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hint;
  final bool autofocus;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldValidator<String>? validator;

  const AppEmailField({
    super.key,
    required this.controller,
    this.focusNode,
    this.hint,
    this.autofocus = false,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
    this.validator,
  });

  @override
  State<AppEmailField> createState() => _AppEmailFieldState();
}

class _AppEmailFieldState extends State<AppEmailField> {
  FocusNode? _ownFocus;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant AppEmailField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  List<String> _suggestions(String raw) {
    final text = raw.trim();
    if (text.isEmpty || text.contains(' ')) return const [];
    final at = text.indexOf('@');
    final local = at < 0 ? text : text.substring(0, at);
    if (local.isEmpty) return const [];
    final typed = at < 0 ? '' : text.substring(at + 1).toLowerCase();
    if (kEmailDomains.contains(typed)) return const [];
    return kEmailDomains
        .where((d) => d.startsWith(typed))
        .map((d) => '$local@$d')
        .toList();
  }

  void _pick(String email) {
    widget.controller.value = TextEditingValue(
      text: email,
      selection: TextSelection.collapsed(offset: email.length),
    );
    widget.onFieldSubmitted?.call(email);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          autofocus: widget.autofocus,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.email],
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          decoration: appFieldDecoration(hint: widget.hint ?? 'name@gmail.com'),
          validator: widget.validator,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.controller,
          builder: (context, value, _) {
            final items = _focus.hasFocus
                ? _suggestions(value.text)
                : const <String>[];
            return AnimatedSize(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.topCenter,
              child: items.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : SizedBox(
                      height: 42,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(top: 8),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final email = items[i];
                          final domain = email.substring(email.indexOf('@'));
                          return _DomainChip(
                            label: domain,
                            onTap: () => _pick(email),
                          );
                        },
                      ),
                    ),
            );
          },
        ),
      ],
    );
  }
}

class _DomainChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DomainChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.06),
      shape: StadiumBorder(
        side: BorderSide(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
