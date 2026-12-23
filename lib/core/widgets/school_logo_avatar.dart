import 'package:flutter/material.dart';

/// Circular avatar for school logo or profile photo.
/// Uses [BoxFit.cover] with top bias so heads/faces stay in frame.
class SchoolLogoAvatar extends StatelessWidget {
  final String? logoUrl;
  final double size;
  final Widget fallback;
  final Color background;
  final Color? borderColor;
  final BoxFit fit;
  final Alignment alignment;

  const SchoolLogoAvatar({
    super.key,
    required this.logoUrl,
    required this.size,
    required this.fallback,
    this.background = Colors.white,
    this.borderColor,
    this.fit = BoxFit.cover,
    // Prefer the upper third of portraits (faces) over dead center crop.
    this.alignment = Alignment.topCenter,
  });

  @override
  Widget build(BuildContext context) {
    final url = (logoUrl ?? '').trim();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: 1.5),
      ),
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              width: size,
              height: size,
              fit: fit,
              alignment: alignment,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}
