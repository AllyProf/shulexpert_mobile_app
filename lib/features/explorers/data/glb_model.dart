import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

class GlbTriangle {
  final String part;
  final Float64List v;
  final int r, g, b;
  GlbTriangle(this.part, this.v, this.r, this.g, this.b);
}

class GlbPart {
  final List<double> lo;
  final List<double> hi;
  GlbPart(this.lo, this.hi);

  List<double> get center => [for (var i = 0; i < 3; i++) (lo[i] + hi[i]) / 2];
}

class GlbModel {
  final List<GlbTriangle> triangles;
  final double radius;
  final List<double> origin;
  final double scale;
  GlbModel(
    this.triangles,
    this.radius, {
    this.origin = const [0, 0, 0],
    this.scale = 1,
  });

  late final Map<String, GlbPart> parts = _parts();

  Map<String, GlbPart> _parts() {
    final result = <String, GlbPart>{};
    for (final t in triangles) {
      final p = result.putIfAbsent(
        t.part,
        () => GlbPart(
          [double.infinity, double.infinity, double.infinity],
          [
            double.negativeInfinity,
            double.negativeInfinity,
            double.negativeInfinity,
          ],
        ),
      );
      for (var i = 0; i < 9; i++) {
        final a = i % 3;
        p.lo[a] = math.min(p.lo[a], t.v[i]);
        p.hi[a] = math.max(p.hi[a], t.v[i]);
      }
    }
    return result;
  }

  /// Converts Blender coordinates (Z-up) into normalized model coordinates.
  List<double> fromBlender(double x, double y, double z) {
    final g = [x, z, -y];
    return [for (var i = 0; i < 3; i++) (g[i] - origin[i]) * scale];
  }

  List<double> toBlender(double x, double y, double z) {
    final gx = x / scale + origin[0];
    final gy = y / scale + origin[1];
    final gz = z / scale + origin[2];
    return [gx, -gz, gy];
  }

  static final Map<String, Future<GlbModel>> _cache = {};

