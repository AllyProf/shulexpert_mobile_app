import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';
import 'geography_screen.dart';
import 'narration.dart';

const continentCenters = <String, Offset>{
  'Africa': Offset(20, 3),
  'Asia': Offset(90, 45),
  'Europe': Offset(15, 52),
  'North America': Offset(-100, 45),
  'South America': Offset(-60, -15),
  'Oceania': Offset(135, -25),
  'Antarctica': Offset(0, -82),
};

const continentDescriptions = <String, String>{
  'Africa': 'Africa is the second-largest continent. The Equator crosses it, and it contains the Sahara Desert, the Nile and vast savannas.',
  'Asia': 'Asia is the largest and most populous continent, home to the Himalayas and Mount Everest.',
  'Europe': 'Europe is connected to Asia and has many peninsulas, seas and mountain ranges such as the Alps.',
  'North America': 'North America stretches from the Arctic Ocean to Central America and includes the Rocky Mountains.',
  'South America': 'South America contains the Andes, the longest continental mountain range, and the Amazon rainforest.',
  'Oceania': 'Oceania includes Australia, New Zealand and thousands of islands across the Pacific Ocean.',
  'Antarctica': 'Antarctica surrounds the South Pole and is covered almost entirely by ice.',
};

const globeContinentColors = <String, Color>{
  'Africa': Color(0xFFD9B66F),
  'Asia': Color(0xFF9DBB72),
  'Europe': Color(0xFFB5C77D),
  'North America': Color(0xFF7FAE68),
  'South America': Color(0xFF5FA66A),
  'Oceania': Color(0xFFD2A568),
  'Antarctica': Color(0xFFEDF3F5),
};

class GlobeLocation {
  final String name;
  final String subtitle;
  final String description;
  final double lat, lon;
  final String continent;
  final AtlasCountry? country;

  const GlobeLocation({
    required this.name,
    required this.subtitle,
    required this.description,
    required this.lat,
    required this.lon,
    required this.continent,
    this.country,
  });

  factory GlobeLocation.continent(String continent) {
    final c = continentCenters[continent] ?? Offset.zero;
    return GlobeLocation(
      name: continent,
      subtitle: 'Continent',
      description: continentDescriptions[continent] ?? '',
      lat: c.dy,
      lon: c.dx,
      continent: continent,
    );
  }

  factory GlobeLocation.country(AtlasCountry c) => GlobeLocation(
    name: c.name,
    subtitle: c.continent,
    description:
        '${c.name} is in ${c.continent}, in the '
        '${c.lat >= 0 ? 'Northern' : 'Southern'} and '
        '${c.lon >= 0 ? 'Eastern' : 'Western'} Hemispheres.',
    lat: c.lat,
    lon: c.lon,
    continent: c.continent,
    country: c,
  );
}

class WorldGlobe extends StatefulWidget {
  final List<AtlasCountry> countries;
  final GlobeLocation? location;
  final List<GlobeLocation> tour;
  final ValueChanged<GlobeLocation> onLocation;
  final bool grid;

  const WorldGlobe({
    super.key,
    required this.countries,
    required this.location,
    required this.tour,
    required this.onLocation,
    this.grid = true,
  });

  @override
  State<WorldGlobe> createState() => WorldGlobeState();
}

class WorldGlobeState extends State<WorldGlobe> {
  Timer? _timer;
  double _lat = 10;
  double _lon = 20;
  double _zoom = 1;
  double _startZoom = 1;
  double _time = 0;
  double _step = 0;
  double _speed = 1;
  bool _playing = false;
  bool _flying = false;
  bool _voice = false;
  bool _night = false;
  bool _labels = true;

  @override
  void initState() {
    super.initState();
    if (widget.location != null) _flying = true;
    _ensureTimer();
  }

  @override
  void didUpdateWidget(covariant WorldGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    final a = oldWidget.location, b = widget.location;
    if (a?.name != b?.name || a?.country != b?.country) {
      _flying = b != null;
      _step = 0;
      if (b != null && _voice) {
        ExplorerNarration.speak('${b.name}. ${b.description}');
      }
      _ensureTimer();
    }
  }

  void startTour() {
    if (widget.tour.isEmpty) return;
    setState(() {
      _playing = true;
      _step = 0;
    });
    final current = widget.location;
    final index = current == null
        ? -1
        : widget.tour.indexWhere(
            (l) => l.name == current.name && l.country == current.country,
          );
    if (index < 0) {
      widget.onLocation(widget.tour.first);
    } else {
      _flying = true;
      if (_voice) {
        ExplorerNarration.speak('${current!.name}. ${current.description}');
      }
    }
    _ensureTimer();
  }

