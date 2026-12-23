import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'in_app_notifier.dart';

const kToastSuccess = AppColors.success;
const kToastError = Color(0xFF7F1D1D);

OverlayEntry? _successEntry;
OverlayEntry? _toastEntry;
Timer? _toastTimer;

void showSuccessAnimation(BuildContext context) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
      appNavigatorKey.currentState?.overlay;
  if (overlay == null) return;
  _successEntry?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _SuccessPop(
      onDone: () {
        if (_successEntry == entry) _successEntry = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _successEntry = entry;
  overlay.insert(entry);
}

/// Floating toast on the root overlay so it stays above bottom sheets / pickers.
void showAppToast(
  BuildContext context,
  String message, {
  bool error = false,
  bool animate = true,
  Duration? duration,
}) {
  if (message.trim().isEmpty) return;
  if (!error && animate) showSuccessAnimation(context);

  final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
      appNavigatorKey.currentState?.overlay;
  if (overlay == null) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? kToastError : kToastSuccess,
        content: Text(message),
        duration: duration ?? Duration(seconds: error ? 4 : 3),
        margin: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 8 + (MediaQuery.maybePaddingOf(context)?.top ?? 0),
          bottom: MediaQuery.sizeOf(context).height - 140,
        ),
      ),
    );
    return;
  }

  _toastTimer?.cancel();
  final previous = _toastEntry;
  _toastEntry = null;
  if (previous != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (previous.mounted) previous.remove();
    });
  }

  // Capture padding once — avoid MediaQuery dependents on the overlay entry.
  final topPad = MediaQuery.maybePaddingOf(context)?.top ?? 0;
  final showFor = duration ?? Duration(seconds: error ? 4 : 3);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: 16,
      right: 16,
      top: 8 + topPad,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: error ? kToastError : kToastSuccess,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                error
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
  _toastTimer = Timer(showFor, () {
    if (_toastEntry != entry) return;
    _toastEntry = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (entry.mounted) entry.remove();
    });
  });
}

class _SuccessPop extends StatefulWidget {
  final VoidCallback onDone;

  const _SuccessPop({required this.onDone});

  @override
  State<_SuccessPop> createState() => _SuccessPopState();
}

class _SuccessPopState extends State<_SuccessPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final fade = t > 0.88 ? ((1 - t) / 0.12).clamp(0.0, 1.0) : 1.0;
            return Opacity(
              opacity: fade,
              child: SizedBox(
                width: 132,
                height: 132,
                child: CustomPaint(painter: _SuccessPainter(t)),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  final double t;

  _SuccessPainter(this.t);

  static const _brand = AppColors.success;

  static double _seg(double t, double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.width / 2;
    final discR = maxR * 0.78;
    final pop = Curves.elasticOut.transform(_seg(t, 0.0, 0.42));
    final ripple = Curves.easeOutCubic.transform(_seg(t, 0.12, 0.55));
    final tick = Curves.easeInOutCubic.transform(_seg(t, 0.30, 0.58));

    if (ripple > 0 && ripple < 1) {
      canvas.drawCircle(
        center,
        discR + (maxR - discR) * ripple,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - ripple) + 0.5
          ..color = _brand.withValues(alpha: 0.35 * (1 - ripple)),
      );
    }
    if (pop <= 0) return;

    final r = discR * pop;
    canvas.drawCircle(
      center.translate(0, 4),
      r,
      Paint()
        ..color = _brand.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          radius: 1.1,
          colors: [Color(0xFF43A047), _brand, Color(0xFF1B5E20)],
          stops: [0, 0.6, 1],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
    if (tick <= 0) return;

    final s = discR;
    final path = Path()
      ..moveTo(center.dx - s * 0.42, center.dy + s * 0.02)
      ..lineTo(center.dx - s * 0.12, center.dy + s * 0.32)
      ..lineTo(center.dx + s * 0.45, center.dy - s * 0.30);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * tick),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.16
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t;
}
