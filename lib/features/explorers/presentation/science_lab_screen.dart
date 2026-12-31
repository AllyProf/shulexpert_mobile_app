import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';
import 'explorer_quiz.dart';
import 'narration.dart';
import 'science_scene.dart';

enum ScienceSubject { physics, chemistry, biology, earth }

const _red = Color(0xFFE5484D);
const _blue = Color(0xFF3D8BEA);
const _yellow = Color(0xFFFFC94D);
const _green = Color(0xFF43B581);
const _white = Color(0xFFE8EDF2);
const _grey = Color(0xFF8793A5);
const _purple = Color(0xFF9B72E0);
const _orange = Color(0xFFF28C38);
const _cyan = Color(0xFF4DD0E1);
const _carbon = Color(0xFF596273);

const _elements = [
  ('Hydrogen', 'H'),
  ('Helium', 'He'),
  ('Lithium', 'Li'),
  ('Beryllium', 'Be'),
  ('Boron', 'B'),
  ('Carbon', 'C'),
  ('Nitrogen', 'N'),
  ('Oxygen', 'O'),
  ('Fluorine', 'F'),
  ('Neon', 'Ne'),
  ('Sodium', 'Na'),
  ('Magnesium', 'Mg'),
  ('Aluminium', 'Al'),
  ('Silicon', 'Si'),
  ('Phosphorus', 'P'),
  ('Sulfur', 'S'),
  ('Chlorine', 'Cl'),
  ('Argon', 'Ar'),
];

const _massNumbers = [
  1,
  4,
  7,
  9,
  11,
  12,
  14,
  16,
  19,
  20,
  23,
  24,
  27,
  28,
  31,
  32,
  35,
  40,
];

class ScienceLabScreen extends StatefulWidget {
  final ScienceSubject subject;
  const ScienceLabScreen({super.key, required this.subject});

  @override
  State<ScienceLabScreen> createState() => _ScienceLabScreenState();
}