  void pause() {
    setState(() => _playing = false);
    ExplorerNarration.stop();
    _ensureTimer();
  }

  void _ensureTimer() {
    final needed = _playing || _flying || _time > 0 && widget.location != null;
    if (!needed) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 40), (_) => _tick());
  }

  double _angle(double from, double to) {
    var d = (to - from) % 360;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      _time += .04;
      final target = widget.location;
      if (_flying && target != null) {
        final dLat = target.lat - _lat;
        final dLon = _angle(_lon, target.lon);
        final distance = math.sqrt(dLat * dLat + dLon * dLon);
        final k = (.075 * _speed).clamp(.02, .3);
        _lat += dLat * k;
        _lon += dLon * k;
        final desired = target.country == null ? 1.05 : 1.65;
        // Pull back during long flights, then descend toward the destination.
        final desiredNow = distance > 35 ? .95 : desired;
        _zoom += (desiredNow - _zoom) * k;
        if (distance < .3 && (_zoom - desired).abs() < .03) {
          _lat = target.lat;
          _lon = target.lon;
          _zoom = desired;
          _flying = false;
        }
      }
      if (_playing) {
        _step += .04 * _speed;
        if (_step >= 4.5) {
          _step = 0;
          _move(1);
        }
      }
    });
    // Keep a gentle pulse only while a location is displayed; stop when idle
    // after the flight if the tour is not running, to save battery.
    if (!_playing && !_flying && _time > 0) {
      final target = widget.location;
      if (target == null || _step > 2 || (!_playing && _idlePulse())) {
        _timer?.cancel();
        _timer = null;
      }
    }
  }

  double _pulseTime = 0;
  bool _idlePulse() {
    _pulseTime += .04;
    return _pulseTime > 1.5;
  }

  void _move(int delta) {
    final tour = widget.tour;
    if (tour.isEmpty) return;
    final current = widget.location;
    var index = current == null
        ? -1
        : tour.indexWhere(
            (l) => l.name == current.name && l.country == current.country,
          );
    if (index < 0) {
      index = delta > 0 ? 0 : tour.length - 1;
    } else {
      index = (index + delta) % tour.length;
      if (index < 0) index += tour.length;
    }
    _step = 0;
    _pulseTime = 0;
    widget.onLocation(tour[index]);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_voice) ExplorerNarration.stop();
    super.dispose();
  }

  Future<void> _openAr() async {
    pause();
    try {
      await const MethodChannel('shule_xpert/ar').invokeMethod<void>('open', {
        'model': 'assets/models/earth.glb',
        'title': widget.location?.name ?? 'Earth',
        'hidden': <String>[],
      });
    } catch (e) {
      if (!mounted) return;
      final message = e is PlatformException
          ? e.message ?? 'Unable to open augmented reality.'
          : mt(
              context,
              'Uhalisia ulioboreshwa unapatikana kwenye simu zinazounga mkono.',
              'Augmented reality is available on supported phones.',
            );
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
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final location = widget.location;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF08111F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border, width: .8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 350,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, 350);
                final painter = _GlobePainter(
                  countries: widget.countries,
                  lat: _lat,
                  lon: _lon,
                  zoom: _zoom,
                  location: location,
                  time: _time,
                  grid: widget.grid,
                  labels: _labels,
                  night: _night,
                );
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (_) {
                    _startZoom = _zoom;
                    _flying = false;
                    if (_playing) pause();
                  },
                  onScaleUpdate: (d) => setState(() {
                    _lon -= d.focalPointDelta.dx * .35 / _zoom;
                    _lat = (_lat + d.focalPointDelta.dy * .35 / _zoom).clamp(
                      -85.0,
                      85.0,
                    );
                    if (d.pointerCount > 1) {
                      _zoom = (_startZoom * d.scale).clamp(.7, 4.0);
                    }
                  }),
                  onTapUp: (d) {
                    final geo = painter.unproject(d.localPosition, size);
                    if (geo == null) return;
                    for (final c in widget.countries) {
                      if (c.contains(geo.dx, geo.dy)) {
                        widget.onLocation(GlobeLocation.country(c));
                        break;
                      }
                    }
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(child: CustomPaint(painter: painter)),
                      Positioned(
                        left: 12,
                        right: 12,
                        top: 12,
                        child: IgnorePointer(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: Align(
                              key: ValueKey(location?.name ?? 'Earth'),
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xCC08111F),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      location?.name ?? 'Earth',
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      location == null
                                          ? mt(
                                              context,
                                              'Buruta kuzungusha dunia',
                                              'Drag to rotate the globe',
                                            )
                                          : '${location.subtitle} · '
                                                '${location.lat.abs().toStringAsFixed(1)}°${location.lat >= 0 ? 'N' : 'S'}, '
                                                '${location.lon.abs().toStringAsFixed(1)}°${location.lon >= 0 ? 'E' : 'W'}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Column(
                          children: [
                            _mapButton(
                              Icons.add_rounded,
                              mt(context, 'Kuza', 'Zoom in'),
                              () => setState(() {
                                _flying = false;
                                _zoom = (_zoom + .25).clamp(.7, 4.0);
                              }),
                            ),
                            const SizedBox(height: 4),
                            _mapButton(
                              Icons.remove_rounded,
                              mt(context, 'Punguza', 'Zoom out'),
                              () => setState(() {
                                _flying = false;
                                _zoom = (_zoom - .25).clamp(.7, 4.0);
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (location != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Text(
                location.description,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  color: Colors.white,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: mt(context, 'Nyuma', 'Previous location'),
                  onPressed: () => setState(() => _move(-1)),
                  icon: const Icon(
                    Icons.skip_previous_rounded,
                    color: Colors.white,
                  ),
                ),
                IconButton.filled(
                  tooltip: _playing
                      ? mt(context, 'Sitisha', 'Pause tour')
                      : mt(context, 'Cheza safari', 'Play tour'),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _playing ? pause : startTour,
                  icon: Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                ),
                IconButton(
                  tooltip: mt(context, 'Endelea', 'Next location'),
                  onPressed: () => setState(() => _move(1)),
                  icon: const Icon(
                    Icons.skip_next_rounded,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                PopupMenuButton<String>(
                  tooltip: mt(context, 'Mipangilio ya dunia', 'Globe options'),
                  icon: const Icon(Icons.tune_rounded, color: Colors.white),
                  onSelected: (v) {
                    setState(() {
                      switch (v) {
                        case 'labels':
                          _labels = !_labels;
                        case 'night':
                          _night = !_night;
                        case 'voice':
                          _voice = !_voice;
                          if (!_voice) ExplorerNarration.stop();
                        case 'speed':
                          _speed = _speed == 1
                              ? 2
                              : _speed == 2
                              ? .5
                              : 1;
                        case 'reset':
                          _playing = false;
                          _flying = false;
                          _lat = 10;
                          _lon = 20;
                          _zoom = 1;
                      }
                    });
                    if (v == 'voice' && _voice && location != null) {
                      ExplorerNarration.speak(
                        '${location.name}. ${location.description}',
                      );
                    }
                  },
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(
                      value: 'labels',
                      checked: _labels,
                      child: Text(mt(context, 'Majina', 'Place names')),
                    ),
                    CheckedPopupMenuItem(
                      value: 'night',
                      checked: _night,
                      child: Text(
                        mt(context, 'Mchana na usiku', 'Day and night'),
                      ),
                    ),
                    CheckedPopupMenuItem(
                      value: 'voice',
                      checked: _voice,
                      child: Text(mt(context, 'Sauti', 'Narration')),
                    ),
                    PopupMenuItem(
                      value: 'speed',
                      child: Text('${mt(context, 'Kasi', 'Speed')}: $_speed×'),
                    ),
                    PopupMenuItem(
                      value: 'reset',
                      child: Text(mt(context, 'Anza upya', 'Reset globe')),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: _openAr,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  icon: const Icon(Icons.view_in_ar_rounded, size: 18),
                  label: const Text('AR'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapButton(IconData icon, String tooltip, VoidCallback onTap) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xAA08111F),
          foregroundColor: Colors.white,
          minimumSize: const Size(36, 36),
          fixedSize: const Size(36, 36),
          padding: EdgeInsets.zero,
        ),
        icon: Icon(icon, size: 19),
      );
}

class _GlobePainter extends CustomPainter {
  final List<AtlasCountry> countries;
  final double lat, lon, zoom, time;
  final GlobeLocation? location;
  final bool grid, labels, night;

  _GlobePainter({
    required this.countries,
    required this.lat,
    required this.lon,
    required this.zoom,
    required this.location,
    required this.time,
    required this.grid,
    required this.labels,
    required this.night,
  });

  static const _rad = math.pi / 180;

  List<double> _xyz(double longitude, double latitude) {
    final a = latitude * _rad, b = (longitude - lon) * _rad;
    final c = lat * _rad;
    final x = math.cos(a) * math.sin(b);
    final y =
        math.cos(c) * math.sin(a) - math.sin(c) * math.cos(a) * math.cos(b);
    final z =
        math.sin(c) * math.sin(a) + math.cos(c) * math.cos(a) * math.cos(b);
    return [x, y, z];
  }

  double _radius(Size size) => math.min(size.width, size.height) * .43 * zoom;
  Offset _center(Size size) => Offset(size.width / 2, size.height / 2 + 8);

  Offset _screen(List<double> v, Size size) {
    final r = _radius(size);
    return _center(size) + Offset(v[0] * r, -v[1] * r);
  }

  Offset? unproject(Offset point, Size size) {
    final r = _radius(size);
    final c = _center(size);
    final x = (point.dx - c.dx) / r;
    final y = -(point.dy - c.dy) / r;
    final q = x * x + y * y;
    if (q > 1) return null;
    final z = math.sqrt(1 - q);
    final a = lat * _rad;
    final latitude = math.asin(
      (y * math.cos(a) + z * math.sin(a)).clamp(-1.0, 1.0),
    );
    final longitude =
        lon * _rad + math.atan2(x, z * math.cos(a) - y * math.sin(a));
    var degrees = longitude / _rad;
    degrees = (degrees + 540) % 360 - 180;
    return Offset(degrees, latitude / _rad);
  }

  Path _ring(List<Offset> ring, Size size) {
    final path = Path();
    if (ring.isEmpty) return path;
    var previous = _xyz(ring.first.dx, ring.first.dy);
    var anyVisible = previous[2] >= 0;

    Offset project(List<double> v) {
      if (v[2] >= 0) return _screen(v, size);
      final len = math.sqrt(v[0] * v[0] + v[1] * v[1]);
      if (len < 1e-9) return _center(size);
      return _screen([v[0] / len, v[1] / len, 0], size);
    }

    final first = project(previous);
    path.moveTo(first.dx, first.dy);
    for (var i = 1; i <= ring.length; i++) {
      final o = ring[i % ring.length];
      final current = _xyz(o.dx, o.dy);
      if (current[2] >= 0) anyVisible = true;
      if ((current[2] >= 0) != (previous[2] >= 0)) {
        final t = previous[2] / (previous[2] - current[2]);
        final x = previous[0] + (current[0] - previous[0]) * t;
        final y = previous[1] + (current[1] - previous[1]) * t;
        final len = math.sqrt(x * x + y * y);
        if (len > 1e-9) {
          final edge = _screen([x / len, y / len, 0], size);
          path.lineTo(edge.dx, edge.dy);
        }
      }
      final point = project(current);
      path.lineTo(point.dx, point.dy);
      previous = current;
    }
    path.close();
    return anyVisible ? path : Path();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = _center(size);
    final radius = _radius(size);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF08111F),
    );
    final random = math.Random(8);
    for (var i = 0; i < 75; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        i % 8 == 0 ? 1.3 : .7,
        Paint()
          ..color = Colors.white.withValues(
            alpha: .35 + random.nextDouble() * .5,
          ),
      );
    }
    canvas.drawCircle(
      center,
      radius + 7,
      Paint()
        ..color = const Color(0x6659B8FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    final sphere = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.35, -.4),
          radius: 1,
          colors: [Color(0xFF3E9BD5), Color(0xFF1765A8), Color(0xFF0B356E)],
          stops: [0, .6, 1],
        ).createShader(sphere),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(sphere));
    if (grid) {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: .16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7;
      void line(List<Offset> points) {
        final path = Path();
        var started = false;
        for (final p in points) {
          final v = _xyz(p.dx, p.dy);
          if (v[2] < 0) {
            started = false;
            continue;
          }
          final s = _screen(v, size);
          if (!started) {
            path.moveTo(s.dx, s.dy);
            started = true;
          } else {
            path.lineTo(s.dx, s.dy);
          }
        }
        canvas.drawPath(path, gridPaint);
      }

      for (var longitude = -180; longitude < 180; longitude += 30) {
        line([
          for (var latitude = -90; latitude <= 90; latitude += 5)
            Offset(longitude.toDouble(), latitude.toDouble()),
        ]);
      }
      for (var latitude = -60; latitude <= 60; latitude += 30) {
        line([
          for (var longitude = -180; longitude <= 180; longitude += 5)
            Offset(longitude.toDouble(), latitude.toDouble()),
        ]);
      }
    }

    final selected = location;
    Path? selectedPath;
    for (final c in countries) {
      final isCountry =
          selected?.country != null && identical(selected!.country, c);
      final isContinent =
          selected != null &&
          selected.country == null &&
          selected.continent == c.continent;
      var color = globeContinentColors[c.continent] ?? const Color(0xFFB0B0A0);
      if (isCountry || isContinent) {
        color = Color.lerp(
          const Color(0xFFFFC857),
          const Color(0xFFFF8A50),
          .5 + .5 * math.sin(time * 3),
        )!;
      } else if (selected != null) {
        color = Color.lerp(color, const Color(0xFF315B61), .18)!;
      }
      final path = Path();
      for (final ring in c.rings) {
        path.addPath(_ring(ring, size), Offset.zero);
      }
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white.withValues(alpha: .55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6,
      );
      if (isCountry) selectedPath = path;
    }
    if (selectedPath != null) {
      canvas.drawPath(
        selectedPath,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: night
              ? const Alignment(-.55, -.2)
              : const Alignment(-.3, -.35),
          radius: night ? 1.25 : 1,
          colors: night
              ? const [Color(0x00FFFFFF), Color(0x11000000), Color(0xCC020817)]
              : const [Color(0x22FFFFFF), Color(0x00000000), Color(0x77000820)],
          stops: const [0, .55, 1],
        ).createShader(sphere),
    );
    canvas.restore();

    final occupied = <Rect>[
      Rect.fromLTWH(0, 0, math.min(size.width, 230), 76),
      Rect.fromLTWH(size.width - 52, size.height - 112, 52, 112),
    ];
    void drawLabel(
      String text,
      double longitude,
      double latitude, {
      bool primary = false,
    }) {
      final v = _xyz(longitude, latitude);
      if (v[2] < .05) return;
      final point = _screen(v, size);
      if (point.dx < 0 ||
          point.dx > size.width ||
          point.dy < 0 ||
          point.dy > size.height) {
        return;
      }
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            color: primary ? const Color(0xFF101827) : Colors.white,
            fontSize: primary ? 13 : 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: size.width - 30);
      final w = tp.width + 12, h = tp.height + 7;
      final rect = Rect.fromLTWH(
        (point.dx - w / 2).clamp(4.0, math.max(4.0, size.width - w - 4)),
        (point.dy - h - (primary ? 16 : 4)).clamp(
          4.0,
          math.max(4.0, size.height - h - 4),
        ),
        w,
        h,
      );
      if (!primary && occupied.any((r) => r.inflate(3).overlaps(rect))) {
        tp.dispose();
        return;
      }
      occupied.add(rect);
      if (primary) {
        final pulse = (time * .9) % 1;
        canvas.drawCircle(
          point,
          5 + 16 * pulse,
          Paint()
            ..color = Colors.white.withValues(alpha: 1 - pulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        canvas.drawCircle(point, 5, Paint()..color = Colors.white);
        canvas.drawCircle(point, 3, Paint()..color = const Color(0xFFD32F2F));
        canvas.drawLine(
          point,
          Offset(rect.center.dx, rect.bottom),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 1.2,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()
          ..color = primary ? const Color(0xFFFFD54F) : const Color(0xBB08111F),
      );
      tp.paint(canvas, Offset(rect.left + 6, rect.top + 3.5));
      tp.dispose();
    }

    if (selected != null) {
      drawLabel(selected.name, selected.lon, selected.lat, primary: true);
    }
    if (labels) {
      if (zoom < 1.35) {
        for (final e in continentCenters.entries) {
          if (selected?.country == null && selected?.continent == e.key) {
            continue;
          }
          drawLabel(e.key, e.value.dx, e.value.dy);
        }
      }
      if (zoom >= 1.35 || selected != null) {
        final nearby = [...countries]
          ..sort((a, b) {
            final da = _xyz(a.lon, a.lat)[2];
            final db = _xyz(b.lon, b.lat)[2];
            return db.compareTo(da);
          });
        var count = 0;
        for (final c in nearby) {
          if (identical(c, selected?.country)) continue;
          if (zoom < 1.35 &&
              selected != null &&
              c.continent != selected.continent) {
            continue;
          }
          drawLabel(c.name, c.lon, c.lat);
          if (++count > 35) break;
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlobePainter oldDelegate) => true;
}
