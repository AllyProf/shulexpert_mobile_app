import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';
import '../data/glb_model.dart';
import '../data/simulation.dart';
import 'narration.dart';

class ModelViewer extends StatefulWidget {
  final String model;
  final String title;
  final Set<String> hidden;
  final double height;
  final bool dark;
  final ValueChanged<String>? onPartTap;
  final VoidCallback? onTourComplete;
  final bool autoPlay;
  final List<SceneLabel>? labels;
  final ValueChanged<bool>? onPlayingChanged;

  const ModelViewer({
    super.key,
    required this.model,
    required this.title,
    this.hidden = const {},
    this.height = 320,
    this.dark = false,
    this.onPartTap,
    this.onTourComplete,
    this.autoPlay = false,
    this.labels,
    this.onPlayingChanged,
  });

  @override
  State<ModelViewer> createState() => _ModelViewerState();
}

class _ModelViewerState extends State<ModelViewer> {
  late Future<GlbModel> _model;
  GlbModel? _loaded;
  double _yaw = 0;
  double _pitch = 0.25;
  double _zoom = 1;
  double _startZoom = 1;
  Timer? _timer;
  bool _autoRotate = false;
  bool _playing = false;
  bool _guided = true;
  bool _showLabels = false;
  bool _voice = false;
  bool _manual = false;
  double _time = 0;
  double _stepTime = 0;
  double _speed = 1;
  int _label = 0;
  bool _openingAr = false;
  _ModelPainter? _painter;

  SceneSimulation get _simulation => simulationFor(widget.model);

  List<SceneLabel> get _labels {
    final all = widget.labels ?? _simulation.labels;
    return [
      for (final l in all)
        if (l.part == null || !widget.hidden.contains(l.part))
          if (!(widget.model == 'climate' &&
              l.title == 'Emissions' &&
              widget.hidden.contains('pollution')))
            l,
    ];
  }

  double get _initialPitch {
    if (widget.model == 'solar_system' || widget.model == 'galaxy') return 0.9;
    if (widget.model.startsWith('flag_')) return 0;
    return 0.25;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _pitch = _initialPitch;
    if (widget.autoPlay) {
      _playing = true;
      _showLabels = true;
      _ensureTimer();
    }
  }

  void _load() {
    final name = widget.model;
    _loaded = null;
    _model = GlbModel.load(name);
    _model.then((m) {
      if (mounted && widget.model == name) _loaded = m;
    }, onError: (Object _) {});
  }

