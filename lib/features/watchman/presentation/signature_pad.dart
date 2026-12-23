import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';

/// Wins the gesture arena so parent bottom-sheets don't scroll while signing.
class _EagerPanGestureRecognizer extends PanGestureRecognizer {
  @override
  void rejectGesture(int pointer) {
    acceptGesture(pointer);
  }
}

/// Ink signature → PNG data-URL.
class SignaturePad extends StatefulWidget {
  final ValueChanged<String?>? onChanged;
  const SignaturePad({super.key, this.onChanged});

  @override
  State<SignaturePad> createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  final _points = <Offset?>[];
  final _boundaryKey = GlobalKey();

  bool get hasInk => _points.any((p) => p != null);

  void clear() {
    setState(() => _points.clear());
    widget.onChanged?.call(null);
  }

  Future<String?> toDataUrl() async {
    if (!hasInk) return null;
    final boundary =
        _boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;
    final b64 = base64Encode(bytes.buffer.asUint8List());
    return 'data:image/png;base64,$b64';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.t('Sahihi', 'Signature'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.muted,
                ),
              ),
            ),
            TextButton(
              onPressed: hasInk ? clear : null,
              child: Text(l.t('Futa', 'Clear')),
            ),
          ],
        ),
        const SizedBox(height: 4),
        RepaintBoundary(
          key: _boundaryKey,
          child: Container(
            height: 160,
            width: double.infinity,
            decoration: BoxDecoration(
              color: palette.chip,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _EagerPanGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<_EagerPanGestureRecognizer>(
                  _EagerPanGestureRecognizer.new,
                  (instance) {
                    instance
                      ..onStart = (d) {
                        setState(() => _points.add(d.localPosition));
                        widget.onChanged?.call('pending');
                      }
                      ..onUpdate = (d) {
                        setState(() => _points.add(d.localPosition));
                      }
                      ..onEnd = (_) {
                        setState(() => _points.add(null));
                      }
                      ..onCancel = () {
                        setState(() => _points.add(null));
                      };
                  },
                ),
              },
              child: CustomPaint(
                painter: _SigPainter(_points, palette.text),
                child: !hasInk
                    ? Center(
                        child: Text(
                          l.t('Chora sahihi hapa', 'Draw signature here'),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            color: palette.muted,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SigPainter extends CustomPainter {
  final List<Offset?> points;
  final Color inkColor;
  _SigPainter(this.points, this.inkColor);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = inkColor
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      if (a != null && b != null) canvas.drawLine(a, b, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SigPainter old) => true;
}
