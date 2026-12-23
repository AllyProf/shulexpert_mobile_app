import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Gives any card a soft press-in animation, a light haptic tap and a
/// fade/slide entrance so lists feel alive instead of static.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool animateIn;
  final Duration delay;

  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.animateIn = true,
    this.delay = Duration.zero,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    if (!widget.animateIn) {
      _shown = true;
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) setState(() => _shown = true);
      });
    }
  }

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.06),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: widget.onTap != null ? (_) => _set(true) : null,
            onTapCancel: widget.onTap != null ? () => _set(false) : null,
            onTapUp: widget.onTap != null ? (_) => _set(false) : null,
            onTap: widget.onTap != null
                ? () {
                    HapticFeedback.selectionClick();
                    widget.onTap!();
                  }
                : null,
            onLongPress: widget.onLongPress != null
                ? () {
                    HapticFeedback.mediumImpact();
                    widget.onLongPress!();
                  }
                : null,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Thin, soft horizontal rule used inside cards and sheets.
class AppDivider extends StatelessWidget {
  final double indent;
  final double endIndent;
  final EdgeInsetsGeometry margin;

  const AppDivider({
    super.key,
    this.indent = 0,
    this.endIndent = 0,
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Padding(
        padding: EdgeInsets.only(left: indent, right: endIndent),
        child: Container(height: 0.8, color: context.palette.divider),
      ),
    );
  }
}
