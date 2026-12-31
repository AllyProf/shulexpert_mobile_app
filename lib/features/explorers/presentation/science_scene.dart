import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';

class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double s) => V3(x * s, y * s, z * s);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  V3 get unit {
    final l = length;
    return l < 1e-9 ? const V3(0, 1, 0) : this * (1 / l);
  }
}

class _Face {
  final V3 a, b, c;
  final Color color;
  const _Face(this.a, this.b, this.c, this.color);
}

class ScienceScene {
  final List<_Face> _faces = [];
  final List<(V3, V3, Color, double)> _lines = [];
  final List<(V3, String)> _labels = [];

  void triangle(V3 a, V3 b, V3 c, Color color) =>
      _faces.add(_Face(a, b, c, color));

  void sphere(V3 center, double radius, Color color, {int detail = 10}) {
    final rings = math.max(4, detail ~/ 2);
    V3 point(int i, int j) {
      final theta = math.pi * i / rings;
      final phi = 2 * math.pi * j / detail;
      return center +
          V3(
                math.sin(theta) * math.cos(phi),
                math.cos(theta),
                math.sin(theta) * math.sin(phi),
              ) *
              radius;
    }

    for (var i = 0; i < rings; i++) {
      for (var j = 0; j < detail; j++) {
        final a = point(i, j), b = point(i, j + 1);
        final c = point(i + 1, j), d = point(i + 1, j + 1);
        if (i > 0) triangle(a, b, c, color);
        if (i < rings - 1) triangle(b, d, c, color);
      }
    }
  }

  void cylinder(
    V3 a,
    V3 b,
    double radius,
    Color color, {
    int sides = 8,
    double? endRadius,
  }) {
    final axis = (b - a).unit;
    final ref = axis.y.abs() < .9 ? const V3(0, 1, 0) : const V3(1, 0, 0);
    final u = axis.cross(ref).unit;
    final v = axis.cross(u).unit;
    final r2 = endRadius ?? radius;
    for (var i = 0; i < sides; i++) {
      final t0 = 2 * math.pi * i / sides;
      final t1 = 2 * math.pi * (i + 1) / sides;
      final n0 = u * math.cos(t0) + v * math.sin(t0);
      final n1 = u * math.cos(t1) + v * math.sin(t1);
      final p0 = a + n0 * radius, p1 = a + n1 * radius;
      final q0 = b + n0 * r2, q1 = b + n1 * r2;
      triangle(p0, p1, q0, color);
      triangle(p1, q1, q0, color);
      triangle(a, p1, p0, color);
      triangle(b, q0, q1, color);
    }
  }

  void box(V3 c, V3 size, Color color) {
    final x = size.x / 2, y = size.y / 2, z = size.z / 2;
    final p = [
      c + V3(-x, -y, -z),
      c + V3(x, -y, -z),
      c + V3(x, y, -z),
      c + V3(-x, y, -z),
      c + V3(-x, -y, z),
      c + V3(x, -y, z),
      c + V3(x, y, z),
      c + V3(-x, y, z),
    ];
    const faces = [
      [0, 1, 2, 3],
      [5, 4, 7, 6],
      [4, 0, 3, 7],
      [1, 5, 6, 2],
      [3, 2, 6, 7],
      [4, 5, 1, 0],
    ];
    for (final f in faces) {
      triangle(p[f[0]], p[f[1]], p[f[2]], color);
      triangle(p[f[0]], p[f[2]], p[f[3]], color);
    }
  }

  void line(V3 a, V3 b, Color color, {double width = 1.5}) =>
      _lines.add((a, b, color, width));

  void curve(List<V3> points, Color color, {double width = 1.5}) {
    for (var i = 0; i + 1 < points.length; i++) {
      line(points[i], points[i + 1], color, width: width);
    }
  }

  void ring(V3 center, double radius, Color color, {String plane = 'xz'}) {
    curve([
      for (var i = 0; i <= 48; i++)
        center +
            (plane == 'xz'
                ? V3(
                    math.cos(i * math.pi / 24) * radius,
                    0,
                    math.sin(i * math.pi / 24) * radius,
                  )
                : plane == 'xy'
                ? V3(
                    math.cos(i * math.pi / 24) * radius,
                    math.sin(i * math.pi / 24) * radius,
                    0,
                  )
                : V3(
                    math.cos(i * math.pi / 24) * radius,
                    math.sin(i * math.pi / 24) * radius * .45,
                    math.sin(i * math.pi / 24) * radius * .89,
                  )),
    ], color);
  }

