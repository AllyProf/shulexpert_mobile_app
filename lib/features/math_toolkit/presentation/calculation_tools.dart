import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../data/math_engine.dart';
import 'math_common.dart';

class ScientificCalculatorScreen extends StatefulWidget {
  const ScientificCalculatorScreen({super.key});

  @override
  State<ScientificCalculatorScreen> createState() =>
      _ScientificCalculatorScreenState();
}

class _ScientificCalculatorScreenState
    extends State<ScientificCalculatorScreen> {
  String _expression = '';
  String _display = '0';
  String? _error;
  bool _degrees = true;
  bool _inverse = false;
  bool _justEvaluated = false;
  String _answer = '0';
  final List<String> _history = [];

  void _insert(String text) {
    setState(() {
      _error = null;
      if (_justEvaluated) {
        final continues = const [
          '+',
          '−',
          '×',
          '÷',
          '^',
          '!',
          '%',
        ].contains(text);
        _expression = continues ? _answer : '';
        _justEvaluated = false;
      }
      _expression += text;
      _display = _expression;
    });
  }

  void _equals() {
    if (_expression.isEmpty) return;
    setState(() {
      try {
        final value = formatNumber(
          MathExpression.evaluate(
            _expression,
            degrees: _degrees,
            variables: {'ans': double.tryParse(_answer) ?? 0},
          ),
        );
        _history.insert(0, '$_expression = $value');
        if (_history.length > 20) _history.removeLast();
        _answer = value;
        _display = value;
        _justEvaluated = true;
        _error = null;
      } catch (e) {
        _error = mathError(e);
      }
    });
  }

  Widget _key(String label, {VoidCallback? onTap, int style = 0}) {
    final p = context.palette;
    final bg = switch (style) {
      1 => AppColors.primary,
      2 => AppColors.primary.withValues(alpha: p.isDark ? 0.35 : 0.10),
      _ => p.chip,
    };
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap ?? () => _insert(label),
            child: SizedBox(
              height: 48,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: style == 1 ? Colors.white : p.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget fn(String label, [String? insert]) =>
        _key(label, style: 2, onTap: () => _insert(insert ?? '$label('));
    Widget op(String label) => _key(label, style: 2);

    return MathPage(
      title: mt(context, 'Kikokotoo cha sayansi', 'Scientific Calculator'),
      children: [
        MathCard(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 150,
                  child: MathTabs(
                    options: const ['DEG', 'RAD'],
                    value: _degrees ? 'DEG' : 'RAD',
                    onChanged: (v) => setState(() => _degrees = v == 'DEG'),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: mt(context, 'Nakili', 'Copy'),
                  onPressed: () => copyMath(context, _display),
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_justEvaluated)
              Text(
                '$_expression =',
                textAlign: TextAlign.right,
                style: TextStyle(color: p.muted),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: SelectableText(
                _display.isEmpty ? '0' : _display,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: p.text,
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                _key(
                  _inverse ? 'INV ✓' : 'INV',
                  style: _inverse ? 1 : 2,
                  onTap: () => setState(() => _inverse = !_inverse),
                ),
                _inverse ? fn('sin⁻¹', 'asin(') : fn('sin'),
                _inverse ? fn('cos⁻¹', 'acos(') : fn('cos'),
                _inverse ? fn('tan⁻¹', 'atan(') : fn('tan'),
                _inverse ? fn('eˣ', 'exp(') : fn('ln'),
              ],
            ),
            Row(
              children: [
                fn('log'),
                fn('√', '√('),
                fn('xʸ', '^'),
                fn('π', 'π'),
                fn('e', 'e'),
              ],
            ),
            Row(
              children: [
                _key(
                  'AC',
                  style: 1,
                  onTap: () => setState(() {
                    _expression = '';
                    _display = '0';
                    _error = null;
                    _justEvaluated = false;
                  }),
                ),
                _key('('),
                _key(')'),
                _key('%'),
                op('÷'),
              ],
            ),
            Row(
              children: [
                _key('7'),
                _key('8'),
                _key('9'),
                _key(
                  '⌫',
                  style: 2,
                  onTap: () => setState(() {
                    if (_justEvaluated) {
                      _expression = '';
                      _justEvaluated = false;
                    } else if (_expression.isNotEmpty) {
                      final match = RegExp(r'[a-z]+\($')
                          .firstMatch(_expression);
                      _expression = _expression.substring(
                        0,
                        match?.start ?? _expression.length - 1,
                      );
                    }
                    _display = _expression;
                    _error = null;
                  }),
                ),
                op('×'),
              ],
            ),
            Row(
              children: [_key('4'), _key('5'), _key('6'), _key('!'), op('−')],
            ),
            Row(
              children: [_key('1'), _key('2'), _key('3'), fn('abs'), op('+')],
            ),
            Row(
              children: [
                _key('0'),
                _key('.'),
                _key('Ans', style: 2, onTap: () => _insert('ans')),
                _key('=', style: 1, onTap: _equals),
              ],
            ),
          ],
        ),
        if (_history.isNotEmpty)
          MathCard(
            title: mt(context, 'Historia', 'History'),
            children: [
              for (final item in _history)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(item, style: TextStyle(color: p.text)),
                  onTap: () {
                    final value = item.split(' = ').last;
                    setState(() {
                      _expression = value;
                      _display = value;
                      _justEvaluated = false;
                      _error = null;
                    });
                  },
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(_history.clear),
                  child: Text(mt(context, 'Futa', 'Clear')),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// A form whose fields can change depending on the selected mode.
class MathFormField {
  final String key;
  final String label;
  final String initial;
  final bool numeric;
  const MathFormField(
    this.key,
    this.label,
    this.initial, {
    this.numeric = true,
  });
}

class MathValues {
  final Map<String, String> values;
  const MathValues(this.values);

  String text(String key) {
    final value = values[key]?.trim() ?? '';
    if (value.isEmpty) throw const FormatException('Complete all fields');
    return value;
  }

  double number(String key) {
    final value = parseNumber(text(key));
    if (value == null) throw FormatException('Invalid number: ${values[key]}');
    return value;
  }
}

class MathMode {
  final String name;
  final List<MathFormField> fields;
  final String? description;
  final String? shortName;
  final int? columns;
  final bool matrix;
  final bool logarithmBases;
  final List<(String, String)> Function(MathValues) calculate;
  const MathMode(
    this.name,
    this.fields,
    this.calculate, {
    this.description,
    this.shortName,
    this.columns,
    this.matrix = false,
    this.logarithmBases = false,
  });
}

class MathFormScreen extends StatefulWidget {
  final String title;
  final List<MathMode> modes;
  const MathFormScreen({super.key, required this.title, required this.modes});

  @override
  State<MathFormScreen> createState() => _MathFormScreenState();
}

class _MathFormScreenState extends State<MathFormScreen> {
  int _mode = 0;
  final Map<String, TextEditingController> _controllers = {};
  List<(String, String)> _rows = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _reset();
    _update(showErrors: false);
  }

  void _reset() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    for (final f in widget.modes[_mode].fields) {
      _controllers[f.key] = TextEditingController(text: f.initial);
    }
    _rows = [];
    _error = null;
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _update({required bool showErrors}) {
    try {
      _rows = widget.modes[_mode].calculate(
        MathValues({for (final e in _controllers.entries) e.key: e.value.text}),
      );
      _error = null;
    } catch (e) {
      _rows = [];
      _error = showErrors ? mathError(e) : null;
    }
  }

  void _calculate() => setState(() => _update(showErrors: true));

  Widget _field(MathFormField f, {bool compact = false}) => MathField(
    key: ValueKey('$_mode-${f.key}'),
    controller: _controllers[f.key]!,
    label: f.label,
    numeric: f.numeric,
    compact: compact,
    onChanged: (_) => setState(() => _update(showErrors: false)),
  );

  List<Widget> _fields(MathMode mode) {
    final p = context.palette;
    if (mode.matrix) {
      final n = math.sqrt(mode.fields.length).round();
      return [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: p.chip,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              for (var r = 0; r < n; r++) ...[
                if (r > 0) const SizedBox(height: 8),
                Row(
                  children: [
                    for (var c = 0; c < n; c++) ...[
                      if (c > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _field(mode.fields[r * n + c], compact: true),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
      ];
    }

    final fields = mode.fields;
    final allNumeric = fields.every((f) => f.numeric);
    final columns =
        mode.columns ??
        (allNumeric &&
                fields.length > 1 &&
                MediaQuery.sizeOf(context).width >= 340
            ? 2
            : 1);
    if (columns == 1) return [for (final f in fields) _field(f)];

    return [
      for (var i = 0; i < fields.length; i += columns)
        if (i + 1 == fields.length)
          _field(fields[i])
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: 10),
                Expanded(
                  child: i + j < fields.length
                      ? _field(fields[i + j])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.modes[_mode];
    final p = context.palette;
    final description = mode.description?.split('\n');
    return MathPage(
      title: widget.title,
      actions: [
        IconButton(
          tooltip: mt(context, 'Anza upya', 'Reset'),
          onPressed: () {
            FocusScope.of(context).unfocus();
            setState(() {
              _reset();
              _update(showErrors: false);
            });
          },
          icon: const Icon(Icons.restart_alt_rounded, color: Colors.white),
        ),
      ],
      children: [
        if (widget.modes.length > 1) ...[
          MathTabs(
            options: [for (final m in widget.modes) m.name],
            labels: {
              for (final m in widget.modes)
                if (m.shortName != null) m.name: m.shortName!,
            },
            value: mode.name,
            onChanged: (name) {
              final index = widget.modes.indexWhere((m) => m.name == name);
              if (index == _mode) return;
              setState(() {
                _mode = index;
                _reset();
                _update(showErrors: false);
              });
            },
          ),
          const SizedBox(height: 14),
        ],
        MathCard(
          title: widget.modes.length > 1 && mode.shortName != null
              ? mode.name
              : null,
          children: [
            if (description != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: p.chip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      description.first,
                      style: mathText(
                        context,
                        size: 14,
                        weight: FontWeight.w700,
                        color: mathAccent(context),
                      ),
                    ),
                    if (description.length > 1) ...[
                      const SizedBox(height: 4),
                      Text(
                        description.skip(1).join('\n'),
                        style: mathText(
                          context,
                          size: 12,
                          weight: FontWeight.w500,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ..._fields(mode),
            if (mode.logarithmBases) ...[
              Row(
                children: [
                  Text(
                    mt(context, 'Besi', 'Base'),
                    style: mathText(context, size: 12, color: p.muted),
                  ),
                  const SizedBox(width: 10),
                  for (final base in const [
                    ('2', '2'),
                    ('10', '10'),
                    ('e', '2.718281828459045'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          base.$1,
                          style: mathText(context, size: 12),
                        ),
                        backgroundColor: p.chip,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onPressed: () => setState(() {
                          _controllers['b']!.text = base.$2;
                          _update(showErrors: false);
                        }),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            MathButton(
              label: mt(context, 'Kokotoa', 'Calculate'),
              onPressed: _calculate,
            ),
          ],
        ),
        MathResult(rows: _rows, error: _error),
      ],
    );
  }
}

double logarithm(double value, double base) {
  if (value <= 0) {
    throw const FormatException('The number must be greater than zero');
  }
  if (base <= 0 || base == 1) {
    throw const FormatException(
      'The base must be greater than zero and different from 1',
    );
  }
  return math.log(value) / math.log(base);
}

Widget logarithmScreen(BuildContext context) => MathFormScreen(
  title: mt(context, 'Logarithimu', 'Logarithms'),
  modes: [
    MathMode(
      'Logarithm',
      const [
        MathFormField('x', 'Number (x)', '1000'),
        MathFormField('b', 'Base (b)', '10'),
      ],
      (v) {
        final x = v.number('x'), b = v.number('b');
        final result = logarithm(x, b);
        return [
          ('log${_subscript(b)}(${formatNumber(x)})', formatNumber(result)),
          (
            'Change of base',
            'ln(${formatNumber(x)}) / ln(${(b - math.e).abs() < 1e-12 ? 'e' : formatNumber(b)})',
          ),
          ('Natural logarithm ln(x)', formatNumber(math.log(x))),
          ('Common logarithm log₁₀(x)', formatNumber(logarithm(x, 10))),
          ('Binary logarithm log₂(x)', formatNumber(logarithm(x, 2))),
        ];
      },
      description: 'bʸ = x',
      logarithmBases: true,
    ),
    MathMode(
      'Antilogarithm',
      const [
        MathFormField('y', 'Exponent (y)', '3'),
        MathFormField('b', 'Base (b)', '10'),
      ],
      (v) {
        final y = v.number('y'), b = v.number('b');
        logarithm(1, b);
        return [
          (
            '${formatNumber(b)} ^ ${formatNumber(y)}',
            formatNumber(math.pow(b, y)),
          ),
        ];
      },
      description: 'x = bʸ',
      logarithmBases: true,
    ),
    MathMode(
      'Exponential equation',
      const [
        MathFormField('a', 'Initial value (a)', '100'),
        MathFormField('b', 'Base or growth factor (b)', '2'),
        MathFormField('y', 'Final value (y)', '800'),
      ],
      (v) {
        final a = v.number('a'), b = v.number('b'), y = v.number('y');
        if (a == 0) {
          throw const FormatException('Initial value cannot be zero');
        }
        final x = logarithm(y / a, b);
        return [
          ('x', formatNumber(x)),
          (
            'Working',
            'x = ln(${formatNumber(y)} / ${formatNumber(a)}) / '
                'ln(${formatNumber(b)})',
          ),
        ];
      },
      description: 'a × bˣ = y',
      shortName: 'Exponential',
    ),
  ],
);

String _subscript(double b) {
  const digits = '₀₁₂₃₄₅₆₇₈₉';
  if ((b - math.e).abs() < 1e-12) return 'ₑ';
  final text = formatNumber(b);
  if (RegExp(r'^\d+$').hasMatch(text)) {
    return text.split('').map((d) => digits[int.parse(d)]).join();
  }
  return ' base $text of ';
}

class CalculusScreen extends StatefulWidget {
  const CalculusScreen({super.key});

  @override
  State<CalculusScreen> createState() => _CalculusScreenState();
}

class _CalculusScreenState extends State<CalculusScreen> {
  final _f = TextEditingController(text: 'x^2 + 3x + 2');
  final _x = TextEditingController(text: '2');
  final _a = TextEditingController(text: '0');
  final _b = TextEditingController(text: '3');
  List<(String, String)> _rows = [];
  String? _error;
  String? _graph;
  double _graphX = 2;
  double _graphA = 0;
  double _graphB = 3;
  double _range = 5;
  double? _inspected;

  @override
  void initState() {
    super.initState();
    _calculate();
  }

  @override
  void dispose() {
    _f.dispose();
    _x.dispose();
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) {
    final n = parseNumber(c.text);
    if (n == null) throw FormatException('Invalid number: ${c.text}');
    return n;
  }

  void _calculate() {
    setState(() {
      try {
        final f = _f.text.trim();
        final x = _num(_x), a = _num(_a), b = _num(_b);
        String attempt(double Function() fn) {
          try {
            return formatNumber(fn());
          } catch (e) {
            return mathError(e);
          }
        }

        // Validate the expression before drawing.
        final rows = <(String, String)>[
          (
            'f(${formatNumber(x)})',
            attempt(
              () => MathExpression.evaluate(
                f,
                degrees: false,
                variables: {'x': x},
              ),
            ),
          ),
          (
            "Derivative f'(${formatNumber(x)})",
            attempt(() => Calculus.derivative(f, x)),
          ),
          (
            'Second derivative f″(${formatNumber(x)})',
            attempt(() {
              const h = 1e-3;
              double at(double v) => MathExpression.evaluate(
                f,
                degrees: false,
                variables: {'x': v},
              );
              return (at(x + h) - 2 * at(x) + at(x - h)) / (h * h);
            }),
          ),
          (
            'Definite integral from ${formatNumber(a)} to ${formatNumber(b)}',
            attempt(() => Calculus.integrate(f, a, b)),
          ),
          (
            'Limit as x → ${formatNumber(x)}',
            attempt(() => Calculus.limit(f, x)),
          ),
        ];
        try {
          final d = Calculus.derivative(f, x);
          final y = MathExpression.evaluate(
            f,
            degrees: false,
            variables: {'x': x},
          );
          final c = y - d * x;
          rows.add((
            'Tangent line',
            'y = ${formatNumber(d)}x ${c < 0 ? '−' : '+'} ${formatNumber(c.abs())}',
          ));
        } catch (_) {}
        _rows = rows;
        _error = null;
        _graph = f;
        _graphX = x;
        _graphA = a;
        _graphB = b;
        _inspected = null;
      } catch (e) {
        _rows = [];
        _error = mathError(e);
        _graph = null;
      }
    });
  }

  String _inspectValue(double x) {
    try {
      return formatNumber(
        MathExpression.evaluate(_graph!, degrees: false, variables: {'x': x}),
      );
    } catch (_) {
      return '—';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final point = _inspected ?? _graphX;
    return MathPage(
      title: mt(context, 'Kalkulasi', 'Calculus'),
      actions: [
        IconButton(
          tooltip: mt(context, 'Anza upya', 'Reset'),
          onPressed: () {
            FocusScope.of(context).unfocus();
            _f.text = 'x^2 + 3x + 2';
            _x.text = '2';
            _a.text = '0';
            _b.text = '3';
            _range = 5;
            _calculate();
          },
          icon: const Icon(Icons.restart_alt_rounded, color: Colors.white),
        ),
      ],
      children: [
        MathCard(
          title: mt(context, 'Kitendakazi', 'Function'),
          children: [
            MathField(
              controller: _f,
              label: 'f(x)',
              hint: 'x^3 + sin(x)',
              numeric: false,
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final example in const [
                    'x^2 + 3x + 2',
                    'x^3 - 3x',
                    'sin(x)',
                    'cos(x)',
                    'exp(x)',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Material(
                        color: _f.text.trim() == example
                            ? AppColors.primary.withValues(
                                alpha: p.isDark ? 0.3 : 0.1,
                              )
                            : p.chip,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            _f.text = example;
                            _calculate();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            child: Text(
                              example,
                              style: mathText(
                                context,
                                size: 12,
                                color: _f.text.trim() == example
                                    ? mathAccent(context)
                                    : p.text,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MathField(
              controller: _x,
              label: mt(context, 'Thamani ya x', 'Value of x'),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: MathField(
                    controller: _a,
                    label: mt(context, 'Kikomo cha chini', 'Lower limit'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MathField(
                    controller: _b,
                    label: mt(context, 'Kikomo cha juu', 'Upper limit'),
                  ),
                ),
              ],
            ),
            MathButton(
              label: mt(context, 'Kokotoa', 'Calculate'),
              onPressed: _calculate,
            ),
          ],
        ),
        if (_graph != null)
          MathCard(
            title: mt(context, 'Grafu', 'Graph'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: mt(context, 'Punguza', 'Zoom out'),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: _range >= 40
                      ? null
                      : () => setState(() {
                          _range *= 2;
                          _inspected = null;
                        }),
                  icon: const Icon(Icons.remove_rounded, size: 20),
                ),
                IconButton(
                  tooltip: mt(context, 'Kuza', 'Zoom in'),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: _range <= 0.625
                      ? null
                      : () => setState(() {
                          _range /= 2;
                          _inspected = null;
                        }),
                  icon: const Icon(Icons.add_rounded, size: 20),
                ),
              ],
            ),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 240,
                  color: p.chip.withValues(alpha: 0.6),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      void inspect(Offset local) {
                        final ratio = (local.dx / constraints.maxWidth).clamp(
                          0.0,
                          1.0,
                        );
                        final x = _graphX - _range + 2 * _range * ratio;
                        setState(() {
                          _inspected = (x * 100).roundToDouble() / 100;
                        });
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => inspect(d.localPosition),
                        onHorizontalDragUpdate: (d) => inspect(d.localPosition),
                        child: CustomPaint(
                          size: Size(constraints.maxWidth, 240),
                          painter: _GraphPainter(
                            function: _graph!,
                            center: _graphX,
                            range: _range,
                            selected: point,
                            lower: _graphA,
                            upper: _graphB,
                            line: mathAccent(context),
                            axis: p.muted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: mathAccent(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '(${formatNumber(point)}, ${_inspectValue(point)})',
                      style: mathText(context, size: 12.5),
                    ),
                  ),
                  Text(
                    mt(context, 'Radiani', 'Radians'),
                    style: mathText(
                      context,
                      size: 11.5,
                      weight: FontWeight.w500,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        MathResult(rows: _rows, error: _error),
      ],
    );
  }
}

class _GraphPainter extends CustomPainter {
  final String function;
  final double center;
  final double range;
  final double selected;
  final double lower;
  final double upper;
  final Color line;
  final Color axis;

  _GraphPainter({
    required this.function,
    required this.center,
    required this.range,
    required this.selected,
    required this.lower,
    required this.upper,
    required this.line,
    required this.axis,
  });

  double? _at(double x) {
    try {
      final y = MathExpression.evaluate(
        function,
        degrees: false,
        variables: {'x': x},
      );
      return y.isFinite ? y : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final samples = <double?>[];
    const count = 200;
    for (var i = 0; i <= count; i++) {
      samples.add(_at(center - range + 2 * range * i / count));
    }
    final valid = samples.whereType<double>().toList()..sort();
    if (valid.isEmpty) return;
    var minY = valid[(valid.length * 0.05).floor()];
    var maxY = valid[((valid.length - 1) * 0.95).ceil()];
    if ((maxY - minY).abs() < 1e-9) {
      minY -= 1;
      maxY += 1;
    }
    final pad = (maxY - minY) * 0.12;
    minY -= pad;
    maxY += pad;

    double sy(double y) =>
        size.height - (y - minY) / (maxY - minY) * size.height;
    double sx(double x) => (x - (center - range)) / (2 * range) * size.width;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final grid = Paint()
      ..color = axis.withValues(alpha: 0.14)
      ..strokeWidth = 1;
    for (var i = 1; i < 10; i++) {
      final x = size.width * i / 10;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var i = 1; i < 6; i++) {
      final y = size.height * i / 6;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final lo = math.min(lower, upper);
    final hi = math.max(lower, upper);
    final baseline = sy(0).clamp(0.0, size.height);
    final fill = Paint()..color = line.withValues(alpha: 0.12);
    final path = Path();
    var started = false;
    double? previous;
    for (var i = 0; i < samples.length; i++) {
      final y = samples[i];
      if (y == null) {
        started = false;
        previous = null;
        continue;
      }
      final x = center - range + 2 * range * i / count;
      final pt = Offset(sx(x), sy(y));
      final jump = previous != null && (y - previous).abs() > (maxY - minY);
      if (jump) started = false;
      if (i > 0 && previous != null && !jump) {
        final prevX = center - range + 2 * range * (i - 1) / count;
        if (x >= lo && prevX <= hi) {
          final left = math.max(prevX, lo);
          final right = math.min(x, hi);
          if (right > left) {
            double interp(double v) =>
                previous! + (y - previous) * (v - prevX) / (x - prevX);
            final area = Path()
              ..moveTo(sx(left), baseline)
              ..lineTo(sx(left), sy(interp(left)))
              ..lineTo(sx(right), sy(interp(right)))
              ..lineTo(sx(right), baseline)
              ..close();
            canvas.drawPath(area, fill);
          }
        }
      }
      if (started) {
        path.lineTo(pt.dx, pt.dy);
      } else {
        path.moveTo(pt.dx, pt.dy);
        started = true;
      }
      previous = y;
    }

    final axisPaint = Paint()
      ..color = axis.withValues(alpha: 0.65)
      ..strokeWidth = 1.1;
    if (minY <= 0 && maxY >= 0) {
      canvas.drawLine(Offset(0, sy(0)), Offset(size.width, sy(0)), axisPaint);
    }
    if (center - range <= 0 && center + range >= 0) {
      canvas.drawLine(Offset(sx(0), 0), Offset(sx(0), size.height), axisPaint);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    final selectedY = _at(selected);
    if (selectedY != null) {
      final pt = Offset(sx(selected), sy(selectedY));
      canvas.drawLine(
        Offset(pt.dx, size.height),
        pt,
        Paint()
          ..color = line.withValues(alpha: 0.35)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(pt, 6, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 4, Paint()..color = line);
    }
    canvas.restore();

    void label(
      String text, {
      double? left,
      double? right,
      required double top,
    }) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            color: axis,
            fontSize: 10,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(left ?? (size.width - (right ?? 0) - painter.width), top),
      );
    }

    label(
      'x = ${formatNumber(center - range)}',
      left: 8,
      top: size.height - 18,
    );
    label(
      'x = ${formatNumber(center + range)}',
      right: 8,
      top: size.height - 18,
    );
    label(
      'y = ${formatNumber((maxY * 100).roundToDouble() / 100)}',
      left: 8,
      top: 6,
    );
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) =>
      oldDelegate.function != function ||
      oldDelegate.center != center ||
      oldDelegate.range != range ||
      oldDelegate.selected != selected ||
      oldDelegate.lower != lower ||
      oldDelegate.upper != upper ||
      oldDelegate.line != line ||
      oldDelegate.axis != axis;
}
