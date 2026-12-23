import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class AppLoadingCard extends StatelessWidget {
  final String? message;

  const AppLoadingCard({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    final hasMessage = message != null && message!.trim().isNotEmpty;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppSpinner(size: 56),
          if (hasMessage) ...[
            const SizedBox(height: 14),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class AppSpinner extends StatefulWidget {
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

  static const brand = AppColors.primary;
  static const brandTint = Color(0xFFE35D5D);
  static const brandDeep = Color(0xFF4A0000);

  @override
  State<AppSpinner> createState() => _AppSpinnerState();
}

class _AppSpinnerState extends State<AppSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final custom = widget.color;
    final first = custom ?? AppSpinner.brand;
    final second = custom?.withValues(alpha: 0.55) ?? AppSpinner.brandTint;
    final overlap = custom == null ? AppSpinner.brandDeep : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        var dim = widget.size ?? 36;
        if (widget.size == null &&
            constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth <= 120 &&
            constraints.maxHeight <= 120) {
          dim = math.min(constraints.maxWidth, constraints.maxHeight);
        }
        return SizedBox.square(
          dimension: dim,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, _) => CustomPaint(
                painter: _DotsPainter(
                  t: _controller.value,
                  first: first,
                  second: second,
                  overlap: overlap,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DotsPainter extends CustomPainter {
  final double t;
  final Color first;
  final Color second;
  final Color? overlap;

  _DotsPainter({
    required this.t,
    required this.first,
    required this.second,
    required this.overlap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dim = size.shortestSide;
    final center = size.center(Offset.zero);
    final radius = dim * 0.2;
    final travel = dim * 0.19;

    final eased = Curves.easeInOutSine.transform(t);
    final angle = eased * 2 * math.pi;
    final dx = math.cos(angle) * travel;
    final depth = math.sin(angle);

    final a = Offset(center.dx - dx, center.dy);
    final b = Offset(center.dx + dx, center.dy);
    final ra = radius * (1 + 0.14 * depth);
    final rb = radius * (1 - 0.14 * depth);

    final aInFront = depth >= 0;
    void dot(Offset c, double r, Color color) => canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );

    if (aInFront) {
      dot(b, rb, second);
      dot(a, ra, first);
    } else {
      dot(a, ra, first);
      dot(b, rb, second);
    }

    if (overlap != null && (a - b).distance < ra + rb) {
      final shared = Path.combine(
        PathOperation.intersect,
        Path()..addOval(Rect.fromCircle(center: a, radius: ra)),
        Path()..addOval(Rect.fromCircle(center: b, radius: rb)),
      );
      canvas.drawPath(
        shared,
        Paint()
          ..color = overlap!
          ..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter old) =>
      old.t != t ||
      old.first != first ||
      old.second != second ||
      old.overlap != overlap;
}
