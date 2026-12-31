import 'package:flutter/material.dart';

import '../api/app_busy.dart';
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
    return Positioned.fill(child: _LoadingScrim(message: message));
  }
}

/// Covers the whole app while [AppBusy] reports work in progress.
class AppBusyOverlay extends StatelessWidget {
  final Widget child;

  const AppBusyOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        ValueListenableBuilder<bool>(
          valueListenable: AppBusy.active,
          builder: (_, busy, _) =>
              busy ? const _LoadingScrim() : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _LoadingScrim extends StatelessWidget {
  final String? message;

  const _LoadingScrim({this.message});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ModalBarrier(
          dismissible: false,
          color: Colors.black.withValues(alpha: 0.5),
        ),
        Center(child: AppLoadingCard(message: message)),
      ],
    );
  }
}