  void arrow(V3 a, V3 b, Color color) {
    if ((b - a).length < .02) return;
    cylinder(a, b, .018, color, sides: 6);
    final dir = (b - a).unit;
    cylinder(b, b + dir * .13, .065, color, sides: 8, endRadius: .001);
  }

  void label(V3 position, String text) => _labels.add((position, text));

  /// Exports the current experiment as a GLB model for augmented reality.
  Uint8List toGlb() {
    final copy = ScienceScene();
    copy._faces.addAll(_faces);
    for (final l in _lines) {
      if ((l.$2 - l.$1).length > .0001) {
        copy.cylinder(l.$1, l.$2, .008, l.$3, sides: 4);
      }
    }
    final groups = <int, List<_Face>>{};
    for (final f in copy._faces) {
      groups.putIfAbsent(f.color.toARGB32() | 0xFF000000, () => []).add(f);
    }
    final views = <Map<String, dynamic>>[];
    final accessors = <Map<String, dynamic>>[];
    final materials = <Map<String, dynamic>>[];
    final primitives = <Map<String, dynamic>>[];
    final binary = BytesBuilder();
    double linear(double c) =>
        c <= .04045 ? c / 12.92 : math.pow((c + .055) / 1.055, 2.4).toDouble();

    for (final group in groups.entries) {
      final vertices = [
        for (final f in group.value) ...[f.a, f.b, f.c],
      ];
      final data = ByteData(vertices.length * 12);
      final lo = [double.infinity, double.infinity, double.infinity];
      final hi = [
        double.negativeInfinity,
        double.negativeInfinity,
        double.negativeInfinity,
      ];
      for (var i = 0; i < vertices.length; i++) {
        final p = [vertices[i].x, vertices[i].y, vertices[i].z];
        for (var k = 0; k < 3; k++) {
          data.setFloat32(i * 12 + k * 4, p[k], Endian.little);
          lo[k] = math.min(lo[k], p[k]);
          hi[k] = math.max(hi[k], p[k]);
        }
      }
      final index = views.length;
      views.add({
        'buffer': 0,
        'byteOffset': binary.length,
        'byteLength': data.lengthInBytes,
        'target': 34962,
      });
      binary.add(data.buffer.asUint8List());
      accessors.add({
        'bufferView': index,
        'componentType': 5126,
        'count': vertices.length,
        'type': 'VEC3',
        'min': lo,
        'max': hi,
      });
      final c = Color(group.key);
      materials.add({
        'pbrMetallicRoughness': {
          'baseColorFactor': [linear(c.r), linear(c.g), linear(c.b), 1.0],
          'metallicFactor': 0.0,
          'roughnessFactor': 0.7,
        },
        'doubleSided': true,
      });
      primitives.add({
        'attributes': {'POSITION': index},
        'material': index,
        'mode': 4,
      });
    }
    final bin = binary.takeBytes();
    final doc = {
      'asset': {'version': '2.0', 'generator': 'ShuleXpert Science Lab'},
      'scene': 0,
      'scenes': [
        {
          'nodes': [0],
        },
      ],
      'nodes': [
        {
          'mesh': 0,
          'extras': {'part': 'main'},
        },
      ],
      'meshes': [
        {'primitives': primitives},
      ],
      'materials': materials,
      'accessors': accessors,
      'bufferViews': views,
      'buffers': [
        {'byteLength': bin.length},
      ],
    };
    final json = utf8.encode(jsonEncode(doc));
    final jsonLength = (json.length + 3) & ~3;
    final total = 12 + 8 + jsonLength + 8 + bin.length;
    final result = Uint8List(total);
    final header = ByteData.sublistView(result);
    header.setUint32(0, 0x46546C67, Endian.little);
    header.setUint32(4, 2, Endian.little);
    header.setUint32(8, total, Endian.little);
    header.setUint32(12, jsonLength, Endian.little);
    header.setUint32(16, 0x4E4F534A, Endian.little);
    result.setRange(20, 20 + json.length, json);
    result.fillRange(20 + json.length, 20 + jsonLength, 0x20);
    final start = 20 + jsonLength;
    header.setUint32(start, bin.length, Endian.little);
    header.setUint32(start + 4, 0x004E4942, Endian.little);
    result.setRange(start + 8, total, bin);
    return result;
  }
}