class _ScienceLabScreenState extends State<ScienceLabScreen>
    with WidgetsBindingObserver {
  late String _experiment;
  final Map<String, double> _values = {};
  Timer? _timer;
  double _time = 0;
  bool _narrating = false;

  List<String> get _experiments => switch (widget.subject) {
    ScienceSubject.physics => [
      'Pendulum',
      'Projectile motion',
      'Waves',
      'Electric circuit',
      'Free fall',
      'Levers',
    ],
    ScienceSubject.chemistry => [
      'Atom builder',
      'Molecules',
      'States of matter',
      'Chemical reaction',
      'Acids and bases',
    ],
    ScienceSubject.biology => [
      'Plant cell',
      'Animal cell',
      'DNA',
      'Photosynthesis',
      'Cell division',
    ],
    ScienceSubject.earth => [
      'Water cycle',
      'Day and night',
      'Earth layers',
      'Volcano',
    ],
  };

  String get _title => switch (widget.subject) {
    ScienceSubject.physics => mt(context, 'Maabara ya fizikia', 'Physics Lab'),
    ScienceSubject.chemistry => mt(
      context,
      'Maabara ya kemia',
      'Chemistry Lab',
    ),
    ScienceSubject.biology => mt(context, 'Maabara ya biolojia', 'Biology Lab'),
    ScienceSubject.earth => mt(context, 'Sayansi ya dunia', 'Earth Science'),
  };

  double v(String key, double fallback) => _values[key] ?? fallback;

  @override
  void initState() {
    super.initState();
    _experiment = _experiments.first;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _pause();
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    if (mounted) setState(() {});
  }

  void _toggle() {
    if (_timer != null) {
      _pause();
      return;
    }
    setState(() {
      _timer = Timer.periodic(const Duration(milliseconds: 40), (_) {
        if (!mounted) return;
        setState(() => _time += .04);
      });
    });
  }

  void _reset() {
    setState(() => _time = 0);
  }

  void _select(String experiment) {
    ExplorerNarration.stop();
    setState(() {
      _experiment = experiment;
      _values.clear();
      _time = 0;
      _narrating = false;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_narrating) ExplorerNarration.stop();
    super.dispose();
  }

  void _floor(ScienceScene s, {double y = -1.1, Color color = _grey}) {
    s.box(V3(0, y - .06, 0), const V3(2.8, .12, 1.5), color);
    for (var i = -4; i <= 4; i++) {
      s.line(
        V3(i * .3, y + .005, -.7),
        V3(i * .3, y + .005, .7),
        Colors.white24,
        width: .7,
      );
    }
  }

  double get _gravity => switch (v('planet', 0).round()) {
    1 => 1.62,
    2 => 3.71,
    3 => 24.79,
    _ => 9.81,
  };

  String get _planet =>
      const ['Earth', 'Moon', 'Mars', 'Jupiter'][v('planet', 0).round()];

  String _f(double n, [int digits = 2]) => n.toStringAsFixed(digits);

  ScienceScene _scene(double t) {
    final s = ScienceScene();
    switch (_experiment) {
      case 'Pendulum':
        _pendulum(s, t);
      case 'Projectile motion':
        _projectile(s, t);
      case 'Waves':
        _waves(s, t);
      case 'Electric circuit':
        _circuit(s, t);
      case 'Free fall':
        _fall(s, t);
      case 'Levers':
        _lever(s, t);
      case 'Atom builder':
        _atom(s, t);
      case 'Molecules':
        _molecule(s, t);
      case 'States of matter':
        _matter(s, t);
      case 'Chemical reaction':
        _reaction(s, t);
      case 'Acids and bases':
        _acid(s, t);
      case 'Plant cell':
      case 'Animal cell':
        _cell(s, t);
      case 'DNA':
        _dna(s, t);
      case 'Photosynthesis':
        _photosynthesis(s, t);
      case 'Cell division':
        _division(s, t);
      case 'Water cycle':
        _waterCycle(s, t);
      case 'Day and night':
        _dayNight(s, t);
      case 'Earth layers':
        _earthLayers(s, t);
      case 'Volcano':
        _volcano(s, t);
    }
    return s;
  }

  double get _period => 2 * math.pi * math.sqrt(v('length', 1) / _gravity);

  void _pendulum(ScienceScene s, double t) {
    _floor(s);
    const pivot = V3(0, 1.05, 0);
    s.cylinder(const V3(-.9, -1.1, -.3), const V3(-.9, 1.1, -.3), .045, _grey);
    s.cylinder(const V3(-.95, 1.1, -.3), const V3(.05, 1.1, -.3), .045, _grey);
    s.cylinder(const V3(0, 1.1, -.3), pivot, .045, _grey);
    final length = .65 + v('length', 1) * .55;
    final amplitude = v('angle', 30) * math.pi / 180;
    final damping = v('damping', 0);
    final angle =
        amplitude *
        math.exp(-damping * t) *
        math.cos(2 * math.pi * t / _period);
    V3 at(double a) =>
        pivot + V3(math.sin(a) * length, -math.cos(a) * length, 0);
    final bob = at(angle);
    s.curve([
      for (var i = 0; i <= 40; i++) at(-amplitude + 2 * amplitude * i / 40),
    ], Colors.white38);
    s.line(pivot, at(0), Colors.white24);
    s.cylinder(pivot, bob, .015, _white, sides: 6);
    s.sphere(pivot, .06, _yellow, detail: 8);
    s.sphere(bob, .12 + v('mass', 1) * .035, _red, detail: 14);
    s.arrow(
      bob + const V3(0, -.2, 0),
      bob + V3(0, -.35 - _gravity * .008, 0),
      _yellow,
    );
    s.label(bob + const V3(.35, .2, 0), 'Pendulum bob');
    s.label(const V3(-.7, 1.3, 0), 'Pivot');
  }

  void _projectile(ScienceScene s, double t) {
    _floor(s, y: -.85, color: const Color(0xFF3D6B50));
    final speed = v('speed', 15);
    final angle = v('angle', 45) * math.pi / 180;
    final g = _gravity;
    final flight = 2 * speed * math.sin(angle) / g;
    final range = speed * speed * math.sin(2 * angle) / g;
    final height = math.pow(speed * math.sin(angle), 2) / (2 * g);
    final scale = math.min(
      2.5 / math.max(range, .01),
      1.7 / math.max(height, .01),
    );
    V3 at(double time) => V3(
      -1.25 + speed * math.cos(angle) * time * scale,
      -.72 + (speed * math.sin(angle) * time - .5 * g * time * time) * scale,
      0,
    );
    final cycle = t % (flight + 1);
    final now = math.min(cycle, flight);
    s.curve([
      for (var i = 0; i <= 50; i++) at(flight * i / 50),
    ], Colors.white54);
    s.cylinder(
      const V3(-1.25, -.72, 0),
      at(0) + V3(math.cos(angle) * .3, math.sin(angle) * .3, 0),
      .1,
      _grey,
    );
    final p = at(now);
    s.sphere(p, .1, _orange, detail: 12);
    final vx = speed * math.cos(angle);
    final vy = speed * math.sin(angle) - g * now;
    if (cycle < flight) {
      s.arrow(p, p + V3(vx, vy, 0) * (.45 / speed), _cyan);
      s.arrow(p + const V3(0, -.12, 0), p + const V3(0, -.4, 0), _yellow);
    }
    s.cylinder(V3(1.25, -.85, 0), const V3(1.25, -.4, 0), .02, _white);
    s.triangle(
      const V3(1.25, -.4, 0),
      const V3(1.05, -.48, 0),
      const V3(1.25, -.56, 0),
      _red,
    );
    s.label(at(flight / 2) + const V3(0, .15, 0), 'Maximum height');
    s.label(const V3(1.1, -.15, 0), 'Landing point');
    if (cycle < flight) s.label(p, '${_f(now)} s');
  }

  void _waves(ScienceScene s, double t) {
    final amplitude = v('amplitude', .35);
    final frequency = v('frequency', 1);
    final wavelength = v('wavelength', 1.2);
    final second = v('second', 0) > .5;
    double wave(double x, double z) {
      final a =
          amplitude * math.sin(2 * math.pi * (x / wavelength - frequency * t));
      final b = second
          ? amplitude * math.sin(2 * math.pi * (x / wavelength + frequency * t))
          : 0.0;
      return (a + b) * (second ? .6 : 1) * math.cos(z * .65);
    }

    const nx = 24, nz = 8;
    V3 p(int i, int j) {
      final x = -1.4 + 2.8 * i / nx;
      final z = -.8 + 1.6 * j / nz;
      return V3(x, wave(x, z), z);
    }

    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < nz; j++) {
        final a = p(i, j), b = p(i + 1, j);
        final c = p(i, j + 1), d = p(i + 1, j + 1);
        final level = ((a.y / .7) + 1) / 2;
        final color = Color.lerp(
          const Color(0xFF174A8B),
          const Color(0xFF45C4D8),
          level.clamp(0, 1),
        )!;
        s.triangle(a, c, b, color);
        s.triangle(b, c, d, color);
      }
    }
    final marker = V3(0, wave(0, .8) + .08, .8);
    s.sphere(marker, .1, _yellow, detail: 10);
    s.line(const V3(0, -.8, .8), const V3(0, .8, .8), Colors.white38);
    s.label(marker + const V3(0, .3, 0), 'Floating marker');
    s.arrow(const V3(-1.2, -.95, 0), const V3(-.5, -.95, 0), _white);
    s.label(
      const V3(.5, -.8, 0),
      'Wave speed ${_f(frequency * wavelength)} m/s',
    );
  }

  void _circuit(ScienceScene s, double t) {
    final voltage = v('voltage', 6);
    final resistance = v('resistance', 6);
    final closed = v('closed', 1) > .5;
    final current = closed ? voltage / resistance : 0.0;
    const corners = [
      V3(-1.1, -.75, 0),
      V3(-1.1, .75, 0),
      V3(1.1, .75, 0),
      V3(1.1, -.75, 0),
    ];
    for (var i = 0; i < 4; i++) {
      final a = corners[i], b = corners[(i + 1) % 4];
      if (i == 2) {
        const top = V3(1.1, .3, 0), bottom = V3(1.1, -.3, 0);
        s.cylinder(a, top, .035, const Color(0xFFD6A36A));
        s.cylinder(bottom, b, .035, const Color(0xFFD6A36A));
        s.cylinder(bottom, closed ? top : const V3(1.4, .15, 0), .04, _white);
        s.sphere(top, .06, _yellow, detail: 8);
        s.sphere(bottom, .06, _yellow, detail: 8);
      } else {
        s.cylinder(a, b, .035, const Color(0xFFD6A36A));
      }
      if (closed) {
        for (var j = 0; j < 4; j++) {
          final phase = (j / 4 + t * (.12 + current * .12)) % 1;
          s.sphere(
            a + (b - a) * phase + const V3(0, 0, .07),
            .045,
            _cyan,
            detail: 6,
          );
        }
      }
    }
    s.box(
      const V3(-1.1, 0, .03),
      const V3(.38, .7, .35),
      const Color(0xFF344054),
    );
    s.box(const V3(-1.1, .22, .03), const V3(.39, .25, .36), _orange);
    s.cylinder(const V3(-1.1, .35, .03), const V3(-1.1, .43, .03), .09, _white);
    final brightness = (current / 3).clamp(0.0, 1.0);
    final glow = Color.lerp(
      const Color(0xFF777C85),
      const Color(0xFFFFF1A8),
      math.sqrt(brightness),
    )!;
    s.sphere(const V3(0, .78, .05), .25, glow, detail: 14);
    s.cylinder(const V3(0, .4, .05), const V3(0, .57, .05), .12, _grey);
    if (current > 0) {
      for (var i = 0; i < 10; i++) {
        final a = i * math.pi / 5;
        final dir = V3(math.cos(a), math.sin(a), 0);
        s.line(
          const V3(0, .78, .05) + dir * .32,
          const V3(0, .78, .05) + dir * (.36 + .2 * brightness),
          _yellow,
        );
      }
    }
    final resistor = <V3>[const V3(-.45, -.75, .05)];
    for (var i = 0; i < 8; i++) {
      resistor.add(V3(-.35 + i * .1, -.75 + (i.isEven ? .1 : -.1), .05));
    }
    resistor.add(const V3(.45, -.75, .05));
    for (var i = 0; i + 1 < resistor.length; i++) {
      s.cylinder(resistor[i], resistor[i + 1], .035, _purple, sides: 6);
    }
    s.label(const V3(-1.1, -.15, .3), '${_f(voltage, 1)} V');
    s.label(const V3(0, 1.4, 0), 'Lamp');
    s.label(const V3(1.1, .65, .2), closed ? 'Switch closed' : 'Switch open');
    s.label(const V3(0, -.95, .1), 'Resistor ${_f(resistance, 0)} Ω');
  }

  void _fall(ScienceScene s, double t) {
    _floor(s);
    final height = v('height', 10);
    final drag = v('drag', 0) > .5;
    final duration = math.sqrt(2 * height / _gravity);
    final cycle = t % (math.max(duration, 3.5) + 1);
    s.cylinder(const V3(-1.2, -1.1, 0), const V3(-1.2, 1.1, 0), .035, _grey);
    for (var i = 0; i <= 5; i++) {
      final y = -1.0 + i * .4;
      s.line(V3(-1.28, y, 0), V3(-1.08, y, 0), _white);
    }
    s.line(const V3(-1.2, 1, 0), const V3(1.1, 1, 0), Colors.white38);
    for (var i = 0; i < 2; i++) {
      double fallen;
      if (drag) {
        final terminal = i == 0 ? 12.0 : 3.0;
        final k = _gravity / terminal;
        fallen = terminal * cycle - terminal / k * (1 - math.exp(-k * cycle));
      } else {
        fallen = .5 * _gravity * cycle * cycle;
      }
      fallen = fallen.clamp(0, height);
      final y = 1 - 2 * fallen / height;
      final x = i == 0 ? -.35 : .65;
      if (i == 0) {
        s.sphere(V3(x, y, 0), .15, _orange, detail: 12);
      } else {
        s.cylinder(
          V3(x - .13, y - .08, 0),
          V3(x + .13, y + .08, 0),
          .025,
          _white,
        );
        s.cylinder(
          V3(x - .08, y - .04, 0),
          V3(x + .12, y + .08, 0),
          .1,
          _cyan,
          endRadius: .015,
        );
      }
      s.label(V3(x, y + .3, 0), '${_f(height - fallen, 1)} m');
    }
    s.label(const V3(-.8, 1.4, 0), _planet);
  }

  void _lever(ScienceScene s, double t) {
    _floor(s);
    final left = v('leftMass', 4);
    final right = v('rightMass', 2);
    final ld = v('leftDistance', .6);
    final rd = v('rightDistance', 1.2);
    final torque = left * ld - right * rd;
    final target = (torque * .08).clamp(-.4, .4);
    final angle =
        target * (1 - math.exp(-t * 1.8)) +
        .015 * math.sin(t * 3) * math.exp(-t * .3);
    V3 at(double x, [double y = 0]) => V3(
      x * math.cos(angle) - y * math.sin(angle),
      -.15 + x * math.sin(angle) + y * math.cos(angle),
      0,
    );
    s.cylinder(
      const V3(0, -1.1, 0),
      const V3(0, -.2, 0),
      .4,
      _grey,
      sides: 4,
      endRadius: .03,
    );
    s.cylinder(at(-1.4), at(1.4), .07, const Color(0xFFC58C52));
    final l = at(-ld, .22), r = at(rd, .22);
    s.box(l, V3(.25 + left * .025, .25 + left * .025, .3), _blue);
    s.box(r, V3(.25 + right * .025, .25 + right * .025, .3), _orange);
    s.label(l + const V3(0, .35, 0), '${_f(left, 1)} kg');
    s.label(r + const V3(0, .35, 0), '${_f(right, 1)} kg');
    s.label(const V3(0, -.65, .4), 'Fulcrum');
  }

  void _atom(ScienceScene s, double t) {
    final protons = v('protons', 6).round();
    final neutrons = v(
      'neutrons',
      (_massNumbers[protons - 1] - protons).toDouble(),
    ).round();
    final electrons = v('electrons', protons.toDouble()).round();
    final total = protons + neutrons;
    final nucleusRadius = .12 + .055 * math.pow(total, 1 / 3);
    for (var i = 0; i < total; i++) {
      final y = total == 1 ? 0.0 : 1 - 2 * (i + .5) / total;
      final r = math.sqrt(1 - y * y);
      final a = i * 2.399963 + t * .2;
      final p =
          V3(math.cos(a) * r, y, math.sin(a) * r) *
          (total == 1 ? 0 : nucleusRadius);
      final isProton = ((i + 1) * protons ~/ total) != (i * protons ~/ total);
      s.sphere(p, .105, isProton ? _red : _grey, detail: 6);
    }
    final shells = <int>[];
    var remaining = electrons;
    for (final capacity in [2, 8, 8]) {
      if (remaining <= 0) break;
      final count = math.min(capacity, remaining);
      shells.add(count);
      remaining -= count;
    }
    for (var shell = 0; shell < shells.length; shell++) {
      final radius = .62 + shell * .36;
      s.ring(const V3(0, 0, 0), radius, Colors.white38, plane: 'xy');
      for (var j = 0; j < shells[shell]; j++) {
        final a =
            2 * math.pi * j / shells[shell] + t * (1.2 - shell * .25) + shell;
        s.sphere(
          V3(math.cos(a) * radius, math.sin(a) * radius, .12 * math.sin(a * 2)),
          .065,
          _cyan,
          detail: 8,
        );
      }
    }
    s.label(const V3(0, 1.5, 0), _elements[protons - 1].$1);
    s.label(V3(0, -nucleusRadius, .3), 'Nucleus');
  }

  void _molecule(ScienceScene s, double t) {
    final kind = v('molecule', 0).round();
    final atoms = <(V3, String)>[];
    final bonds = <(int, int, int)>[];
    switch (kind) {
      case 0:
        atoms.addAll([
          (const V3(0, .25, 0), 'O'),
          (const V3(-.72, -.32, 0), 'H'),
          (const V3(.72, -.32, 0), 'H'),
        ]);
        bonds.addAll([(0, 1, 1), (0, 2, 1)]);
      case 1:
        atoms.addAll([
          (const V3(0, 0, 0), 'C'),
          (const V3(-.95, 0, 0), 'O'),
          (const V3(.95, 0, 0), 'O'),
        ]);
        bonds.addAll([(0, 1, 2), (0, 2, 2)]);
      case 2:
        atoms.add((const V3(0, 0, 0), 'C'));
        for (final p in const [
          V3(1, 1, 1),
          V3(1, -1, -1),
          V3(-1, 1, -1),
          V3(-1, -1, 1),
        ]) {
          atoms.add((p.unit * .95, 'H'));
          bonds.add((0, atoms.length - 1, 1));
        }
      case 3:
        atoms.add((const V3(0, .25, 0), 'N'));
        for (var i = 0; i < 3; i++) {
          final a = i * 2 * math.pi / 3;
          atoms.add((V3(math.cos(a) * .85, -.25, math.sin(a) * .85), 'H'));
          bonds.add((0, i + 1, 1));
        }
      case 4:
        atoms.addAll([(const V3(-.5, 0, 0), 'O'), (const V3(.5, 0, 0), 'O')]);
        bonds.add((0, 1, 2));
      case 5:
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          atoms.add((V3(math.cos(a) * .65, math.sin(a) * .65, 0), 'C'));
        }
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          atoms.add((V3(math.cos(a) * 1.15, math.sin(a) * 1.15, 0), 'H'));
          bonds.add((i, (i + 1) % 6, i.isEven ? 2 : 1));
          bonds.add((i, i + 6, 1));
        }
      case 6:
        atoms.addAll([
          (const V3(-.55, 0, 0), 'C'),
          (const V3(.25, 0, 0), 'C'),
          (const V3(.95, .55, 0), 'O'),
          (const V3(1.35, .15, .2), 'H'),
          (const V3(-.95, .65, 0), 'H'),
          (const V3(-.85, -.4, .55), 'H'),
          (const V3(-.85, -.4, -.55), 'H'),
          (const V3(.4, -.65, .35), 'H'),
          (const V3(.4, -.45, -.6), 'H'),
        ]);
        bonds.addAll([
          (0, 1, 1),
          (1, 2, 1),
          (2, 3, 1),
          (0, 4, 1),
          (0, 5, 1),
          (0, 6, 1),
          (1, 7, 1),
          (1, 8, 1),
        ]);
    }
    final angle = t * .65;
    final separation = v('separation', 0);
    V3 transform(V3 p, int i) {
      final q = p * (1 + separation) + V3(0, .025 * math.sin(t * 4 + i), 0);
      return V3(
        q.x * math.cos(angle) + q.z * math.sin(angle),
        q.y,
        -q.x * math.sin(angle) + q.z * math.cos(angle),
      );
    }

    for (final b in bonds) {
      final a = transform(atoms[b.$1].$1, b.$1);
      final c = transform(atoms[b.$2].$1, b.$2);
      for (var k = 0; k < b.$3; k++) {
        final offset = V3(0, (k - (b.$3 - 1) / 2) * .11, 0);
        s.cylinder(a + offset, c + offset, .045, _grey);
      }
    }
    final labelled = <String>{};
    for (var i = 0; i < atoms.length; i++) {
      final symbol = atoms[i].$2;
      final p = transform(atoms[i].$1, i);
      final color = switch (symbol) {
        'O' => _red,
        'C' => _carbon,
        'N' => _blue,
        _ => _white,
      };
      s.sphere(p, symbol == 'H' ? .16 : .27, color, detail: 12);
      if (labelled.add(symbol)) {
        s.label(p + const V3(0, .35, 0), switch (symbol) {
          'O' => 'Oxygen',
          'C' => 'Carbon',
          'N' => 'Nitrogen',
          _ => 'Hydrogen',
        });
      }
    }
  }

  String get _state {
    final temp = v('temperature', 25);
    if (temp < 0) return 'Solid';
    if (temp < 100) return 'Liquid';
    return 'Gas';
  }

  void _matter(ScienceScene s, double t) {
    final temp = v('temperature', 25);
    final state = _state;
    const x = 1.15, y = 1.05, z = .65;
    final corners = [
      const V3(-x, -y, -z),
      const V3(x, -y, -z),
      const V3(x, y, -z),
      const V3(-x, y, -z),
      const V3(-x, -y, z),
      const V3(x, -y, z),
      const V3(x, y, z),
      const V3(-x, y, z),
    ];
    for (final e in const [
      (0, 1),
      (1, 2),
      (2, 3),
      (3, 0),
      (4, 5),
      (5, 6),
      (6, 7),
      (7, 4),
      (0, 4),
      (1, 5),
      (2, 6),
      (3, 7),
    ]) {
      s.cylinder(corners[e.$1], corners[e.$2], .018, _grey, sides: 4);
    }
    for (var i = 0; i < 24; i++) {
      final ix = i % 4, iy = (i ~/ 4) % 3, iz = i ~/ 12;
      final lattice = V3(-.72 + ix * .48, -.78 + iy * .48, -.25 + iz * .5);
      V3 p;
      if (state == 'Solid') {
        final jitter = .015 + (temp + 40) / 40 * .025;
        p =
            lattice +
            V3(
              math.sin(t * 8 + i) * jitter,
              math.cos(t * 7 + i * 2) * jitter,
              math.sin(t * 6 + i * 3) * jitter,
            );
      } else if (state == 'Liquid') {
        final speed = .5 + temp / 60;
        p = V3(
          lattice.x + .22 * math.sin(t * speed + i * 1.7),
          -.45 + (lattice.y + .3) * .65 + .18 * math.cos(t * speed * 1.2 + i),
          lattice.z + .2 * math.sin(t * speed + i * .8),
        );
      } else {
        final speed = 1 + (temp - 100) / 50;
        double bounce(double value) {
          final m = value % 2;
          return (m < 1 ? m : 2 - m) * 2 - 1;
        }

        p = V3(
          bounce(i * .37 + t * speed * .31) * 1.0,
          bounce(i * .61 + t * speed * .27) * .9,
          bounce(i * .23 + t * speed * .35) * .5,
        );
      }
      s.sphere(
        p,
        .105,
        state == 'Solid'
            ? const Color(0xFFB9E6FA)
            : state == 'Liquid'
            ? _blue
            : _orange,
        detail: 8,
      );
      s.sphere(p + const V3(.12, .06, 0), .055, _white, detail: 6);
      s.sphere(p + const V3(-.1, .08, .03), .055, _white, detail: 6);
    }
    s.label(const V3(0, 1.4, 0), '$state · ${_f(temp, 0)} °C');
  }

  double _smooth(double x) {
    final c = x.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  void _reaction(ScienceScene s, double t) {
    final phase = (t % 8) / 8;
    final progress = _smooth((phase - .25) / .4);
    final start = <V3>[
      const V3(-1.2, .65, 0),
      const V3(-.65, .65, 0),
      const V3(-1.2, -.65, 0),
      const V3(-.65, -.65, 0),
      const V3(.65, 0, 0),
      const V3(1.2, 0, 0),
    ];
    final end = <V3>[
      const V3(-1.2, -.3, 0),
      const V3(-.2, -.3, 0),
      const V3(.2, -.3, 0),
      const V3(1.2, -.3, 0),
      const V3(-.7, .15, 0),
      const V3(.7, .15, 0),
    ];
    final points = [
      for (var i = 0; i < 6; i++)
        start[i] +
            (end[i] - start[i]) * progress +
            V3(
              0,
              math.sin(t * 2 + i) * .04 +
                  math.sin(progress * math.pi) * (i.isEven ? .3 : -.3),
              math.sin(progress * math.pi) * (i % 3 - 1) * .3,
            ),
    ];
    if (progress < .15) {
      for (final b in const [(0, 1), (2, 3), (4, 5)]) {
        s.cylinder(points[b.$1], points[b.$2], .05, _grey);
      }
    } else if (progress > .85) {
      for (final b in const [(0, 4), (1, 4), (2, 5), (3, 5)]) {
        s.cylinder(points[b.$1], points[b.$2], .05, _grey);
      }
    }
    for (var i = 0; i < 6; i++) {
      s.sphere(points[i], i < 4 ? .17 : .27, i < 4 ? _white : _red, detail: 12);
    }
    if (progress > .1 && progress < .9) {
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6;
        final r = .2 + progress * .8;
        s.sphere(
          V3(math.cos(a) * r, math.sin(a) * r, .4),
          .035,
          _yellow,
          detail: 6,
        );
      }
    }
    s.label(
      const V3(0, 1.3, 0),
      progress < .15
          ? '2 H₂ + O₂'
          : progress > .85
          ? '2 H₂O'
          : 'Atoms rearranging',
    );
    s.label(const V3(-.7, -1, 0), 'Hydrogen: white');
    s.label(const V3(.7, -1, 0), 'Oxygen: red');
  }

  Color _phColor(double ph) {
    const colors = [
      Color(0xFFD32F2F),
      Color(0xFFF57C00),
      Color(0xFFFBC02D),
      Color(0xFF43A047),
      Color(0xFF1E88E5),
      Color(0xFF5E35B1),
      Color(0xFF8E24AA),
    ];
    final x = (ph / 14 * 6).clamp(0.0, 6.0);
    final i = math.min(5, x.floor());
    return Color.lerp(colors[i], colors[i + 1], x - i)!;
  }

  void _acid(ScienceScene s, double t) {
    final ph = v('ph', 7);
    final color = _phColor(ph);
    s.cylinder(
      const V3(0, -1.1, 0),
      const V3(0, -.98, 0),
      .8,
      _grey,
      sides: 20,
    );
    // Draw a cutaway beaker so the ions remain visible.
    for (var i = 0; i < 20; i++) {
      final a = math.pi + i * math.pi / 20;
      final b = math.pi + (i + 1) * math.pi / 20;
      final p = V3(math.cos(a) * .78, -.98, math.sin(a) * .78);
      final q = V3(math.cos(b) * .78, -.98, math.sin(b) * .78);
      s.triangle(p, q, q + const V3(0, 1.4, 0), color.withValues(alpha: 1));
      s.triangle(p, q + const V3(0, 1.4, 0), p + const V3(0, 1.4, 0), color);
    }
    s.ring(const V3(0, .85, 0), .8, _white);
    s.ring(const V3(0, .42, 0), .78, color);
    for (final x in [-.8, .8]) {
      s.cylinder(V3(x, -.98, 0), V3(x, .85, 0), .025, _white);
    }
    final acidic = ((7 - ph) / 7).clamp(0.0, 1.0);
    final basic = ((ph - 7) / 7).clamp(0.0, 1.0);
    final hCount = 2 + (acidic * 10).round();
    final ohCount = 2 + (basic * 10).round();
    for (var i = 0; i < hCount + ohCount; i++) {
      final a = t * (.5 + (i % 3) * .15) + i * 2.4;
      final p = V3(
        math.cos(a) * (.25 + (i % 4) * .13),
        -.75 + (i * .618 % 1) * 1.05 + .06 * math.sin(t + i),
        .15 + .35 * math.sin(a).abs(),
      );
      if (i < hCount) {
        s.sphere(p, .09, _yellow, detail: 8);
      } else {
        s.sphere(p, .09, const Color(0xFF102A56), detail: 8);
        s.sphere(p + const V3(.1, 0, 0), .05, _white, detail: 6);
      }
    }
    final drop = (t % 1.5) / 1.5;
    s.cylinder(
      const V3(0, 1.35, 0),
      const V3(0, .95, 0),
      .08,
      _grey,
      endRadius: .025,
    );
    if (t > 0) {
      s.sphere(V3(0, .9 - drop * .45, 0), .055, color, detail: 8);
    }
    s.label(const V3(.85, 1.2, 0), 'pH ${_f(ph, 1)}');
    s.label(const V3(-.85, -1.2, .5), 'H⁺');
    s.label(const V3(.85, -1.2, .5), 'OH⁻');
  }

  void _cell(ScienceScene s, double t) {
    final plant = _experiment == 'Plant cell';
    final selected = v('organelle', 0).round();
    if (plant) {
      s.box(
        const V3(0, 0, -.45),
        const V3(2.8, 2.2, .15),
        const Color(0xFF2E7D50),
      );
      s.box(
        const V3(0, 0, -.35),
        const V3(2.6, 2, .1),
        const Color(0xFFB5DDB0),
      );
      s.box(const V3(0, -1.08, 0), const V3(2.8, .12, .9), _green);
      s.box(const V3(0, 1.08, 0), const V3(2.8, .12, .9), _green);
      s.box(const V3(-1.38, 0, 0), const V3(.12, 2.2, .9), _green);
      s.box(const V3(1.38, 0, 0), const V3(.12, 2.2, .9), _green);
      s.box(
        const V3(.2, .05, -.22),
        const V3(1.05, .95, .2),
        const Color(0xFF75BDE0),
      );
    } else {
      for (var i = 0; i < 40; i++) {
        final a = i * 2 * math.pi / 40;
        final b = (i + 1) * 2 * math.pi / 40;
        V3 edge(double angle) {
          final r = 1 + .025 * math.sin(angle * 5 + t * 2);
          return V3(math.cos(angle) * 1.4 * r, math.sin(angle) * 1.1 * r, -.3);
        }

        s.triangle(
          const V3(0, 0, -.3),
          edge(a),
          edge(b),
          const Color(0xFFE8C9A8),
        );
        s.cylinder(edge(a), edge(b), .045, _orange, sides: 6);
      }
    }

    final nucleus = plant ? const V3(-.8, .25, 0) : const V3(-.15, .1, 0);
    s.sphere(nucleus, .32, _purple, detail: 14);
    s.sphere(
      nucleus + const V3(.08, .04, .27),
      .11,
      const Color(0xFF5E3A9E),
      detail: 8,
    );

    final mitochondria = plant
        ? const [V3(.95, -.55, 0), V3(-.75, -.7, 0)]
        : const [V3(.75, .45, 0), V3(.7, -.55, 0), V3(-.85, -.4, 0)];
    for (var i = 0; i < mitochondria.length; i++) {
      final p = mitochondria[i] + V3(0, .04 * math.sin(t + i), 0);
      s.cylinder(
        p + const V3(-.15, 0, 0),
        p + const V3(.15, 0, 0),
        .12,
        _orange,
        sides: 10,
      );
      s.sphere(p + const V3(-.15, 0, 0), .12, _orange, detail: 8);
      s.sphere(p + const V3(.15, 0, 0), .12, _orange, detail: 8);
      s.curve([
        for (var j = 0; j <= 8; j++)
          p + V3(-.18 + j * .045, j.isEven ? .05 : -.05, .13),
      ], _red);
    }

    final chloroplasts = const [
      V3(-.85, .8, 0),
      V3(.1, .8, 0),
      V3(.95, .65, 0),
      V3(.2, -.75, 0),
    ];
    if (plant) {
      for (var i = 0; i < chloroplasts.length; i++) {
        final p = chloroplasts[i] + V3(.04 * math.cos(t + i), 0, 0);
        s.cylinder(
          p + const V3(-.13, 0, 0),
          p + const V3(.13, 0, 0),
          .12,
          const Color(0xFF278B45),
          sides: 10,
        );
        s.sphere(
          p + const V3(-.13, 0, 0),
          .12,
          const Color(0xFF278B45),
          detail: 8,
        );
        s.sphere(
          p + const V3(.13, 0, 0),
          .12,
          const Color(0xFF278B45),
          detail: 8,
        );
      }
    } else {
      for (var i = 0; i < 3; i++) {
        s.sphere(V3(-.65 + i * .18, .65, 0), .09, _red, detail: 8);
      }
      for (var k = 0; k < 3; k++) {
        s.curve(
          [
            for (var j = 0; j <= 12; j++)
              V3(
                -.15 + math.cos(-1 + j / 6) * (.45 + k * .1),
                .1 + math.sin(-1 + j / 6) * (.45 + k * .1),
                -.05,
              ),
          ],
          _purple,
          width: 3,
        );
      }
    }
    for (var i = 0; i < 16; i++) {
      final a = i * 2.4 + t * .25;
      final p = V3(math.cos(a) * (1.0 + .08 * (i % 3)), math.sin(a) * .85, .15);
      s.sphere(p, .035, const Color(0xFF795548), detail: 6);
    }
    final names = _organelles;
    final positions = <V3>[
      nucleus + const V3(0, .4, .2),
      mitochondria.first + const V3(0, .25, .2),
      plant ? chloroplasts[1] + const V3(0, .25, .2) : const V3(-.5, .9, .2),
      plant ? const V3(.2, .1, .2) : const V3(.4, .1, .2),
      plant ? const V3(1.3, 1.3, 0) : const V3(1.2, .9, 0),
    ];
    if (selected == 0) {
      for (var i = 0; i < names.length; i++) {
        s.label(positions[i], names[i]);
      }
    } else {
      final index = selected - 1;
      final p = positions[index];
      s.ring(
        p + const V3(0, -.25, .25),
        .3 + .04 * math.sin(t * 4),
        _yellow,
        plane: 'xy',
      );
      s.label(p + const V3(0, .15, .3), names[index]);
    }
  }

  List<String> get _organelles => _experiment == 'Plant cell'
      ? ['Nucleus', 'Mitochondrion', 'Chloroplast', 'Vacuole', 'Cell wall']
      : [
          'Nucleus',
          'Mitochondrion',
          'Lysosome',
          'Endoplasmic reticulum',
          'Cell membrane',
        ];

  void _dna(ScienceScene s, double t) {
    final unzip = v('unzip', 0);
    const bases = ['A', 'T', 'G', 'C'];
    const pairs = {'A': 'T', 'T': 'A', 'G': 'C', 'C': 'G'};
    const colors = {'A': _red, 'T': _green, 'G': _yellow, 'C': _blue};
    final left = <V3>[], right = <V3>[];
    for (var i = 0; i < 22; i++) {
      final y = -1.3 + i * 2.6 / 21;
      final a = i * .48 + t;
      final separation = unzip * .45 * (1 - (y / 1.5).abs()).clamp(0, 1);
      final p = V3(math.cos(a) * .55 - separation, y, math.sin(a) * .55);
      final q = V3(-math.cos(a) * .55 + separation, y, -math.sin(a) * .55);
      left.add(p);
      right.add(q);
      final base = bases[(i * 3 + i ~/ 2) % 4];
      final middle = (p + q) * .5;
      s.cylinder(
        p,
        p + (middle - p) * (1 - unzip * .7),
        .035,
        colors[base]!,
        sides: 6,
      );
      s.cylinder(
        q,
        q + (middle - q) * (1 - unzip * .7),
        .035,
        colors[pairs[base]]!,
        sides: 6,
      );
      s.sphere(p, .075, _cyan, detail: 6);
      s.sphere(q, .075, _purple, detail: 6);
    }
    for (var i = 0; i < 21; i++) {
      s.cylinder(left[i], left[i + 1], .045, _cyan, sides: 6);
      s.cylinder(right[i], right[i + 1], .045, _purple, sides: 6);
    }
    s.label(const V3(0, 1.5, 0), 'DNA double helix');
    s.label(const V3(-1, 0, 0), 'Backbone');
    s.label(const V3(1, -.5, 0), 'Base pairs');
  }

  void _photosynthesis(ScienceScene s, double t) {
    final light = v('light', .7);
    final water = v('water', .7);
    final rate = math.min(light, water);
    s.box(
      const V3(0, -1.1, 0),
      const V3(2.8, .3, 1.3),
      const Color(0xFF795548),
    );
    s.box(const V3(0, -.93, 0), const V3(2.8, .06, 1.3), _green);
    s.sphere(const V3(-1.05, 1.05, -.3), .25, _yellow, detail: 12);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + t * .2;
      final d = V3(math.cos(a), math.sin(a), 0);
      s.line(
        const V3(-1.05, 1.05, -.3) + d * .32,
        const V3(-1.05, 1.05, -.3) + d * (.4 + light * .12),
        _yellow,
      );
    }
    s.cylinder(
      const V3(0, -.95, 0),
      const V3(0, .65, 0),
      .07,
      const Color(0xFF388E3C),
    );
    for (var i = 0; i < 4; i++) {
      final side = i.isEven ? -1.0 : 1.0;
      final y = -.55 + i * .32;
      final end = V3(side * .65, y + .25 + .04 * math.sin(t + i), .05);
      s.cylinder(
        V3(0, y, 0),
        end,
        .18,
        const Color(0xFF43A047),
        endRadius: .015,
      );
    }
    for (var i = 0; i < 5; i++) {
      final x = -.6 + i * .3;
      s.cylinder(
        const V3(0, -.95, .1),
        V3(x, -1.2, .68),
        .025,
        const Color(0xFFD7B98E),
      );
    }
    final count = (rate * 10).round();
    for (var i = 0; i < count; i++) {
      final phase = (t * .3 + i / math.max(1, count)) % 1;
      s.sphere(
        V3(1.25 - phase * .75, .1 + (i % 3) * .2, .2),
        .055,
        _grey,
        detail: 6,
      );
      s.sphere(
        V3(.55 + phase * .5, .45 + phase * .8, .1),
        .055,
        _cyan,
        detail: 6,
      );
      s.sphere(V3(.02, -.95 + phase * 1.4, .1), .04, _blue, detail: 6);
      s.sphere(
        V3(-.9 + phase * .8, .95 - phase * .65, .1),
        .035,
        _yellow,
        detail: 6,
      );
    }
    s.label(const V3(-1.05, 1.5, 0), 'Sunlight');
    s.label(const V3(1.05, .05, .2), 'Carbon dioxide');
    s.label(const V3(1, 1.35, .1), 'Oxygen');
    s.label(const V3(-.65, -1.1, .7), 'Water');
  }

  void _division(ScienceScene s, double t) {
    final stage = (t / 2).floor() % 5;
    const names = [
      'Interphase',
      'Prophase',
      'Metaphase',
      'Anaphase',
      'Telophase',
    ];
    final local = (t / 2) % 1;
    if (stage == 4) {
      final d = .55 + .25 * _smooth(local);
      for (final side in [-1.0, 1.0]) {
        final c = V3(side * d, 0, -.2);
        s.ring(c, .65, _cyan, plane: 'xy');
        s.sphere(c, .3, _purple, detail: 12);
        s.label(
          c + const V3(0, .85, 0),
          side < 0 ? 'Daughter cell 1' : 'Daughter cell 2',
        );
      }
    } else {
      final stretch = stage == 3 ? 1 + .2 * local : 1.0;
      s.curve(
        [
          for (var i = 0; i <= 60; i++)
            V3(
              math.cos(i * math.pi / 30) * 1.35 * stretch / 1.1,
              math.sin(i * math.pi / 30) * .95,
              -.2,
            ),
        ],
        _cyan,
        width: 3,
      );
      if (stage == 0) {
        s.sphere(const V3(0, 0, -.1), .5, const Color(0xFF6D5A9C), detail: 14);
      }
      for (var i = 0; i < 4; i++) {
        final y = -.55 + i * .36;
        V3 c;
        if (stage == 0) {
          c = V3(math.sin(i * 2 + t) * .2, y * .5, .4);
        } else if (stage == 1) {
          c = V3(math.cos(i * 1.8) * .5, y, 0);
        } else if (stage == 2) {
          c = V3(0, y, 0);
        } else {
          c = V3(0, y, 0);
        }
        final split = stage == 3 ? .1 + .75 * _smooth(local) : .07;
        for (final side in [-1.0, 1.0]) {
          final p = c + V3(side * split, 0, 0);
          final color = side < 0 ? _red : _purple;
          s.cylinder(
            p + const V3(-.08, -.13, 0),
            p + const V3(.08, .13, 0),
            .045,
            color,
          );
          s.cylinder(
            p + const V3(-.08, .13, 0),
            p + const V3(.08, -.13, 0),
            .045,
            color,
          );
          if (stage >= 2) {
            s.line(V3(side * 1.2, 0, -.1), p, Colors.white38);
          }
        }
      }
    }
    s.label(const V3(0, 1.4, 0), names[stage]);
  }

  void _cloud(ScienceScene s, V3 c, double size) {
    s.sphere(c, .2 * size, _white, detail: 10);
    s.sphere(c + V3(.22 * size, .08 * size, 0), .26 * size, _white, detail: 10);
    s.sphere(c + V3(.46 * size, 0, 0), .19 * size, _white, detail: 10);
  }

  void _waterCycle(ScienceScene s, double t) {
    final heat = v('heat', 1);
    s.box(const V3(-.7, -1, 0), const V3(1.4, .25, 1.3), _blue);
    s.box(
      const V3(.7, -1, 0),
      const V3(1.4, .25, 1.3),
      const Color(0xFF6D8B4E),
    );
    s.cylinder(
      const V3(.85, -.88, -.2),
      const V3(.85, .25, -.2),
      .65,
      const Color(0xFF8D7965),
      sides: 7,
      endRadius: .03,
    );
    s.cylinder(
      const V3(.85, -.05, -.2),
      const V3(.85, .26, -.2),
      .18,
      _white,
      sides: 7,
      endRadius: .01,
    );
    s.sphere(const V3(-1.15, 1.1, -.4), .23, _yellow, detail: 12);
    _cloud(s, V3(.25 + .08 * math.sin(t * .4), .85, 0), 1.1);
    s.curve(
      const [
        V3(.8, -.2, .25),
        V3(.55, -.6, .4),
        V3(.25, -.85, .5),
        V3(0, -.86, .5),
      ],
      _cyan,
      width: 5,
    );
    s.cylinder(
      const V3(.25, -.88, -.3),
      const V3(.25, -.5, -.3),
      .04,
      const Color(0xFF795548),
    );
    s.sphere(const V3(.25, -.4, -.3), .18, _green, detail: 8);

    final count = (8 * heat).round();
    for (var i = 0; i < count; i++) {
      final p = (t * .22 + i / count) % 1;
      s.sphere(
        V3(-.85 + p * 1.1 + .08 * math.sin(p * 8), -.8 + p * 1.6, .2),
        .035,
        _cyan,
        detail: 6,
      );
      final rain = (t * .8 + i / count) % 1;
      final x = .4 + (i % 4) * .18;
      s.line(
        V3(x, .7 - rain * 1.4, .45),
        V3(x - .02, .62 - rain * 1.4, .45),
        const Color(0xFF8CCBFF),
        width: 2,
      );
    }
    s.label(const V3(-.9, .1, .3), 'Evaporation');
    s.label(const V3(.5, 1.4, 0), 'Condensation');
    s.label(const V3(1.1, .1, .5), 'Precipitation');
    s.label(const V3(.5, -.9, .7), 'Runoff');
    s.label(const V3(-.8, -1.1, .7), 'Ocean');
  }

  void _dayNight(ScienceScene s, double t) {
    final tilt = v('tilt', 23.5) * math.pi / 180;
    final orbit = t * .25 + v('season', 0) * math.pi / 2;
    s.sphere(const V3(0, 0, 0), .32, _yellow, detail: 14);
    s.ring(const V3(0, 0, 0), 1.15, Colors.white38);
    final earth = V3(math.cos(orbit) * 1.15, 0, math.sin(orbit) * 1.15);
    final sunDir = (earth * -1).unit;
    const radius = .38;
    V3 point(int i, int j) {
      final lat = -math.pi / 2 + math.pi * i / 12;
      final lon = 2 * math.pi * j / 20;
      final x = math.cos(lat) * math.cos(lon);
      final y = math.sin(lat);
      final z = math.cos(lat) * math.sin(lon);
      return earth +
          V3(
                x * math.cos(tilt) - y * math.sin(tilt),
                x * math.sin(tilt) + y * math.cos(tilt),
                z,
              ) *
              radius;
    }

    for (var i = 0; i < 12; i++) {
      for (var j = 0; j < 20; j++) {
        final a = point(i, j), b = point(i + 1, j);
        final c = point(i, j + 1), d = point(i + 1, j + 1);
        final center = (a + d) * .5;
        final normal = (center - earth).unit;
        final lat = -math.pi / 2 + math.pi * (i + .5) / 12;
        final lon = 2 * math.pi * (j + .5) / 20 - t * 1.5;
        final land =
            math.sin(lon * 2 + math.sin(lat * 3)) * math.cos(lat * 3) +
                .4 * math.sin(lon * 3 + lat * 2) >
            .35;
        var color = lat.abs() > 1.25
            ? _white
            : land
            ? _green
            : _blue;
        if (normal.dot(sunDir) < 0) {
          color = Color.lerp(color, const Color(0xFF080D1C), .72)!;
        }
        if (i > 0) s.triangle(a, b, c, color);
        if (i < 11) s.triangle(b, d, c, color);
      }
    }
    final axis = V3(-math.sin(tilt), math.cos(tilt), 0);
    s.cylinder(earth - axis * .55, earth + axis * .55, .015, _white);
    for (var i = -1; i <= 1; i++) {
      final perpendicular = V3(-sunDir.z, 0, sunDir.x);
      final start = sunDir * .45 + perpendicular * (i * .15);
      s.line(
        start,
        earth - sunDir * .48 + perpendicular * (i * .15),
        const Color(0x88FFC94D),
      );
    }
    s.label(const V3(0, .5, 0), 'Sun');
    s.label(earth + const V3(0, .7, 0), 'Earth');
  }

  void _earthLayers(ScienceScene s, double t) {
    const radii = [.3, .6, .98, 1.08];
    const colors = [
      Color(0xFFFFE08A),
      Color(0xFFF28C38),
      Color(0xFFC45136),
      Color(0xFF4C9A70),
    ];
    const names = ['Inner core', 'Outer core', 'Mantle', 'Crust'];
    final explode = v('explode', 0);
    final selected = v('layer', 0).round();
    for (var layer = 3; layer >= 0; layer--) {
      final r = radii[layer];
      final offset = V3((3 - layer) * -.0, 0, 0);
      // Cutaway hemispheres reveal the internal layers.
      final shift = offset + V3(layer * .0, 0, -layer * explode * .25);
      final depth = -layer * .12 + (3 - layer) * explode * .35;
      final center = V3(shift.x, 0, depth);
      for (var i = 0; i < 40; i++) {
        final a = i * 2 * math.pi / 40;
        final b = (i + 1) * 2 * math.pi / 40;
        final inner = layer == 0 ? 0.0 : radii[layer - 1];
        final p0 = center + V3(math.cos(a) * inner, math.sin(a) * inner, 0);
        final p1 = center + V3(math.cos(a) * r, math.sin(a) * r, 0);
        final p2 = center + V3(math.cos(b) * r, math.sin(b) * r, 0);
        final p3 = center + V3(math.cos(b) * inner, math.sin(b) * inner, 0);
        var color = colors[layer];
        if (selected != 0 && selected != layer + 1) {
          color = Color.lerp(color, const Color(0xFF263244), .55)!;
        }
        s.triangle(p0, p1, p2, color);
        s.triangle(p0, p2, p3, color);
        final back = const V3(0, 0, -.18);
        s.triangle(
          p1,
          p1 + back,
          p2 + back,
          Color.lerp(color, Colors.black, .25)!,
        );
        s.triangle(p1, p2 + back, p2, Color.lerp(color, Colors.black, .25)!);
      }
      final angle = [-.8, .1, 1.0, 2.5][layer];
      final mid = layer == 0 ? 0.0 : (r + radii[layer - 1]) / 2;
      s.label(
        center + V3(math.cos(angle) * mid, math.sin(angle) * mid + .1, .05),
        names[layer],
      );
    }
    for (var i = 0; i < 12; i++) {
      final a = t * .5 + i * math.pi / 6;
      final r = .78 + .1 * math.sin(a * 3);
      s.sphere(
        V3(math.cos(a) * r, math.sin(a) * r, .12 + explode * .35),
        .035,
        _yellow,
        detail: 6,
      );
    }
  }

  void _volcano(ScienceScene s, double t) {
    final intensity = v('intensity', .6);
    s.box(
      const V3(0, -1.1, 0),
      const V3(2.8, .2, 1.6),
      const Color(0xFF6D5A48),
    );
    s.cylinder(
      const V3(0, -1, 0),
      const V3(0, .35, 0),
      1.05,
      const Color(0xFF796454),
      sides: 16,
      endRadius: .25,
    );
    s.cylinder(
      const V3(0, .34, 0),
      const V3(0, .38, 0),
      .23,
      _orange,
      sides: 16,
    );
    for (var k = 0; k < 3; k++) {
      final angle = math.pi / 2 + (k - 1) * .55;
      final points = <V3>[];
      for (var j = 0; j <= 10; j++) {
        final p = j / 10;
        final r = .25 + .8 * p + .015;
        final a = angle + .08 * math.sin(p * 9 + k);
        points.add(V3(math.cos(a) * r, .35 - 1.35 * p, math.sin(a) * r));
      }
      for (var j = 0; j + 1 < points.length; j++) {
        s.cylinder(
          points[j],
          points[j + 1],
          .025 + intensity * .035,
          _orange,
          sides: 5,
        );
      }
    }
    final count = (intensity * 22).round();
    for (var i = 0; i < count; i++) {
      final p = (t * .65 + i / math.max(1, count)) % 1;
      final a = i * 2.399;
      final spread = p * (.3 + intensity * .6);
      s.sphere(
        V3(
          math.cos(a) * spread,
          .4 + (1.0 + intensity * .5) * 3.2 * p * (1 - p),
          math.sin(a) * spread,
        ),
        .045 + (i % 3) * .015,
        i.isEven ? _yellow : _red,
        detail: 6,
      );
    }
    for (var i = 0; i < 6; i++) {
      final p = (t * .18 + i / 6) % 1;
      s.sphere(
        V3(p * .45, .65 + p * .8, -.2),
        .1 + p * .2,
        Color.lerp(const Color(0xFF555B64), const Color(0xFF9AA0A8), p)!,
        detail: 8,
      );
    }
    s.label(const V3(-.65, .65, 0), 'Crater');
    s.label(const V3(.8, -.45, .7), 'Lava');
    s.label(const V3(.65, 1.45, 0), 'Ash cloud');
  }

  Widget _slider(
    String key,
    String label,
    double fallback,
    double min,
    double max, {
    String unit = '',
    int divisions = 0,
    int digits = 1,
    bool resetTime = false,
  }) {
    final value = v(key, fallback);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: mathText(context, size: 13))),
            Text(
              '${_f(value, digits)}${unit.isEmpty ? '' : ' $unit'}',
              style: mathText(context, size: 13, color: mathAccent(context)),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions > 0 ? divisions : null,
          activeColor: AppColors.primary,
          onChanged: (n) => setState(() {
            _values[key] = n;
            if (resetTime) _time = 0;
          }),
        ),
      ],
    );
  }

  Widget _choice(
    String key,
    String label,
    List<String> options, {
    int fallback = 0,
  }) {
    return MathSelect(
      label: label,
      value: options[v(key, fallback.toDouble()).round()],
      options: options,
      onChanged: (selected) => setState(() {
        _values[key] = options.indexOf(selected).toDouble();
        _time = 0;
      }),
    );
  }

  Widget _switch(String key, String label, bool fallback) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: mathText(context, size: 13)),
      value: v(key, fallback ? 1 : 0) > .5,
      activeTrackColor: AppColors.primary,
      onChanged: (n) => setState(() {
        _values[key] = n ? 1 : 0;
        _time = 0;
      }),
    );
  }

  Widget _planetChoice() => _choice(
    'planet',
    mt(context, 'Mahali', 'Location'),
    const ['Earth', 'Moon', 'Mars', 'Jupiter'],
  );

  List<Widget> _controls() {
    switch (_experiment) {
      case 'Pendulum':
        return [
          _planetChoice(),
          _slider('length', 'Length', 1, .3, 2, unit: 'm'),
          _slider('angle', 'Starting angle', 30, 5, 60, unit: '°', digits: 0),
          _slider('mass', 'Mass', 1, .5, 3, unit: 'kg'),
          _slider('damping', 'Damping', 0, 0, .5, digits: 2),
        ];
      case 'Projectile motion':
        return [
          _planetChoice(),
          _slider(
            'speed',
            'Launch speed',
            15,
            5,
            30,
            unit: 'm/s',
            resetTime: true,
          ),
          _slider(
            'angle',
            'Launch angle',
            45,
            10,
            80,
            unit: '°',
            digits: 0,
            resetTime: true,
          ),
        ];
      case 'Waves':
        return [
          _slider('amplitude', 'Amplitude', .35, .1, .6, unit: 'm', digits: 2),
          _slider('frequency', 'Frequency', 1, .2, 2, unit: 'Hz'),
          _slider('wavelength', 'Wavelength', 1.2, .5, 2, unit: 'm'),
          _switch('second', 'Add an opposing wave', false),
        ];
      case 'Electric circuit':
        return [
          _switch('closed', 'Close the switch', true),
          _slider('voltage', 'Voltage', 6, 1, 12, unit: 'V'),
          _slider('resistance', 'Resistance', 6, 2, 30, unit: 'Ω', digits: 0),
        ];
      case 'Free fall':
        return [
          _planetChoice(),
          _slider(
            'height',
            'Drop height',
            10,
            2,
            30,
            unit: 'm',
            resetTime: true,
          ),
          _switch('drag', 'Include air resistance', false),
        ];
      case 'Levers':
        return [
          _slider(
            'leftMass',
            'Left mass',
            4,
            1,
            10,
            unit: 'kg',
            resetTime: true,
          ),
          _slider(
            'leftDistance',
            'Left distance',
            .6,
            .2,
            1.3,
            unit: 'm',
            resetTime: true,
          ),
          _slider(
            'rightMass',
            'Right mass',
            2,
            1,
            10,
            unit: 'kg',
            resetTime: true,
          ),
          _slider(
            'rightDistance',
            'Right distance',
            1.2,
            .2,
            1.3,
            unit: 'm',
            resetTime: true,
          ),
        ];
      case 'Atom builder':
        final protons = v('protons', 6).round();
        return [
          MathSelect(
            label: 'Element',
            value:
                '${_elements[protons - 1].$1} (${_elements[protons - 1].$2})',
            options: [for (final e in _elements) '${e.$1} (${e.$2})'],
            onChanged: (selected) {
              final index = _elements.indexWhere(
                (e) => '${e.$1} (${e.$2})' == selected,
              );
              setState(() {
                _values.clear();
                _values['protons'] = (index + 1).toDouble();
              });
            },
          ),
          _slider(
            'neutrons',
            'Neutrons',
            (_massNumbers[protons - 1] - protons).toDouble(),
            0,
            24,
            divisions: 24,
            digits: 0,
          ),
          _slider(
            'electrons',
            'Electrons',
            protons.toDouble(),
            0,
            18,
            divisions: 18,
            digits: 0,
          ),
          OutlinedButton(
            onPressed: () => setState(() {
              _values.remove('neutrons');
              _values.remove('electrons');
            }),
            child: const Text('Restore neutral atom'),
          ),
        ];
      case 'Molecules':
        return [
          _choice('molecule', 'Molecule', const [
            'Water (H₂O)',
            'Carbon dioxide (CO₂)',
            'Methane (CH₄)',
            'Ammonia (NH₃)',
            'Oxygen (O₂)',
            'Benzene (C₆H₆)',
            'Ethanol (C₂H₅OH)',
          ]),
          _slider('separation', 'Separate atoms', 0, 0, .6, digits: 2),
        ];
      case 'States of matter':
        return [
          _slider(
            'temperature',
            'Temperature',
            25,
            -40,
            140,
            unit: '°C',
            digits: 0,
          ),
          MathTabs(
            options: const ['Ice', 'Water', 'Steam'],
            value: _state == 'Solid'
                ? 'Ice'
                : _state == 'Liquid'
                ? 'Water'
                : 'Steam',
            onChanged: (n) => setState(() {
              _values['temperature'] = n == 'Ice'
                  ? -20
                  : n == 'Water'
                  ? 25
                  : 120;
            }),
          ),
        ];
      case 'Chemical reaction':
        return [
          Text(
            'Start the animation to watch hydrogen and oxygen form water.',
            style: mathText(context, size: 13, weight: FontWeight.w500),
          ),
        ];
      case 'Acids and bases':
        return [
          _slider('ph', 'pH', 7, 0, 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in const [
                ('Lemon juice', 2.0),
                ('Pure water', 7.0),
                ('Soap solution', 10.0),
              ])
                ActionChip(
                  label: Text(item.$1),
                  onPressed: () => setState(() => _values['ph'] = item.$2),
                ),
            ],
          ),
        ];
      case 'Plant cell':
      case 'Animal cell':
        return [
          _choice('organelle', 'Explore a structure', [
            'All structures',
            ..._organelles,
          ]),
        ];
      case 'DNA':
        return [_slider('unzip', 'Separate strands', 0, 0, 1, digits: 2)];
      case 'Photosynthesis':
        return [
          _slider('light', 'Light intensity', .7, 0, 1, digits: 2),
          _slider('water', 'Water availability', .7, 0, 1, digits: 2),
        ];
      case 'Cell division':
        return [
          MathTabs(
            options: const [
              'Interphase',
              'Prophase',
              'Metaphase',
              'Anaphase',
              'Telophase',
            ],
            value: const [
              'Interphase',
              'Prophase',
              'Metaphase',
              'Anaphase',
              'Telophase',
            ][(_time / 2).floor() % 5],
            onChanged: (n) => setState(() {
              _time =
                  const [
                        'Interphase',
                        'Prophase',
                        'Metaphase',
                        'Anaphase',
                        'Telophase',
                      ].indexOf(n) *
                      2.0 +
                  1;
            }),
          ),
        ];
      case 'Water cycle':
        return [_slider('heat', 'Heating', 1, .25, 1.5, digits: 2)];
      case 'Day and night':
        return [
          _choice('season', 'Starting position', const [
            'March equinox',
            'June solstice',
            'September equinox',
            'December solstice',
          ]),
          _slider('tilt', 'Axial tilt', 23.5, 0, 45, unit: '°'),
        ];
      case 'Earth layers':
        return [
          _choice('layer', 'Highlight layer', const [
            'All layers',
            'Inner core',
            'Outer core',
            'Mantle',
            'Crust',
          ]),
          _slider('explode', 'Separate layers', 0, 0, 1, digits: 2),
        ];
      case 'Volcano':
        return [
          _slider('intensity', 'Eruption intensity', .6, 0, 1, digits: 2),
        ];
    }
    return [];
  }

  List<(String, String)> _results() {
    switch (_experiment) {
      case 'Pendulum':
        return [
          ('Period', '${_f(_period)} s'),
          ('Frequency', '${_f(1 / _period)} Hz'),
          ('Gravity', '${_f(_gravity)} m/s²'),
          ('Formula', 'T = 2π√(L/g)'),
        ];
      case 'Projectile motion':
        final speed = v('speed', 15);
        final a = v('angle', 45) * math.pi / 180;
        return [
          ('Range', '${_f(speed * speed * math.sin(2 * a) / _gravity)} m'),
          (
            'Maximum height',
            '${_f(math.pow(speed * math.sin(a), 2) / (2 * _gravity))} m',
          ),
          ('Flight time', '${_f(2 * speed * math.sin(a) / _gravity)} s'),
          ('Gravity', '${_f(_gravity)} m/s²'),
        ];
      case 'Waves':
        return [
          ('Wave speed', '${_f(v('frequency', 1) * v('wavelength', 1.2))} m/s'),
          ('Period', '${_f(1 / v('frequency', 1))} s'),
          ('Formula', 'v = fλ'),
        ];
      case 'Electric circuit':
        final current = v('closed', 1) > .5
            ? v('voltage', 6) / v('resistance', 6)
            : 0.0;
        return [
          ('Current', '${_f(current)} A'),
          ('Power', '${_f(current * v('voltage', 6))} W'),
          ('Formula', 'I = V/R'),
        ];
      case 'Free fall':
        final h = v('height', 10);
        return [
          ('Fall time in vacuum', '${_f(math.sqrt(2 * h / _gravity))} s'),
          ('Impact speed in vacuum', '${_f(math.sqrt(2 * _gravity * h))} m/s'),
          ('Gravity', '${_f(_gravity)} m/s²'),
        ];
      case 'Levers':
        final l = v('leftMass', 4) * v('leftDistance', .6) * 9.81;
        final r = v('rightMass', 2) * v('rightDistance', 1.2) * 9.81;
        return [
          ('Left turning moment', '${_f(l)} N·m'),
          ('Right turning moment', '${_f(r)} N·m'),
          (
            'Balance',
            (l - r).abs() < .05
                ? 'Balanced'
                : l > r
                ? 'Left side goes down'
                : 'Right side goes down',
          ),
        ];
      case 'Atom builder':
        final p = v('protons', 6).round();
        final n = v('neutrons', (_massNumbers[p - 1] - p).toDouble()).round();
        final e = v('electrons', p.toDouble()).round();
        final charge = p - e;
        return [
          ('Element', _elements[p - 1].$1),
          ('Protons', '$p'),
          ('Mass number', '${p + n}'),
          (
            'Charge',
            charge == 0
                ? 'Neutral'
                : charge > 0
                ? '+$charge'
                : '$charge',
          ),
          (
            'Electron shells',
            '${math.min(e, 2)}, ${math.min(math.max(e - 2, 0), 8)}, ${math.max(e - 10, 0)}',
          ),
        ];
      case 'Molecules':
        const data = [
          [('Shape', 'Bent'), ('Bond angle', '104.5°'), ('Atoms', '3')],
          [('Shape', 'Linear'), ('Bond angle', '180°'), ('Atoms', '3')],
          [('Shape', 'Tetrahedral'), ('Bond angle', '109.5°'), ('Atoms', '5')],
          [
            ('Shape', 'Trigonal pyramidal'),
            ('Bond angle', '107°'),
            ('Atoms', '4'),
          ],
          [('Shape', 'Linear'), ('Bond type', 'Double bond'), ('Atoms', '2')],
          [('Shape', 'Planar ring'), ('Bond angle', '120°'), ('Atoms', '12')],
          [
            ('Shape', 'Chain'),
            ('Functional group', 'Hydroxyl (–OH)'),
            ('Atoms', '9'),
          ],
        ];
        return data[v('molecule', 0).round()];
      case 'States of matter':
        return [
          ('State of water', _state),
          (
            'Particle movement',
            switch (_state) {
              'Solid' => 'Vibrate in fixed positions',
              'Liquid' => 'Slide past one another',
              _ => 'Move freely and spread out',
            },
          ),
          ('Pressure', '1 atmosphere'),
        ];
      case 'Chemical reaction':
        return const [
          ('Equation', '2H₂ + O₂ → 2H₂O'),
          ('Hydrogen atoms', '4 before and after'),
          ('Oxygen atoms', '2 before and after'),
        ];
      case 'Acids and bases':
        final ph = v('ph', 7);
        return [
          (
            'Solution',
            (ph - 7).abs() < .05
                ? 'Neutral'
                : ph < 7
                ? 'Acidic'
                : 'Basic',
          ),
          ('pOH', _f(14 - ph, 1)),
          ('Hydrogen ion concentration', '10^${_f(-ph, 1)} mol/L'),
        ];
      case 'Plant cell':
      case 'Animal cell':
        return [
          ('Cell type', _experiment),
          (
            'Distinctive features',
            _experiment == 'Plant cell'
                ? 'Cell wall, chloroplasts, large vacuole'
                : 'Flexible membrane, no cell wall',
          ),
        ];
      case 'DNA':
        return const [
          ('Adenine (red)', 'Pairs with thymine (green)'),
          ('Guanine (yellow)', 'Pairs with cytosine (blue)'),
          ('Structure', 'Double helix'),
        ];
      case 'Photosynthesis':
        return [
          (
            'Relative rate',
            '${(math.min(v('light', .7), v('water', .7)) * 100).round()}%',
          ),
          ('Equation', '6CO₂ + 6H₂O → C₆H₁₂O₆ + 6O₂'),
          ('Energy source', 'Sunlight'),
        ];
      case 'Cell division':
        final stage = (_time / 2).floor() % 5;
        return [
          (
            'Stage',
            const [
              'Interphase',
              'Prophase',
              'Metaphase',
              'Anaphase',
              'Telophase',
            ][stage],
          ),
          (
            'What happens',
            const [
              'The cell grows and copies its DNA.',
              'Chromosomes condense and become visible.',
              'Chromosomes line up in the middle.',
              'Sister chromatids move to opposite sides.',
              'Two daughter cells form.',
            ][stage],
          ),
        ];
      case 'Water cycle':
        return const [
          ('Evaporation', 'Liquid water becomes vapour'),
          ('Condensation', 'Vapour forms cloud droplets'),
          ('Precipitation', 'Water falls as rain or snow'),
          ('Collection', 'Water returns to rivers and oceans'),
        ];
      case 'Day and night':
        final orbit = _time * .25 + v('season', 0) * math.pi / 2;
        // The axial tilt is fixed in space; use the sun direction to find
        // which hemisphere receives more direct sunlight.
        final axis = V3(
          -math.sin(v('tilt', 23.5) * math.pi / 180),
          math.cos(v('tilt', 23.5) * math.pi / 180),
          0,
        );
        final sun = V3(-math.cos(orbit), 0, -math.sin(orbit));
        final illumination = axis.dot(sun);
        return [
          (
            'Northern hemisphere',
            illumination.abs() < .08
                ? 'Near equinox'
                : illumination > 0
                ? 'Tilted toward the Sun'
                : 'Tilted away from the Sun',
          ),
          ('Day and night', 'Caused by Earth rotating'),
          ('Seasons', 'Caused by axial tilt and orbit'),
        ];
      case 'Earth layers':
        return const [
          ('Crust', 'Thin, solid outer layer'),
          ('Mantle', 'Hot rock that flows very slowly'),
          ('Outer core', 'Liquid iron and nickel'),
          ('Inner core', 'Solid iron and nickel'),
        ];
      case 'Volcano':
        return [
          ('Activity', v('intensity', .6) == 0 ? 'Dormant' : 'Erupting'),
          ('Magma', 'Molten rock below the surface'),
          ('Lava', 'Molten rock on the surface'),
        ];
    }
    return [];
  }

  String get _explanation {
    switch (_experiment) {
      case 'Pendulum':
        return 'Gravity pulls the pendulum back toward its lowest point. A longer pendulum takes more time to complete a swing. In an ideal pendulum, changing the mass does not change the period.';
      case 'Projectile motion':
        return 'A launched object moves forward while gravity pulls it downward. Without air resistance, a launch angle of 45 degrees gives the greatest range on level ground. The blue arrow shows velocity and the yellow arrow shows gravity.';
      case 'Waves':
        return 'Waves transfer energy as they travel. The floating marker moves up and down while the wave passes. Adding an opposing wave creates interference.';
      case 'Electric circuit':
        return 'A closed circuit allows current to flow. Increasing voltage increases current, while increasing resistance decreases current. Open the switch to stop the flow.';
      case 'Free fall':
        return 'In a vacuum, all objects fall with the same acceleration regardless of their mass. With air resistance, a feather falls much more slowly than a ball.';
      case 'Levers':
        return 'A lever balances when the turning moments on both sides are equal. A smaller mass can balance a larger mass if it is placed farther from the fulcrum.';
      case 'Atom builder':
        return 'Protons determine which element an atom is. Changing the number of neutrons creates an isotope, and changing the number of electrons creates an ion. This is a simplified shell model.';
      case 'Molecules':
        return 'Atoms join through chemical bonds to form molecules. The arrangement of atoms determines the shape of a molecule. Drag to rotate the model and inspect its structure.';
      case 'States of matter':
        return 'Heating gives particles more energy. Water freezes below 0 °C and becomes steam at 100 °C under standard atmospheric pressure.';
      case 'Chemical reaction':
        return 'During a chemical reaction, bonds break and new bonds form. Atoms are rearranged and conserved, so the total number of each type of atom stays the same.';
      case 'Acids and bases':
        return 'The pH scale describes how acidic or basic a solution is. Universal indicator turns red in strong acids, green near neutral, and purple in strong bases.';
      case 'Plant cell':
      case 'Animal cell':
        final selected = v('organelle', 0).round();
        if (selected > 0) {
          return switch (_organelles[selected - 1]) {
            'Nucleus' => 'The nucleus contains most of the cell’s DNA and controls the activities of the cell.',
            'Mitochondrion' => 'Mitochondria carry out aerobic respiration, releasing energy that the cell can use.',
            'Chloroplast' => 'Chloroplasts contain chlorophyll and carry out photosynthesis using light energy.',
            'Vacuole' => 'The large central vacuole stores water and helps keep a plant cell firm.',
            'Cell wall' => 'The cell wall is made mainly of cellulose. It supports and protects the plant cell.',
            'Lysosome' => 'Lysosomes contain enzymes that break down waste and worn-out parts of the cell.',
            'Endoplasmic reticulum' => 'The endoplasmic reticulum is a network of membranes involved in making and transporting proteins and lipids.',
            _ => 'The cell membrane controls which substances enter and leave the cell.',
          };
        }
        return 'Cells are the basic units of life. Select a structure to learn what it does, or play the animation to observe movement inside the cell.';
      case 'DNA':
        return 'DNA stores genetic information in two strands twisted into a double helix. The strands separate during replication, and each strand serves as a template for a new one.';
      case 'Photosynthesis':
        return 'Plants use sunlight to convert carbon dioxide and water into glucose, releasing oxygen. Reducing light or water slows this process.';
      case 'Cell division':
        return 'Mitosis produces two daughter cells with the same genetic information as the original cell. It allows organisms to grow and repair tissues.';
      case 'Water cycle':
        return 'The Sun heats water, causing it to evaporate. Water vapour cools and condenses into clouds, then falls as precipitation and flows back into rivers, lakes, and oceans.';
      case 'Day and night':
        return 'Earth rotates on its axis, producing day and night. Its tilted axis causes different hemispheres to receive different amounts of sunlight throughout the year.';
      case 'Earth layers':
        return 'Earth has a thin crust, a thick mantle, a liquid outer core, and a solid inner core. Slow movement in the mantle contributes to the movement of tectonic plates.';
      case 'Volcano':
        return 'Pressure from magma and gases beneath the surface can cause a volcanic eruption. Lava, ash, and gases escape through the crater.';
    }
    return '';
  }

  QuizQuestion _quiz() {
    final questions = switch (widget.subject) {
      ScienceSubject.physics => const [
        (
          'What happens to a pendulum’s period if it is made longer?',
          'It increases',
          ['It increases', 'It decreases', 'It becomes zero'],
        ),
        (
          'Which quantity is measured in ohms?',
          'Resistance',
          ['Resistance', 'Voltage', 'Current'],
        ),
        (
          'Where do a feather and a ball fall at the same rate?',
          'In a vacuum',
          ['In a vacuum', 'In water', 'In air'],
        ),
        (
          'What is the speed of a wave with frequency 2 Hz and wavelength 3 m?',
          '6 m/s',
          ['6 m/s', '5 m/s', '1.5 m/s'],
        ),
      ],
      ScienceSubject.chemistry => const [
        (
          'Which particle determines the identity of an element?',
          'Proton',
          ['Proton', 'Neutron', 'Electron'],
        ),
        (
          'What is the chemical formula of water?',
          'H₂O',
          ['H₂O', 'CO₂', 'CH₄'],
        ),
        ('What pH is neutral at 25 °C?', '7', ['7', '2', '12']),
        (
          'In which state do particles move freely and fill their container?',
          'Gas',
          ['Gas', 'Solid', 'Liquid'],
        ),
      ],
      ScienceSubject.biology => const [
        (
          'Which organelle carries out photosynthesis?',
          'Chloroplast',
          ['Chloroplast', 'Nucleus', 'Lysosome'],
        ),
        (
          'Which base pairs with adenine in DNA?',
          'Thymine',
          ['Thymine', 'Guanine', 'Cytosine'],
        ),
        (
          'Which gas do plants release during photosynthesis?',
          'Oxygen',
          ['Oxygen', 'Nitrogen', 'Carbon dioxide'],
        ),
        (
          'During which stage do chromosomes line up in the middle of the cell?',
          'Metaphase',
          ['Metaphase', 'Prophase', 'Interphase'],
        ),
      ],
      ScienceSubject.earth => const [
        (
          'What causes day and night?',
          'Earth’s rotation',
          ['Earth’s rotation', 'Ocean currents', 'The Moon’s gravity'],
        ),
        (
          'Which layer of Earth is liquid?',
          'Outer core',
          ['Outer core', 'Inner core', 'Crust'],
        ),
        (
          'What is molten rock called after it reaches the surface?',
          'Lava',
          ['Lava', 'Magma', 'Mantle'],
        ),
        (
          'What process changes water vapour into cloud droplets?',
          'Condensation',
          ['Condensation', 'Evaporation', 'Melting'],
        ),
      ],
    };
    final q = questions[math.Random().nextInt(questions.length)];
    return QuizQuestion(
      question: q.$1,
      answer: q.$2,
      options: [...q.$3]..shuffle(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MathPage(
      title: _title,
      subtitle: mt(
        context,
        'Jifunze kwa majaribio',
        'Learn through experiments',
      ),
      actions: [
        IconButton(
          tooltip: _narrating
              ? mt(context, 'Sitisha maelezo', 'Stop narration')
              : mt(context, 'Sikiliza maelezo', 'Listen to explanation'),
          onPressed: () {
            setState(() => _narrating = !_narrating);
            if (_narrating) {
              ExplorerNarration.speak(_explanation);
            } else {
              ExplorerNarration.stop();
            }
          },
          icon: Icon(
            _narrating ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            color: Colors.white,
          ),
        ),
      ],
      children: [
        MathSelect(
          label: mt(context, 'Jaribio', 'Experiment'),
          value: _experiment,
          options: _experiments,
          onChanged: _select,
        ),
        ScienceViewer(
          key: ValueKey(_experiment),
          buildScene: _scene,
          title: _experiment,
          arModel: 'science',
          time: _time,
          playing: _timer != null,
          onToggle: _toggle,
          onReset: _reset,
        ),
        MathCard(
          title: _experiment,
          children: [
            Text(
              _explanation,
              style: mathText(context, size: 13, weight: FontWeight.w500),
            ),
          ],
        ),
        MathCard(
          title: mt(context, 'Badilisha jaribio', 'Experiment controls'),
          children: _controls(),
        ),
        MathCard(
          title: mt(context, 'Matokeo', 'Observations'),
          children: [MathTable(rows: _results())],
        ),
        ExplorerQuiz(generate: _quiz),
      ],
    );
  }
}
