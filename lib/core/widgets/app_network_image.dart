import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'skeleton.dart';

/// Fills its parent with a network image and a shimmer while bytes load.
class AppNetworkImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Alignment alignment;

  const AppNetworkImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget placeholder() => ColoredBox(
          color: palette.chip,
          child: const Shimmer(
            child: ColoredBox(
              color: Colors.white,
              child: SizedBox.expand(),
            ),
          ),
        );
    return Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return placeholder();
      },
      errorBuilder: (_, _, _) => ColoredBox(
        color: palette.chip,
        child: const Center(child: Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}
