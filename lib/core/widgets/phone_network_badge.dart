import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../services/phone_networks.dart';
import '../theme/app_theme.dart';

/// Lets the badge take only the room it needs inside the field.
const kPhoneNetworkSuffixConstraints = BoxConstraints();

/// Wraps a phone text field and hands it a suffix showing "Searching..." while
/// typing, then the mobile network once the number is complete.
///
/// Set `suffixIcon` to the given widget and `suffixIconConstraints` to
/// [kPhoneNetworkSuffixConstraints].
class PhoneNetworkField extends StatelessWidget {
  final TextEditingController controller;
  final Widget Function(BuildContext context, Widget suffix) builder;

  const PhoneNetworkField({
    super.key,
    required this.controller,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    // Follows the focus of the text field below, without taking focus itself.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      child: Builder(
        builder: (context) => builder(
          context,
          _PhoneNetworkBadge(
            controller: controller,
            typing: Focus.of(context).hasFocus,
          ),
        ),
      ),
    );
  }
}

class _PhoneNetworkBadge extends StatelessWidget {
  final TextEditingController controller;
  final bool typing;

  const _PhoneNetworkBadge({required this.controller, required this.typing});

  static const _text = TextStyle(
    fontFamily: 'Century Gothic',
    fontSize: 12,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return ListenableBuilder(
      listenable: Listenable.merge([controller, PhoneNetworks.instance]),
      builder: (context, _) {
        final result = PhoneNetworks.instance.detect(controller.text);
        switch (result.status) {
          case PhoneNetworkStatus.empty:
            return const SizedBox.shrink();
          case PhoneNetworkStatus.incomplete:
            // Left unfinished: show nothing.
            return typing ? _searching(context, l) : const SizedBox.shrink();
          case PhoneNetworkStatus.unknown:
            return _chip(
              l.t('Haujulikani', 'Unknown'),
              const Color(0xFF6B6B6B),
            );
          case PhoneNetworkStatus.known:
            return _chip(result.network!.name, Color(result.network!.color));
        }
      },
    );
  }

  Widget _searching(BuildContext context, LocaleProvider l) {
    final color = context.palette.muted;
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          ),
          const SizedBox(width: 6),
          Text(
            l.t('Inatafuta...', 'Searching...'),
            style: _text.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Text(label, style: _text.copyWith(color: Colors.white)),
        ),
      ),
    );
  }
}
