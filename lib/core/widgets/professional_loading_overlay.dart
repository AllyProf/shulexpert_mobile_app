import 'package:flutter/material.dart';

import 'app_loading.dart';

class ProfessionalLoadingOverlay extends StatelessWidget {
  final String? message;
  final bool visible;

  const ProfessionalLoadingOverlay({
    super.key,
    this.message,
    this.visible = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.55),
          child: Center(child: AppLoadingCard(message: message)),
        ),
      ),
    );
  }
}