  static Future<GlbModel> load(String name) {
    return _cache.putIfAbsent(name, () async {
      try {
        final data = await rootBundle.load('assets/models/$name.glb');
        return parse(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } catch (_) {
        _cache.remove(name);
        rethrow;
      }
    });
  }

  static int _srgb(num linear) {
    final v = linear.toDouble().clamp(0.0, 1.0);
    final s = v <= 0.0031308 ? v * 12.92 : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
    return (s * 255).round().clamp(0, 255);
  }

  static GlbModel parse(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    if (bytes.length < 20 ||
        data.getUint32(0, Endian.little) != 0x46546C67 ||
        data.getUint32(4, Endian.little) != 2) {
      throw const FormatException('Invalid GLB model');
    }
    Map<String, dynamic>? json;
    var binaryStart = 0;
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final length = data.getUint32(offset, Endian.little);
      final type = data.getUint32(offset + 4, Endian.little);
      final start = offset + 8;
      if (start + length > bytes.length) {
        throw const FormatException('Truncated GLB model');
      }
      if (type == 0x4E4F534A) {
        json = jsonDecode(
          utf8.decode(bytes.sublist(start, start + length)),
        ) as Map<String, dynamic>;
      } else if (type == 0x004E4942) {
        binaryStart = start;
      }
      offset = start + length;
    }
    if (json == null) throw const FormatException('Missing GLB description');
    final doc = json;
    final accessors = doc['accessors'] as List;
    final views = doc['bufferViews'] as List;
    final meshes = doc['meshes'] as List;
    final materials = (doc['materials'] as List?) ?? [];
    final nodes = (doc['nodes'] as List?) ?? [];

    List<num> read(int index) {
      final a = accessors[index] as Map;
      final view = views[a['bufferView'] as int] as Map;
      final components = switch (a['type']) {
        'SCALAR' => 1,
        'VEC2' => 2,
        'VEC3' => 3,
        'VEC4' => 4,
        _ => throw const FormatException('Unsupported GLB accessor'),
      };
      final type = a['componentType'] as int;
      final size = switch (type) {
        5121 => 1,
        5123 => 2,
        5125 || 5126 => 4,
        _ => throw const FormatException('Unsupported GLB component'),
      };
      final start =
          binaryStart +
          ((view['byteOffset'] as int?) ?? 0) +
          ((a['byteOffset'] as int?) ?? 0);
      final stride = (view['byteStride'] as int?) ?? components * size;
      final count = a['count'] as int;
      final result = List<num>.filled(count * components, 0);
      for (var i = 0; i < count; i++) {
        for (var j = 0; j < components; j++) {
          final p = start + i * stride + j * size;
          result[i * components + j] = switch (type) {
            5121 => data.getUint8(p),
            5123 => data.getUint16(p, Endian.little),
            5125 => data.getUint32(p, Endian.little),
            _ => data.getFloat32(p, Endian.little),
          };
        }
      }
      return result;
    }

    List<double> multiply(List<double> a, List<double> b) {
      final out = List<double>.filled(16, 0);
      for (var c = 0; c < 4; c++) {
        for (var r = 0; r < 4; r++) {
          for (var k = 0; k < 4; k++) {
            out[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k];
          }
        }
      }
      return out;
    }

    List<double> local(Map node) {
      if (node['matrix'] != null) {
        return [for (final n in node['matrix'] as List) (n as num).toDouble()];
      }
      final t = (node['translation'] as List?) ?? [0, 0, 0];
      final q = (node['rotation'] as List?) ?? [0, 0, 0, 1];
      final s = (node['scale'] as List?) ?? [1, 1, 1];
      final x = (q[0] as num).toDouble(), y = (q[1] as num).toDouble();
      final z = (q[2] as num).toDouble(), w = (q[3] as num).toDouble();
      final sx = (s[0] as num).toDouble(), sy = (s[1] as num).toDouble();
      final sz = (s[2] as num).toDouble();
      return [
        (1 - 2 * (y * y + z * z)) * sx,
        (2 * (x * y + z * w)) * sx,
        (2 * (x * z - y * w)) * sx,
        0,
        (2 * (x * y - z * w)) * sy,
        (1 - 2 * (x * x + z * z)) * sy,
        (2 * (y * z + x * w)) * sy,
        0,
        (2 * (x * z + y * w)) * sz,
        (2 * (y * z - x * w)) * sz,
        (1 - 2 * (x * x + y * y)) * sz,
        0,
        (t[0] as num).toDouble(),
        (t[1] as num).toDouble(),
        (t[2] as num).toDouble(),
        1,
      ];
    }

    final triangles = <GlbTriangle>[];
    void visit(int index, List<double> parent) {
      final node = nodes[index] as Map;
      final m = multiply(parent, local(node));
      if (node['mesh'] != null) {
        final mesh = meshes[node['mesh'] as int] as Map;
        final extras = node['extras'] as Map?;
        final part = '${extras?['part'] ?? node['name'] ?? 'main'}';
        for (final primitive in mesh['primitives'] as List) {
          final p = primitive as Map;
          if ((p['mode'] ?? 4) != 4) {
            throw const FormatException('Unsupported GLB primitive');
          }
          final positions = read((p['attributes'] as Map)['POSITION'] as int);
          final indices = p['indices'] != null
              ? read(p['indices'] as int)
              : List<num>.generate(positions.length ~/ 3, (i) => i);
          List color = [0.7, 0.7, 0.7, 1];
          if (p['material'] != null) {
            final mat = materials[p['material'] as int] as Map;
            color =
                ((mat['pbrMetallicRoughness'] as Map?)?['baseColorFactor']
                    as List?) ??
                color;
          }
          final r = _srgb(color[0] as num);
          final g = _srgb(color[1] as num);
          final b = _srgb(color[2] as num);
          for (var i = 0; i + 2 < indices.length; i += 3) {
            final v = Float64List(9);
            for (var k = 0; k < 3; k++) {
              final at = indices[i + k].toInt() * 3;
              final x = positions[at], y = positions[at + 1];
              final z = positions[at + 2];
              v[k * 3] = m[0] * x + m[4] * y + m[8] * z + m[12];
              v[k * 3 + 1] = m[1] * x + m[5] * y + m[9] * z + m[13];
              v[k * 3 + 2] = m[2] * x + m[6] * y + m[10] * z + m[14];
            }
            triangles.add(GlbTriangle(part, v, r, g, b));
          }
        }
      }
      for (final child in (node['children'] as List?) ?? []) {
        visit(child as int, m);
      }
    }

    final identity = <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
    final scenes = doc['scenes'] as List;
    final scene = scenes[(doc['scene'] as int?) ?? 0] as Map;
    for (final node in scene['nodes'] as List) {
      visit(node as int, identity);
    }
    if (triangles.isEmpty) throw const FormatException('Empty GLB model');

    final lo = [double.infinity, double.infinity, double.infinity];
    final hi = [
      double.negativeInfinity,
      double.negativeInfinity,
      double.negativeInfinity,
    ];
    for (final t in triangles) {
      for (var i = 0; i < 9; i++) {
        lo[i % 3] = math.min(lo[i % 3], t.v[i]);
        hi[i % 3] = math.max(hi[i % 3], t.v[i]);
      }
    }
    final extent = [for (var i = 0; i < 3; i++) hi[i] - lo[i]].reduce(math.max);
    final scale = extent == 0 ? 1.0 : 2 / extent;
    for (final t in triangles) {
      for (var i = 0; i < 9; i++) {
        final axis = i % 3;
        t.v[i] = (t.v[i] - (lo[axis] + hi[axis]) / 2) * scale;
      }
    }
    var radiusSquared = 0.0;
    for (final t in triangles) {
      for (var k = 0; k < 9; k += 3) {
        final x = t.v[k], y = t.v[k + 1], z = t.v[k + 2];
        radiusSquared = math.max(radiusSquared, x * x + y * y + z * z);
      }
    }
    return GlbModel(
      triangles,
      math.sqrt(radiusSquared),
      origin: [for (var i = 0; i < 3; i++) (lo[i] + hi[i]) / 2],
      scale: scale,
    );
  }
}
