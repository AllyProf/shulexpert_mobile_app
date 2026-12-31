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
  final double? lockRatio;
  final int? outputWidth;
  final int? outputHeight;

  const ImageAdjustPage({
    super.key,
    required this.path,
    this.title = 'Adjust photo',
    this.useLabel = 'Use photo',
    this.cancelLabel = 'Cancel',
    this.lockRatio,
    this.outputWidth,
    this.outputHeight,
  });

  static Future<String?> open(
    BuildContext context, {
    required String path,
    String title = 'Adjust photo',
    String useLabel = 'Use photo',
    String cancelLabel = 'Cancel',
    double? lockRatio,
    int? outputWidth,
    int? outputHeight,
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ImageAdjustPage(
          path: path,
          title: title,
          useLabel: useLabel,
          cancelLabel: cancelLabel,
          lockRatio: lockRatio,
          outputWidth: outputWidth,
          outputHeight: outputHeight,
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
  late double _ratio;
  bool _saving = false;

  static const _ratios = <(String, double)>[
    ('4:3', 4 / 3),
    ('1:1', 1),
    ('3:4', 3 / 4),
    ('16:9', 16 / 9),
  ];

  @override
  void initState() {
    super.initState();
    _ratio = widget.lockRatio ?? 4 / 3;
  }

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
      final frame = boundary.size;
      var pixelRatio = 2.5;
      if (widget.outputWidth != null && frame.width > 0) {
        pixelRatio = widget.outputWidth! / frame.width;
      }
      var image = await boundary.toImage(
        pixelRatio: pixelRatio.clamp(1.0, 8.0),
      );
      final outW = widget.outputWidth;
      final outH = widget.outputHeight;
      if (outW != null &&
          outH != null &&
          (image.width != outW || image.height != outH)) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        paintImage(
          canvas: canvas,
          rect: Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
          image: image,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.high,
        );
        image = await recorder.endRecording().toImage(outW, outH);
      }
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
            if (widget.lockRatio != null &&
                widget.outputWidth != null &&
                widget.outputHeight != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${widget.outputWidth} × ${widget.outputHeight} px',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.lockRatio == null)
                    for (final r in _ratios)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(r.$1),
                          selected: _ratio == r.$2,
                          selectedColor: AppColors.primary,
                          backgroundColor: const Color(0xFF2A2A2A),
                          labelStyle: TextStyle(
                            color:
                                _ratio == r.$2 ? Colors.white : Colors.white70,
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