  @override
  void didUpdateWidget(covariant ModelViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model) {
      _load();
      _reset();
      _label = 0;
      _stepTime = 0;
      _time = 0;
    } else if (oldWidget.title != widget.title) {
      _label = 0;
      _stepTime = 0;
    }
    if (widget.autoPlay && !oldWidget.autoPlay && !_playing) {
      _playing = true;
      _showLabels = true;
      _ensureTimer();
    }
  }

  void _reset() {
    _yaw = 0;
    _pitch = _initialPitch;
    _zoom = 1;
  }

  void _ensureTimer() {
    if (!_playing && !_autoRotate) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      if (_autoRotate) _yaw += 0.025;
      if (!_playing) return;
      const dt = 0.05;
      _time += dt * _speed;
      _stepTime += dt * _speed;
      final labels = _labels;
      if (labels.isNotEmpty) {
        if (_label >= labels.length) _label = 0;
        if (_stepTime >= 4.5) {
          _stepTime = 0;
          if (_label == labels.length - 1 && widget.onTourComplete != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _playing) widget.onTourComplete?.call();
            });
          }
          _label = (_label + 1) % labels.length;
          _manual = false;
          _speak();
        }
        if (_guided && !_manual && !_autoRotate) _follow(labels[_label]);
      }
      final effect = _simulation.effect;
      if (!_manual &&
          (effect == SceneEffect.space) &&
          (!_guided || labels.isEmpty)) {
        _yaw += .012 * _speed;
      }
    });
  }

  void _follow(SceneLabel label) {
    final model = _loaded;
    if (model == null) return;
    var p = label.locate(model);
    if (p == null) return;
    final effect = _simulation.effect;
    if (effect == SceneEffect.solar && label.part != null) {
      final out = List<double>.filled(3, 0);
      animateVertex(model, effect, label.part!, p[0], p[1], p[2], _time, out);
      p = out;
    }
    double targetYaw;
    double targetPitch;
    double targetZoom = 1;
    final horizontal = math.sqrt(p[0] * p[0] + p[2] * p[2]);

    switch (effect) {
      case SceneEffect.solar:
        targetYaw = math.sin(_time * .15) * .35;
        targetPitch = .9;
      case SceneEffect.flag:
        targetYaw = math.sin(_time * .5) * .25;
        targetPitch = 0;
      case SceneEffect.space:
        if (widget.model == 'galaxy') {
          targetYaw = _time * .18;
          targetPitch = .9;
        } else {
          targetYaw = horizontal < .08 ? _yaw : math.atan2(-p[0], p[2]);
          targetPitch = math.atan2(p[1], math.max(horizontal, .001)) * .75;
          targetZoom = 1.05;
        }
      case SceneEffect.body:
      case SceneEffect.heart:
      case SceneEffect.lungs:
      case SceneEffect.brain:
      case SceneEffect.digestion:
        targetYaw = horizontal < .08
            ? 0
            : (math.atan2(-p[0], p[2]) * .8).clamp(-math.pi, math.pi);
        if (label.part == 'kidneys') targetYaw = math.pi;
        targetPitch = .12;
        targetZoom = 1.12;
      default:
        final a = horizontal < .08 ? 0.0 : math.atan2(-p[0], p[2]);
        targetYaw = a * .65;
        targetPitch = .38;
        targetZoom = 1.08;
    }
    var delta = (targetYaw - _yaw) % (2 * math.pi);
    if (delta > math.pi) delta -= 2 * math.pi;
    if (delta < -math.pi) delta += 2 * math.pi;
    final k = (.09 * _speed).clamp(0.0, .3);
    _yaw += delta * k;
    _pitch += (targetPitch.clamp(-1.3, 1.3) - _pitch) * k;
    _zoom += (targetZoom - _zoom) * k;
  }

  void _speak() {
    if (!_voice) return;
    final labels = _labels;
    if (labels.isEmpty) return;
    final l = labels[_label.clamp(0, labels.length - 1)];
    ExplorerNarration.speak('${l.title}. ${l.description}');
  }

  void _setPlaying(bool value) {
    setState(() {
      _playing = value;
      if (value) {
        _showLabels = true;
        _manual = false;
        _speak();
      } else {
        ExplorerNarration.stop();
      }
      _ensureTimer();
    });
    widget.onPlayingChanged?.call(value);
  }

  void _toggleRotation() {
    setState(() {
      _autoRotate = !_autoRotate;
      _ensureTimer();
    });
  }

  void _go(int delta) {
    final labels = _labels;
    if (labels.isEmpty) return;
    setState(() {
      _label = (_label + delta) % labels.length;
      if (_label < 0) _label += labels.length;
      _stepTime = 0;
      _manual = false;
      _showLabels = true;
      if (!_playing) {
        // Move directly to the selected label when the animation is paused.
        for (var i = 0; i < 80; i++) {
          _follow(labels[_label]);
        }
      }
    });
    _speak();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_voice) ExplorerNarration.stop();
    super.dispose();
  }

  Future<void> _openAr() async {
    if (_playing) _setPlaying(false);
    setState(() => _openingAr = true);
    try {
      await const MethodChannel('shule_xpert/ar').invokeMethod<void>('open', {
        'model': 'assets/models/${widget.model}.glb',
        'title': widget.title,
        'hidden': widget.hidden.toList(),
      });
    } on PlatformException catch (e) {
      if (mounted) _message(e.message ?? 'Unable to open augmented reality.');
    } on MissingPluginException {
      if (mounted) {
        _message(
          mt(
            context,
            'Uhalisia ulioboreshwa unapatikana kwenye simu za Android na iPhone zinazounga mkono.',
            'Augmented reality is available on supported Android phones and iPhones.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingAr = false);
    }
  }

  void _message(String message) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(mt(ctx, 'Uhalisia ulioboreshwa', 'Augmented reality')),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = widget.dark ? Colors.white : p.text;
    final labels = _labels;
    final active = labels.isEmpty ? 0 : _label.clamp(0, labels.length - 1);
    final immersive = _playing || _time > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: widget.dark ? const Color(0xFF101827) : p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SizedBox(
            height: widget.height,
            width: double.infinity,
            child: FutureBuilder<GlbModel>(
              future: _model,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      mt(
                        context,
                        'Modeli haikufunguka',
                        'Unable to load model',
                      ),
                      style: mathText(context, color: fg),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                _loaded = snapshot.data;
                _painter = _ModelPainter(
                  model: snapshot.data!,
                  yaw: _yaw,
                  pitch: _pitch,
                  zoom: _zoom,
                  hidden: widget.hidden,
                  time: _time,
                  simulation: _simulation,
                  labels: _showLabels ? labels : const [],
                  active: active,
                  immersive: immersive,
                  dark: widget.dark,
                );
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (_) {
                    _startZoom = _zoom;
                    _manual = true;
                  },
                  onScaleUpdate: (d) => setState(() {
                    _yaw += d.focalPointDelta.dx * 0.012;
                    _pitch = (_pitch + d.focalPointDelta.dy * 0.012).clamp(
                      -1.4,
                      1.4,
                    );
                    if (d.pointerCount > 1) {
                      _zoom = (_startZoom * d.scale).clamp(0.5, 3.0);
                    }
                  }),
                  onDoubleTap: () => setState(() {
                    _reset();
                    _manual = true;
                  }),
                  onTapUp: (d) {
                    final label = _painter?.hitLabel(d.localPosition);
                    if (label != null) {
                      _go(label - active);
                      return;
                    }
                    final part = _painter?.hit(d.localPosition);
                    if (part != null) widget.onPartTap?.call(part);
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _painter,
                          size: Size.infinite,
                        ),
                      ),
                      Positioned(
                        top: 10,
                        left: 10,
                        right: 10,
                        child: IgnorePointer(
                          child: Row(
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xCC101827),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    widget.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Century Gothic',
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: LayoutBuilder(
              builder: (context, constraints) => FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.max(constraints.maxWidth, 330),
                  child: _controls(context, fg),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 6, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: widget.dark
                                ? Colors.white
                                : mathAccent(context),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          onPressed: () => _setPlaying(!_playing),
                          icon: Icon(
                            _playing
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_fill_rounded,
                            size: 25,
                          ),
                          label: Text(
                            _playing
                                ? mt(context, 'Sitisha', 'Pause animation')
                                : mt(
                                    context,
                                    'Cheza uhuishaji',
                                    'Play animation',
                                  ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _showLabels
                          ? mt(context, 'Ficha majina', 'Hide labels')
                          : mt(context, 'Onyesha majina', 'Show labels'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          setState(() => _showLabels = !_showLabels),
                      icon: Icon(
                        _showLabels
                            ? Icons.label_rounded
                            : Icons.label_outline_rounded,
                        color: fg,
                        size: 20,
                      ),
                    ),
                    IconButton(
                      tooltip: _voice
                          ? mt(context, 'Zima sauti', 'Turn narration off')
                          : mt(context, 'Washa sauti', 'Turn narration on'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() => _voice = !_voice);
                        if (_voice) {
                          setState(() => _showLabels = true);
                          _speak();
                        } else {
                          ExplorerNarration.stop();
                        }
                      },
                      icon: Icon(
                        _voice
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_outlined,
                        color: fg,
                        size: 20,
                      ),
                    ),
                    PopupMenuButton<double>(
                      tooltip: mt(context, 'Kasi', 'Animation speed'),
                      initialValue: _speed,
                      onSelected: (v) => setState(() => _speed = v),
                      itemBuilder: (_) => [
                        for (final v in const [.5, 1.0, 1.5, 2.0])
                          PopupMenuItem(value: v, child: Text('$v×')),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          '$_speed×',
                          style: mathText(context, size: 12, color: fg),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_showLabels && labels.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(right: 4, top: 2),
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
                    decoration: BoxDecoration(
                      color: widget.dark
                          ? Colors.white.withValues(alpha: .07)
                          : p.chip,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${active + 1}/${labels.length} · ${labels[active].title}',
                                style: mathText(
                                  context,
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: mt(context, 'Nyuma', 'Previous label'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _go(-1),
                              icon: Icon(Icons.chevron_left_rounded, color: fg),
                            ),
                            IconButton(
                              tooltip: mt(context, 'Endelea', 'Next label'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _go(1),
                              icon: Icon(
                                Icons.chevron_right_rounded,
                                color: fg,
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            _description(labels[active]),
                            style: mathText(
                              context,
                              size: 12,
                              weight: FontWeight.w500,
                              color: widget.dark ? Colors.white70 : p.text,
                            ),
                          ),
                        ),
                        if (_playing)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, right: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: LinearProgressIndicator(
                                    value: (_stepTime / 4.5).clamp(0.0, 1.0),
                                    minHeight: 3,
                                    color: AppColors.primary,
                                    backgroundColor: fg.withValues(alpha: .12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  onTap: () => setState(() {
                                    _guided = !_guided;
                                    _manual = false;
                                  }),
                                  child: Text(
                                    _guided
                                        ? mt(
                                            context,
                                            'Kamera inafuata',
                                            'Following camera',
                                          )
                                        : mt(
                                            context,
                                            'Kamera huru',
                                            'Free camera',
                                          ),
                                    style: mathText(
                                      context,
                                      size: 10.5,
                                      color: fg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _description(SceneLabel label) {
    final effect = _simulation.effect;
    if (_playing && effect == SceneEffect.lungs) {
      final inhaling = math.cos(_time * 1.8) >= 0;
      return '${inhaling ? 'Breathing in. ' : 'Breathing out. '}${label.description}';
    }
    return label.description;
  }

  Widget _controls(BuildContext context, Color fg) {
    return Row(
      children: [
        IconButton(
          tooltip: mt(context, 'Punguza', 'Zoom out'),
          onPressed: () => setState(() {
            _zoom = (_zoom - 0.2).clamp(0.5, 3.0);
            _manual = true;
          }),
          icon: Icon(Icons.remove_rounded, color: fg, size: 20),
        ),
        IconButton(
          tooltip: mt(context, 'Kuza', 'Zoom in'),
          onPressed: () => setState(() {
            _zoom = (_zoom + 0.2).clamp(0.5, 3.0);
            _manual = true;
          }),
          icon: Icon(Icons.add_rounded, color: fg, size: 20),
        ),
        IconButton(
          tooltip: !_autoRotate
              ? mt(context, 'Zungusha', 'Auto rotate')
              : mt(context, 'Simamisha', 'Stop rotation'),
          onPressed: _toggleRotation,
          icon: Icon(
            !_autoRotate ? Icons.threed_rotation_rounded : Icons.pause_rounded,
            color: fg,
            size: 21,
          ),
        ),
        IconButton(
          tooltip: mt(context, 'Anza upya', 'Reset view'),
          onPressed: () => setState(() {
            _reset();
            _manual = true;
          }),
          icon: Icon(Icons.center_focus_strong_rounded, color: fg, size: 20),
        ),
        const Spacer(),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _openingAr ? null : _openAr,
          icon: const Icon(Icons.view_in_ar_rounded, size: 18),
          label: Text(mt(context, 'Onyesha AR', 'View in AR')),
        ),
      ],
    );
  }
}

class _Projected {
  final Offset a, b, c;
  final double depth;
  final Color color;
  final String part;
  _Projected(this.a, this.b, this.c, this.depth, this.color, this.part);
}

class _ModelPainter extends CustomPainter {
  final GlbModel model;
  final double yaw, pitch, zoom, time;
  final Set<String> hidden;
  final SceneSimulation simulation;
  final List<SceneLabel> labels;
  final int active;
  final bool immersive, dark;
  List<_Projected> _projected = [];
  final Map<int, Rect> _labelRects = {};

  _ModelPainter({
    required this.model,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.hidden,
    required this.time,
    required this.simulation,
    required this.labels,
    required this.active,
    required this.immersive,
    required this.dark,
  });

  late double _cy, _sy, _cp, _sp, _scale;
  late Offset _center;
  final List<double> _animated = List<double>.filled(3, 0);

  List<double> _rotate(double x, double y, double z) {
    final x1 = _cy * x + _sy * z;
    final z1 = -_sy * x + _cy * z;
    return [x1, _cp * y - _sp * z1, _sp * y + _cp * z1];
  }

  Offset _screen(List<double> r) {
    final perspective = 4 / (4 - r[2]);
    return Offset(
      _center.dx + r[0] * _scale * perspective,
      _center.dy - r[1] * _scale * perspective,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _cy = math.cos(yaw);
    _sy = math.sin(yaw);
    _cp = math.cos(pitch);
    _sp = math.sin(pitch);
    final r = model.radius;
    final projectedRadius = r < 4 ? 4 * r / math.sqrt(16 - r * r) : r;
    final fit = projectedRadius <= 1.05
        ? math.min(0.39, 0.43 / math.max(projectedRadius, 0.01))
        : 0.39;
    _scale = math.min(size.width, size.height) * fit * zoom;
    _center = Offset(size.width / 2, size.height / 2);
    final out = <_Projected>[];
    final rotated = List<double>.filled(9, 0);
    final points = List<Offset>.filled(3, Offset.zero);
    final effect = simulation.effect;
    final focus = immersive && labels.isNotEmpty
        ? labels[active.clamp(0, labels.length - 1)].part
        : null;

    for (final t in model.triangles) {
      if (hidden.contains(t.part)) continue;
      for (var k = 0; k < 3; k++) {
        var x = t.v[k * 3], y = t.v[k * 3 + 1], z = t.v[k * 3 + 2];
        if (time > 0) {
          animateVertex(model, effect, t.part, x, y, z, time, _animated);
          x = _animated[0];
          y = _animated[1];
          z = _animated[2];
        }
        final x1 = _cy * x + _sy * z;
        final z1 = -_sy * x + _cy * z;
        final y2 = _cp * y - _sp * z1;
        final z2 = _sp * y + _cp * z1;
        rotated[k * 3] = x1;
        rotated[k * 3 + 1] = y2;
        rotated[k * 3 + 2] = z2;
        final perspective = 4 / (4 - z2);
        points[k] = Offset(
          _center.dx + x1 * _scale * perspective,
          _center.dy - y2 * _scale * perspective,
        );
      }
      final ux = rotated[3] - rotated[0];
      final uy = rotated[4] - rotated[1];
      final uz = rotated[5] - rotated[2];
      final vx = rotated[6] - rotated[0];
      final vy = rotated[7] - rotated[1];
      final vz = rotated[8] - rotated[2];
      var nx = uy * vz - uz * vy;
      var ny = uz * vx - ux * vz;
      var nz = ux * vy - uy * vx;
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (len < 1e-12) continue;
      nx /= len;
      ny /= len;
      nz /= len;
      final facing = -nx * rotated[0] - ny * rotated[1] + nz * (4 - rotated[2]);
      if (facing <= 0) continue;
      final lx = immersive ? -.35 + .25 * math.sin(time * .4) : -.35;
      final light = (0.58 + 0.42 * math.max(0, lx * nx + 0.45 * ny + 0.82 * nz))
          .clamp(0.0, 1.0);
      var color = Color.fromARGB(
        255,
        (t.r * light).round(),
        (t.g * light).round(),
        (t.b * light).round(),
      );
      if (focus != null &&
          t.part == focus &&
          t.part != 'main' &&
          effect != SceneEffect.space) {
        color = Color.lerp(
          color,
          const Color(0xFFFFD54F),
          .18 + .12 * math.sin(time * 4),
        )!;
      }
      out.add(
        _Projected(
          points[0],
          points[1],
          points[2],
          (rotated[2] + rotated[5] + rotated[8]) / 3,
          color,
          t.part,
        ),
      );
    }
    int layer(_Projected t) {
      if (pitch <= 0) return 0;
      if (t.part == 'base') return -2;
      if (t.part == 'dry' || t.part == 'water') return -1;
      return 0;
    }

    out.sort((a, b) {
      final byLayer = layer(a).compareTo(layer(b));
      return byLayer != 0 ? byLayer : a.depth.compareTo(b.depth);
    });
    _projected = out;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (immersive) _background(canvas, size);

    if (out.isNotEmpty) {
      final positions = Float32List(out.length * 6);
      final colors = Int32List(out.length * 3);
      for (var i = 0; i < out.length; i++) {
        final t = out[i];
        positions[i * 6] = t.a.dx;
        positions[i * 6 + 1] = t.a.dy;
        positions[i * 6 + 2] = t.b.dx;
        positions[i * 6 + 3] = t.b.dy;
        positions[i * 6 + 4] = t.c.dx;
        positions[i * 6 + 5] = t.c.dy;
        colors.fillRange(i * 3, i * 3 + 3, t.color.toARGB32());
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
    if (immersive) _effects(canvas, size);
    _drawLabels(canvas, size);
    canvas.restore();
  }

  void _background(Canvas canvas, Size size) {
    final effect = simulation.effect;
    List<Color> colors;
    switch (effect) {
      case SceneEffect.space:
      case SceneEffect.solar:
        colors = const [Color(0xFF050914), Color(0xFF17264A)];
      case SceneEffect.reef:
        colors = const [Color(0xFF168AAD), Color(0xFF063B66)];
      case SceneEffect.body:
      case SceneEffect.heart:
      case SceneEffect.lungs:
      case SceneEffect.brain:
      case SceneEffect.digestion:
        colors = const [Color(0xFF102A3A), Color(0xFF1D4652)];
      case SceneEffect.volcano:
        colors = const [Color(0xFF3D3440), Color(0xFFB66B4B)];
      case SceneEffect.savanna:
        colors = const [Color(0xFF65A9D6), Color(0xFFF2D9A6)];
      case SceneEffect.climate:
        colors = hidden.contains('dry')
            ? (hidden.contains('pollution')
                  ? const [Color(0xFF70B7E0), Color(0xFFDDEFE5)]
                  : const [Color(0xFF777D80), Color(0xFFB8B5A8)])
            : const [Color(0xFFD9A66C), Color(0xFFF0D8B0)];
      default:
        colors = const [Color(0xFF78B9E5), Color(0xFFE1F0F5)];
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          colors,
        ),
    );
    final random = math.Random(4);
    if (effect == SceneEffect.space || effect == SceneEffect.solar) {
      for (var i = 0; i < 90; i++) {
        final x = random.nextDouble() * size.width;
        final y = random.nextDouble() * size.height;
        final alpha = .35 + .55 * (.5 + .5 * math.sin(time * 1.5 + i));
        canvas.drawCircle(
          Offset(x, y),
          i % 9 == 0 ? 1.5 : .8,
          Paint()..color = Colors.white.withValues(alpha: alpha),
        );
      }
    } else if (effect != SceneEffect.reef &&
        effect != SceneEffect.body &&
        effect != SceneEffect.heart &&
        effect != SceneEffect.lungs &&
        effect != SceneEffect.brain &&
        effect != SceneEffect.digestion) {
      final sun = Offset(
        size.width * (.78 + .08 * math.sin(time * .15)),
        size.height * .18,
      );
      canvas.drawCircle(sun, 38, Paint()..color = const Color(0x33FFF3B0));
      canvas.drawCircle(sun, 20, Paint()..color = const Color(0xCCFFF4C2));
      for (var i = 0; i < 4; i++) {
        final x = ((i * .31 + time * .012) % 1.3 - .15) * size.width;
        final y = size.height * (.16 + (i % 3) * .12);
        final cloud = Paint()..color = Colors.white.withValues(alpha: .45);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 70, height: 20),
          cloud,
        );
        canvas.drawCircle(Offset(x - 8, y - 6), 13, cloud);
        canvas.drawCircle(Offset(x + 10, y - 4), 10, cloud);
      }
    }
  }

  Offset _world(double x, double y, double z) =>
      _screen(_rotateFrom(model.fromBlender(x, y, z)));

  List<double> _rotateFrom(List<double> p) => _rotate(p[0], p[1], p[2]);

  void _effects(Canvas canvas, Size size) {
    final random = math.Random(12);
    final effect = simulation.effect;
    final paint = Paint();

    void particles({
      required int count,
      required Color color,
      required List<double> origin,
      required double spread,
      required double rise,
      required double radius,
      double rate = .35,
    }) {
      for (var i = 0; i < count; i++) {
        final phase = (random.nextDouble() + time * rate) % 1;
        final a = random.nextDouble() * math.pi * 2;
        final d = random.nextDouble() * spread;
        final x = origin[0] + math.cos(a) * d * (.4 + phase);
        final y = origin[1] + math.sin(a) * d * (.4 + phase);
        final z = origin[2] + rise * phase;
        final point = _world(x, y, z);
        paint.color = color.withValues(alpha: color.a * (1 - phase) * .85);
        canvas.drawCircle(point, radius * (.5 + phase), paint);
      }
    }

    void rain(int count) {
      final p = Paint()
        ..color = const Color(0xAAE3F4FF)
        ..strokeWidth = 1.2;
      for (var i = 0; i < count; i++) {
        final x = random.nextDouble() * size.width;
        final y = ((random.nextDouble() + time * .8) % 1) * size.height;
        canvas.drawLine(Offset(x, y), Offset(x - 3, y + 11), p);
      }
    }

    switch (effect) {
      case SceneEffect.forest:
        rain(35);
        particles(
          count: 16,
          color: const Color(0xFFDCE775),
          origin: [0, 0, .3],
          spread: 1.4,
          rise: 1.2,
          radius: 2,
          rate: .12,
        );
      case SceneEffect.climate:
        if (!hidden.contains('rain')) rain(55);
        if (!hidden.contains('pollution')) {
          particles(
            count: 24,
            color: const Color(0xFF424242),
            origin: [.95, .65, 1.25],
            spread: .35,
            rise: 1.3,
            radius: 10,
          );
        }
        if (!hidden.contains('trees_13')) {
          particles(
            count: 14,
            color: const Color(0xFFE8F5C8),
            origin: [-.5, .5, .4],
            spread: .8,
            rise: 1.3,
            radius: 2.5,
            rate: .2,
          );
        }
      case SceneEffect.volcano:
        particles(
          count: 28,
          color: const Color(0xFF555052),
          origin: [0, 0, 1.4],
          spread: .55,
          rise: 1.5,
          radius: 12,
        );
        for (var i = 0; i < 24; i++) {
          final phase = (random.nextDouble() + time * .65) % 1;
          final a = random.nextDouble() * 2 * math.pi;
          final d = .2 + random.nextDouble() * .8;
          final point = _world(
            math.cos(a) * d * phase,
            math.sin(a) * d * phase,
            1.4 + 2.2 * phase - 2.8 * phase * phase,
          );
          canvas.drawCircle(
            point,
            2.5 + (i % 3),
            Paint()
              ..color = Color.lerp(
                const Color(0xFFFFD54F),
                const Color(0xFFE64A19),
                phase,
              )!,
          );
        }
      case SceneEffect.factory:
        for (final x in [.85, 1.2]) {
          particles(
            count: 14,
            color: const Color(0xFF616161),
            origin: [x, .55, 1.8],
            spread: .25,
            rise: 1.2,
            radius: 9,
          );
        }
      case SceneEffect.reef:
        for (var i = 0; i < 32; i++) {
          final x = random.nextDouble() * size.width + math.sin(time + i) * 5;
          final y = (1 - (random.nextDouble() + time * .12) % 1) * size.height;
          canvas.drawCircle(
            Offset(x, y),
            1.5 + random.nextDouble() * 3,
            Paint()
              ..color = Colors.white.withValues(alpha: .55)
              ..style = PaintingStyle.stroke,
          );
        }
        for (var i = 0; i < 7; i++) {
          final a = time * (.35 + i * .03) + i;
          final point = _world(
            math.cos(a) * 1.1,
            math.sin(a) * .9,
            .6 + (i % 4) * .22,
          );
          final direction = -math.sin(a) >= 0 ? 1.0 : -1.0;
          final color = [
            const Color(0xFFFFCA28),
            const Color(0xFFFF7043),
            const Color(0xFF80DEEA),
          ][i % 3];
          canvas.drawOval(
            Rect.fromCenter(center: point, width: 15, height: 8),
            Paint()..color = color,
          );
          final tail = Path()
            ..moveTo(point.dx - direction * 6, point.dy)
            ..lineTo(point.dx - direction * 12, point.dy - 5)
            ..lineTo(point.dx - direction * 12, point.dy + 5)
            ..close();
          canvas.drawPath(tail, Paint()..color = color);
        }
      case SceneEffect.water:
        for (var i = 0; i < 18; i++) {
          final phase = (i / 18 + time * .18) % 1;
          final point = _world(
            math.sin(phase * 8) * .25,
            1.4 - phase * 2.8,
            .08,
          );
          canvas.drawCircle(
            point,
            2.4,
            Paint()..color = const Color(0xDDE1F5FE),
          );
        }
        for (var i = 0; i < 25; i++) {
          final x = random.nextDouble() * size.width;
          final y = ((random.nextDouble() + time * .08) % 1) * size.height;
          canvas.drawCircle(
            Offset(x + math.sin(time + i) * 6, y),
            1.6,
            Paint()..color = Colors.white.withValues(alpha: .8),
          );
        }
      case SceneEffect.savanna:
      case SceneEffect.landmark:
        final bird = Paint()
          ..color = const Color(0xCC37474F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        for (var i = 0; i < 5; i++) {
          final x = ((time * .045 + i * .07 + .1) % 1.2 - .1) * size.width;
          final y =
              size.height * (.2 + (i % 3) * .045) + math.sin(time + i) * 4;
          final wing = math.sin(time * 7 + i) * 4;
          final path = Path()
            ..moveTo(x - 7, y - wing)
            ..quadraticBezierTo(x - 3, y - 3, x, y)
            ..quadraticBezierTo(x + 3, y - 3, x + 7, y - wing);
          canvas.drawPath(path, bird);
        }
        if (effect == SceneEffect.landmark) {
          particles(
            count: 18,
            color: const Color(0xFFFFF8E1),
            origin: [0, 0, .2],
            spread: 1.5,
            rise: 1.8,
            radius: 2.2,
            rate: .1,
          );
        }
      case SceneEffect.energy:
        for (var i = 0; i < 16; i++) {
          final phase = (i / 16 + time * .4) % 1;
          final startX = -.9 + (i % 3) * .9;
          final point = _world(
            startX + (1.15 - startX) * phase,
            -.85 + 1.73 * phase,
            .5 + math.sin(phase * math.pi) * .5,
          );
          canvas.drawCircle(point, 3, Paint()..color = const Color(0xFFFFEB3B));
        }
        final hub = _world(1.15, .82, 1.65);
        final blade = Paint()
          ..color = Colors.white
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 3; i++) {
          final a = time * 3 + i * 2 * math.pi / 3;
          final end = _world(
            1.15 + math.cos(a) * .55,
            .82,
            1.65 + math.sin(a) * .55,
          );
          canvas.drawLine(hub, end, blade);
        }
      case SceneEffect.body:
      case SceneEffect.heart:
        final isBody = effect == SceneEffect.body;
        for (var i = 0; i < 28; i++) {
          final phase = (i / 28 + time * .3) % 1;
          final a = phase * 2 * math.pi;
          final Offset point;
          if (isBody) {
            final side = i.isEven ? 1 : -1;
            point = _world(
              side * (.08 + .18 * math.sin(a).abs()),
              -.22,
              .15 + 1.05 * math.cos(a),
            );
          } else {
            point = _world(math.cos(a) * .62, -.1, math.sin(a) * .65);
          }
          canvas.drawCircle(
            point,
            isBody ? 2.5 : 3.5,
            Paint()
              ..color = phase < .5
                  ? const Color(0xFFFF5252)
                  : const Color(0xFF40C4FF),
          );
        }
      case SceneEffect.lungs:
        final inhaling = math.cos(time * 1.8) >= 0;
        for (var i = 0; i < 18; i++) {
          var phase = (i / 18 + time * .45) % 1;
          if (!inhaling) phase = 1 - phase;
          final side = i.isEven ? -1 : 1;
          final x = phase < .4 ? 0.0 : side * (phase - .4) / .6 * .3;
          final z = phase < .4
              ? .65 - phase / .4 * .4
              : .25 - (phase - .4) / .6 * .3;
          canvas.drawCircle(
            _world(x, -.22, z),
            3,
            Paint()
              ..color = inhaling
                  ? const Color(0xFF80DEEA)
                  : const Color(0xFFFFCC80),
          );
        }
      case SceneEffect.brain:
        for (var i = 0; i < 20; i++) {
          final a = time * 1.3 + i * 2.4;
          final point = _world(
            math.cos(a) * .43,
            math.sin(a * .7 + i) * .4,
            math.sin(a) * .25,
          );
          canvas.drawCircle(
            point,
            2.5,
            Paint()..color = const Color(0xFFFFF176),
          );
        }
      case SceneEffect.digestion:
        for (var i = 0; i < 14; i++) {
          final phase = (i / 14 + time * .22) % 1;
          double x, z;
          if (phase < .3) {
            x = -.15;
            z = .55 - phase / .3 * .4;
          } else if (phase < .8) {
            final a = (phase - .3) / .5 * 2 * math.pi;
            x = .02 + math.cos(a) * .22;
            z = -.05 + math.sin(a) * .15;
          } else {
            x = -.2 - (phase - .8) / .2 * .28;
            z = -.05;
          }
          canvas.drawCircle(
            _world(x, -.34, z),
            3.5,
            Paint()..color = const Color(0xFFFFE082),
          );
        }
      case SceneEffect.space:
        if (labels.isNotEmpty && (simulation.title.startsWith('Radiating'))) {
          final pulse = (time * .6) % 1;
          canvas.drawCircle(
            _center,
            _scale * (1 + pulse * .35),
            Paint()
              ..color = const Color(0xFFFFD54F).withValues(alpha: 1 - pulse)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      default:
        break;
    }
  }

  void _drawLabels(Canvas canvas, Size size) {
    _labelRects.clear();
    if (labels.isEmpty) return;
    final order = [
      active.clamp(0, labels.length - 1),
      for (var i = 0; i < labels.length; i++)
        if (i != active) i,
    ];
    final occupied = <Rect>[Rect.fromLTWH(0, 0, size.width, 38)];
    for (final i in order) {
      final label = labels[i];
      var p = label.locate(model);
      if (p == null) continue;
      if (label.part != null && time > 0) {
        final out = List<double>.filled(3, 0);
        animateVertex(
          model,
          simulation.effect,
          label.part!,
          p[0],
          p[1],
          p[2],
          time,
          out,
        );
        p = out;
      }
      final r = _rotateFrom(p);
      final isActive = i == active;
      if (!isActive && r[2] < -.35) continue;
      final point = _screen(r);
      if (point.dx < 0 ||
          point.dy < 0 ||
          point.dx > size.width ||
          point.dy > size.height) {
        continue;
      }
      final text = TextPainter(
        text: TextSpan(
          text: label.title,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: isActive ? 12 : 10,
            fontWeight: FontWeight.w700,
            color: isActive ? const Color(0xFF101827) : Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: math.max(40, size.width - 24));
      final w = text.width + 14, h = text.height + 8;
      final left = (point.dx - w / 2).clamp(
        4.0,
        math.max(4.0, size.width - w - 4),
      );
      final top = (point.dy - h - 12).clamp(
        4.0,
        math.max(4.0, size.height - h - 4),
      );
      final rect = Rect.fromLTWH(left.toDouble(), top.toDouble(), w, h);
      if (!isActive && occupied.any((o) => o.inflate(3).overlaps(rect))) {
        continue;
      }
      occupied.add(rect);
      _labelRects[i] = rect.inflate(4);
      final color = isActive ? const Color(0xFFFFD54F) : Colors.white;
      canvas.drawLine(
        point,
        Offset(rect.center.dx, rect.bottom),
        Paint()
          ..color = color
          ..strokeWidth = 1.2,
      );
      if (isActive) {
        final pulse = (time * 1.2) % 1;
        canvas.drawCircle(
          point,
          5 + pulse * 10,
          Paint()
            ..color = color.withValues(alpha: 1 - pulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
      canvas.drawCircle(point, isActive ? 4 : 2.8, Paint()..color = color);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(7)),
        Paint()
          ..color = isActive
              ? const Color(0xFFFFD54F)
              : const Color(0xDD101827),
      );
      text.paint(canvas, Offset(rect.left + 7, rect.top + 4));
      text.dispose();
    }
  }

  int? hitLabel(Offset point) {
    for (final e in _labelRects.entries) {
      if (e.value.contains(point)) return e.key;
    }
    return null;
  }

  String? hit(Offset point) {
    double sign(Offset p1, Offset p2, Offset p3) =>
        (p1.dx - p3.dx) * (p2.dy - p3.dy) - (p2.dx - p3.dx) * (p1.dy - p3.dy);
    for (final t in _projected.reversed) {
      final d1 = sign(point, t.a, t.b);
      final d2 = sign(point, t.b, t.c);
      final d3 = sign(point, t.c, t.a);
      final neg = d1 < 0 || d2 < 0 || d3 < 0;
      final pos = d1 > 0 || d2 > 0 || d3 > 0;
      if (!(neg && pos)) return t.part;
    }
    return null;
  }

  @override
  bool shouldRepaint(covariant _ModelPainter oldDelegate) => true;
}