class ScienceViewer extends StatefulWidget {
  final ScienceScene Function(double time) buildScene;
  final String title;
  final String arModel;
  final double time;
  final bool playing;
  final VoidCallback onToggle;
  final VoidCallback onReset;
  const ScienceViewer({
    super.key,
    required this.buildScene,
    required this.title,
    required this.arModel,
    required this.time,
    required this.playing,
    required this.onToggle,
    required this.onReset,
  });

  @override
  State<ScienceViewer> createState() => _ScienceViewerState();
}

class _ScienceViewerState extends State<ScienceViewer> {
  double _yaw = -.25;
  double _pitch = .22;
  double _zoom = 1;
  double _startZoom = 1;
  bool _labels = true;

  Future<void> _ar() async {
    try {
      if (widget.playing) widget.onToggle();
      final data = widget.buildScene(widget.time).toGlb();
      await const MethodChannel('shule_xpert/ar').invokeMethod<void>('open', {
        'model': 'assets/models/${widget.arModel}.glb',
        'title': widget.title,
        'hidden': <String>[],
        'data': data,
      });
    } catch (e) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(mt(ctx, 'Uhalisia ulioboreshwa', 'Augmented reality')),
          content: Text(
            e is PlatformException
                ? e.message ?? 'Unable to open augmented reality.'
                : mt(
                    ctx,
                    'Uhalisia ulioboreshwa unapatikana kwenye simu zinazounga mkono.',
                    'Augmented reality is available on supported phones.',
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.buildScene(widget.time);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF101827),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.border, width: .8),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 320,
            width: double.infinity,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (_) => _startZoom = _zoom,
              onScaleUpdate: (d) => setState(() {
                _yaw += d.focalPointDelta.dx * .012;
                _pitch = (_pitch + d.focalPointDelta.dy * .012).clamp(
                  -1.3,
                  1.3,
                );
                if (d.pointerCount > 1) {
                  _zoom = (_startZoom * d.scale).clamp(.6, 2.5);
                }
              }),
              onDoubleTap: () => setState(() {
                _yaw = -.25;
                _pitch = .22;
                _zoom = 1;
              }),
              child: CustomPaint(
                painter: _SciencePainter(scene, _yaw, _pitch, _zoom, _labels),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 8, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: widget.playing
                      ? mt(context, 'Sitisha', 'Pause animation')
                      : mt(context, 'Cheza', 'Play animation'),
                  onPressed: widget.onToggle,
                  icon: Icon(
                    widget.playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                IconButton(
                  tooltip: mt(context, 'Anza upya', 'Restart simulation'),
                  onPressed: () {
                    setState(() {
                      _yaw = -.25;
                      _pitch = .22;
                      _zoom = 1;
                    });
                    widget.onReset();
                  },
                  icon: const Icon(
                    Icons.replay_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
                IconButton(
                  tooltip: mt(context, 'Majina', 'Toggle labels'),
                  onPressed: () => setState(() => _labels = !_labels),
                  icon: Icon(
                    _labels ? Icons.label_rounded : Icons.label_outline_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _ar,
                      icon: const Icon(Icons.view_in_ar_rounded, size: 18),
                      label: Text(
                        mt(context, 'Onyesha AR', 'View in AR'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawFace {
  final Offset a, b, c;
  final double depth;
  final Color color;
  _DrawFace(this.a, this.b, this.c, this.depth, this.color);
}

class _SciencePainter extends CustomPainter {
  final ScienceScene scene;
  final double yaw, pitch, zoom;
  final bool labels;
  _SciencePainter(this.scene, this.yaw, this.pitch, this.zoom, this.labels);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [Color(0xFF0B1324), Color(0xFF1C2D46)],
        ),
    );
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final scale = math.min(size.width, size.height) * .31 * zoom;
    final center = Offset(size.width / 2, size.height / 2);

    V3 rotate(V3 p) {
      final x = cy * p.x + sy * p.z;
      final z = -sy * p.x + cy * p.z;
      return V3(x, cp * p.y - sp * z, sp * p.y + cp * z);
    }

    Offset project(V3 p) {
      final perspective = 6 / math.max(1, 6 - p.z);
      return Offset(
        center.dx + p.x * scale * perspective,
        center.dy - p.y * scale * perspective,
      );
    }

    Offset screen(V3 p) => project(rotate(p));

    final faces = <_DrawFace>[];
    const light = V3(-.35, .5, .79);
    for (final f in scene._faces) {
      final a = rotate(f.a), b = rotate(f.b), c = rotate(f.c);
      var n = (b - a).cross(c - a);
      if (n.length < 1e-10) continue;
      n = n.unit;
      if (n.z < 0) n = n * -1;
      final intensity = .55 + .45 * math.max(0, n.dot(light.unit));
      final color = Color.from(
        alpha: 1,
        red: f.color.r * intensity,
        green: f.color.g * intensity,
        blue: f.color.b * intensity,
      );
      void addFace(V3 p, V3 q, V3 r, int depth) {
        final pq = (p - q).length;
        final qr = (q - r).length;
        final rp = (r - p).length;
        final longest = math.max(pq, math.max(qr, rp));
        if (longest > .5 && depth < 6) {
          if (pq >= qr && pq >= rp) {
            final m = (p + q) * .5;
            addFace(p, m, r, depth + 1);
            addFace(m, q, r, depth + 1);
          } else if (qr >= rp) {
            final m = (q + r) * .5;
            addFace(p, q, m, depth + 1);
            addFace(p, m, r, depth + 1);
          } else {
            final m = (r + p) * .5;
            addFace(p, q, m, depth + 1);
            addFace(m, q, r, depth + 1);
          }
          return;
        }
        faces.add(
          _DrawFace(
            project(p),
            project(q),
            project(r),
            (p.z + q.z + r.z) / 3,
            color,
          ),
        );
      }

      addFace(a, b, c, 0);
    }
    faces.sort((a, b) => a.depth.compareTo(b.depth));

    void drawLines(bool front) {
      for (final l in scene._lines) {
        final a = rotate(l.$1), b = rotate(l.$2);
        final isFront = (a.z + b.z) / 2 >= 0;
        if (isFront != front) continue;
        canvas.drawLine(
          project(a),
          project(b),
          Paint()
            ..color = l.$3
            ..strokeWidth = l.$4
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    drawLines(false);
    if (faces.isNotEmpty) {
      final positions = Float32List(faces.length * 6);
      final colors = Int32List(faces.length * 3);
      for (var i = 0; i < faces.length; i++) {
        final f = faces[i];
        positions.setAll(i * 6, [
          f.a.dx,
          f.a.dy,
          f.b.dx,
          f.b.dy,
          f.c.dx,
          f.c.dy,
        ]);
        colors.fillRange(i * 3, i * 3 + 3, f.color.toARGB32());
      }
      final vertices = ui.Vertices.raw(
        ui.VertexMode.triangles,
        positions,
        colors: colors,
      );
      canvas.drawVertices(
        vertices,
        BlendMode.dst,
        Paint()..color = Colors.white,
      );
      vertices.dispose();
    }
    drawLines(true);

    if (labels) {
      final occupied = <Rect>[];
      for (final l in scene._labels) {
        final point = screen(l.$1);
        final tp = TextPainter(
          text: TextSpan(
            text: l.$2,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final w = tp.width + 10, h = tp.height + 6;
        final rect = Rect.fromLTWH(
          (point.dx - w / 2).clamp(2.0, math.max(2.0, size.width - w - 2)),
          (point.dy - h - 6).clamp(2.0, math.max(2.0, size.height - h - 2)),
          w,
          h,
        );
        if (!occupied.any((o) => o.overlaps(rect))) {
          occupied.add(rect);
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(5)),
            Paint()..color = const Color(0xCC0B1324),
          );
          tp.paint(canvas, Offset(rect.left + 5, rect.top + 3));
        }
        tp.dispose();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SciencePainter oldDelegate) => true;
}
