import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Animated shimmer sweep used by all skeleton placeholders.
class Shimmer extends StatefulWidget {
  final Widget child;
  const Shimmer({super.key, required this.child});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF2A2A2E) : const Color(0xFFE9EAEE);
    final shine = dark ? const Color(0xFF3A3A40) : const Color(0xFFF7F8FA);
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.5 + t * 3, -0.3),
            end: Alignment(-0.5 + t * 3, 0.3),
            colors: [base, shine, base],
            stops: const [0.1, 0.5, 0.9],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({super.key, this.width, this.height = 12, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A2A2E) : const Color(0xFFE9EAEE),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// One placeholder card shaped like [AppListCard].
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: const Row(
        children: [
          SkeletonBox(width: 52, height: 52, radius: 14),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 14, width: 150),
                SizedBox(height: 9),
                SkeletonBox(height: 11),
                SizedBox(height: 9),
                SkeletonBox(height: 11, width: 90),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lazy-loading placeholder list shown while data is on its way.
class SkeletonList extends StatelessWidget {
  final int count;
  final EdgeInsets padding;

  const SkeletonList({
    super.key,
    this.count = 6,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16),
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Shimmer(
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            padding: padding,
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, _) => const SkeletonCard(),
          ),
        ),
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: LinearProgressIndicator(
            minHeight: 2,
            color: AppColors.primary,
            backgroundColor: Colors.transparent,
          ),
        ),
      ],
    );
  }
}
