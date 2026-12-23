import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_theme.dart';

/// Full-screen crop / adjust editor: pinch to zoom, drag to move, rotate and
/// pick a frame ratio. Returns the path of the adjusted PNG, or null if the
/// user cancels.
class ImageAdjustPage extends StatefulWidget {
  final String path;
  final String title;
  final String useLabel;
  final String cancelLabel;

  const ImageAdjustPage({
    super.key,
    required this.path,
    this.title = 'Adjust photo',
    this.useLabel = 'Use photo',
    this.cancelLabel = 'Cancel',
  });

  static Future<String?> open(
    BuildContext context, {
    required String path,
    String title = 'Adjust photo',
    String useLabel = 'Use photo',
    String cancelLabel = 'Cancel',
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ImageAdjustPage(
          path: path,
          title: title,
          useLabel: useLabel,
          cancelLabel: cancelLabel,
        ),
      ),
    );
  }

  @override
  State<ImageAdjustPage> createState() => _ImageAdjustPageState();
}

class _ImageAdjustPageState extends State<ImageAdjustPage> {
  final _boundaryKey = GlobalKey();
  final _controller = TransformationController();
  int _turns = 0;
  double _ratio = 4 / 3;
  bool _saving = false;

  static const _ratios = <(String, double)>[
    ('4:3', 4 / 3),
    ('1:1', 1),
    ('3:4', 3 / 4),
    ('16:9', 16 / 9),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _controller.value = Matrix4.identity();
      _turns = 0;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final boundary =
          _boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('no data');
      final file = File(
        '${Directory.systemTemp.path}/adjusted_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(data.buffer.asUint8List());
      if (!mounted) return;
      Navigator.of(context).pop(file.path);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width - 32;
    var frameW = width;
    var frameH = width / _ratio;
    final maxH = MediaQuery.of(context).size.height * 0.55;
    if (frameH > maxH) {
      frameH = maxH;
      frameW = frameH * _ratio;
    }

    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111111),
        foregroundColor: Colors.white,
        title: Text(
          widget.title,
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset',
            onPressed: _reset,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SizedBox(
                  width: frameW,
                  height: frameH,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: RepaintBoundary(
                          key: _boundaryKey,
                          child: ColoredBox(
                            color: Colors.white,
                            child: InteractiveViewer(
                              transformationController: _controller,
                              minScale: 0.5,
                              maxScale: 6,
                              boundaryMargin: const EdgeInsets.all(400),
                              child: RotatedBox(
                                quarterTurns: _turns,
                                child: Image.file(
                                  File(widget.path),
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: CustomPaint(painter: _GridPainter()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Pinch to zoom · drag to move',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final r in _ratios)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(r.$1),
                        selected: _ratio == r.$2,
                        selectedColor: AppColors.primary,
                        backgroundColor: const Color(0xFF2A2A2A),
                        labelStyle: TextStyle(
                          color: _ratio == r.$2 ? Colors.white : Colors.white70,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide.none,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _ratio = r.$2),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Rotate',
                    onPressed: () => setState(() => _turns = (_turns + 1) % 4),
                    icon: const Icon(
                      Icons.rotate_90_degrees_cw_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white38),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(widget.cancelLabel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(widget.useLabel),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(Offset.zero & size, border);
    final grid = Paint()
      ..color = Colors.white38
      ..strokeWidth = 0.8;
    for (var i = 1; i < 3; i++) {
      final dx = size.width * i / 3;
      final dy = size.height * i / 3;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), grid);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), grid);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
