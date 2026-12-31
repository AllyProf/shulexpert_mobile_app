import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// White spinner used on top of the dimmed loading overlay.
class AppLoadingCard extends StatelessWidget {
  final String? message;

  const AppLoadingCard({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: message ?? 'Loading',
      child: const SizedBox.square(
        dimension: 36,
        child: CircularProgressIndicator(
          strokeWidth: 4,
          color: Colors.white,
          backgroundColor: Colors.transparent,
        ),
      ),
    );
  }
}

class AppSpinner extends StatelessWidget {
  final double? size;
  final double? strokeWidth;
  final Color? color;
  final Color? trackColor;

  const AppSpinner({
    super.key,
    this.size,
    this.strokeWidth,
    this.color,
    this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        var dim = size ?? 36;
        if (size == null &&
            constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth <= 120 &&
            constraints.maxHeight <= 120) {
          dim = math.min(constraints.maxWidth, constraints.maxHeight);
        }
        return SizedBox.square(
          dimension: dim,
          child: CircularProgressIndicator(
            strokeWidth: strokeWidth ?? (dim < 28 ? 2.5 : 3.5),
            color: color ?? AppColors.primary,
            backgroundColor: trackColor,
          ),
        );
      },
    );
  }
}
