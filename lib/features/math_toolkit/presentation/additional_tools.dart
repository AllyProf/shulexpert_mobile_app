import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/math_engine.dart';
import 'calculation_tools.dart';
import 'math_common.dart';

int _integer(MathValues v, String key) {
  final n = v.number(key);
  if (n != n.roundToDouble() || n.abs() > 1e12) {
    throw const FormatException('Enter a whole number up to 1,000,000,000,000');
  }
  return n.toInt();
}

int gcd(int a, int b) {
  a = a.abs();
  b = b.abs();
  while (b != 0) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a;
}

String fraction(int numerator, int denominator) {
  if (denominator == 0) {
    throw const FormatException('Denominator cannot be zero');
  }
  if (denominator < 0) {
    numerator = -numerator;
    denominator = -denominator;
  }
  final d = gcd(numerator, denominator);
  if (d == 0) return '0';
  final n = numerator ~/ d;
  final m = denominator ~/ d;
  return m == 1 ? '$n' : '$n/$m';
}

List<int> primeFactors(int n) {
  if (n < 2) throw const FormatException('Enter a whole number of 2 or more');
  final factors = <int>[];
  var value = n;
  for (var d = 2; d * d <= value; d += d == 2 ? 1 : 2) {
    while (value % d == 0) {
      factors.add(d);
      value ~/= d;
    }
  }
  if (value > 1) factors.add(value);
  return factors;
}

Widget equationSolverScreen(BuildContext context) => MathFormScreen(
  title: mt(context, 'Kutatua milinganyo', 'Equation Solver'),
  modes: [
    MathMode(
      'Quadratic equation',
      const [
        MathFormField('a', 'a', '1'),
        MathFormField('b', 'b', '-5'),
        MathFormField('c', 'c', '6'),
      ],
      (v) {
        final a = v.number('a'), b = v.number('b'), c = v.number('c');
        if (a == 0) {
          if (b == 0) {
            throw const FormatException('a and b cannot both be zero');
          }
          return [('Linear root x', formatNumber(-c / b))];
        }
        final d = b * b - 4 * a * c;
        if (d > 0) {
          return [
            ('x₁', formatNumber((-b + math.sqrt(d)) / (2 * a))),
            ('x₂', formatNumber((-b - math.sqrt(d)) / (2 * a))),
            ('Discriminant', formatNumber(d)),
          ];
        }
        if (d == 0) {
          return [
            ('x (repeated root)', formatNumber(-b / (2 * a))),
            ('Discriminant', '0'),
          ];
        }
        final real = formatNumber(-b / (2 * a));
        final imag = formatNumber(math.sqrt(-d) / (2 * a).abs());
        return [
          ('x₁', '$real + ${imag}i'),
          ('x₂', '$real − ${imag}i'),
          ('Discriminant', formatNumber(d)),
        ];
      },
      description: 'ax² + bx + c = 0',
      shortName: 'Quadratic',
      columns: 3,
    ),
    MathMode(
      'Simultaneous equations',
      const [
        MathFormField('a', 'a₁', '2'),
        MathFormField('b', 'b₁', '1'),
        MathFormField('c', 'c₁', '5'),
        MathFormField('d', 'a₂', '1'),
        MathFormField('f', 'b₂', '-1'),
        MathFormField('g', 'c₂', '1'),
      ],
      (v) {
        final a = v.number('a'), b = v.number('b'), c = v.number('c');
        final d = v.number('d'), e = v.number('f'), f = v.number('g');
        final det = a * e - b * d;
        if (det.abs() < 1e-12) {
          final same =
              (a * f - d * c).abs() < 1e-12 && (b * f - e * c).abs() < 1e-12;
          return [
            (
              'Solution',
              same
                  ? 'Infinitely many solutions or dependent equations'
                  : 'No solution',
            ),
          ];
        }
        return [
          ('x', formatNumber((c * e - b * f) / det)),
          ('y', formatNumber((a * f - c * d) / det)),
        ];
      },
      description: 'a₁x + b₁y = c₁\na₂x + b₂y = c₂',
      shortName: 'Simultaneous',
      columns: 3,
    ),
  ],
);

Widget statisticsScreen(BuildContext context) => MathFormScreen(
  title: mt(context, 'Takwimu', 'Statistics'),
  modes: [
    MathMode(
      'Statistics',
      const [
        MathFormField(
          'data',
          'Numbers separated by commas or spaces',
          '2, 4, 4, 4, 5, 5, 7, 9',
          numeric: false,
        ),
      ],
      (v) {
        final parts = v
            .text('data')
            .split(RegExp(r'[,;\s]+'))
            .where((s) => s.isNotEmpty);
        final data = <double>[];
        for (final part in parts) {
          final n = double.tryParse(part);
          if (n == null || !n.isFinite) {
            throw FormatException('Invalid number: $part');
          }
          data.add(n);
        }
        data.sort();
        final n = data.length;
        final sum = data.fold<double>(0, (a, b) => a + b);
        final mean = sum / n;
        double median(List<double> list) {
          final m = list.length ~/ 2;
          return list.length.isOdd ? list[m] : (list[m - 1] + list[m]) / 2;
        }

        final counts = <double, int>{};
        for (final x in data) {
          counts[x] = (counts[x] ?? 0) + 1;
        }
        final maxCount = counts.values.reduce(math.max);
        final modes = [
          for (final e in counts.entries)
            if (e.value == maxCount && maxCount > 1) formatNumber(e.key),
        ];
        final squares = data.fold<double>(
          0,
          (a, b) => a + (b - mean) * (b - mean),
        );
        final lower = data.sublist(0, n ~/ 2);
        final upper = data.sublist((n + 1) ~/ 2);
        return [
          ('Count', '$n'),
          ('Sum', formatNumber(sum)),
          ('Mean', formatNumber(mean)),
          ('Median', formatNumber(median(data))),
          ('Mode', modes.isEmpty ? 'No mode' : modes.join(', ')),
          ('Minimum', formatNumber(data.first)),
          ('Maximum', formatNumber(data.last)),
          ('Range', formatNumber(data.last - data.first)),
          if (lower.isNotEmpty) ...[
            ('Lower quartile (Q1)', formatNumber(median(lower))),
            ('Upper quartile (Q3)', formatNumber(median(upper))),
            (
              'Interquartile range',
              formatNumber(median(upper) - median(lower)),
            ),
          ],
          ('Population variance', formatNumber(squares / n)),
          (
            'Population standard deviation',
            formatNumber(math.sqrt(squares / n)),
          ),
          if (n > 1)
            (
              'Sample standard deviation',
              formatNumber(math.sqrt(squares / (n - 1))),
            ),
        ];
      },
    ),
  ],
);

Widget fractionScreen(BuildContext context) {
  MathMode mode(String name, String symbol) => MathMode(
    name,
    const [
      MathFormField('a', 'First numerator', '1'),
      MathFormField('b', 'First denominator', '2'),
      MathFormField('c', 'Second numerator', '1'),
      MathFormField('d', 'Second denominator', '3'),
    ],
    (v) {
      final a = _integer(v, 'a'), b = _integer(v, 'b');
      final c = _integer(v, 'c'), d = _integer(v, 'd');
      if (b == 0 || d == 0) {
        throw const FormatException('Denominator cannot be zero');
      }
      late int n, m;
      switch (symbol) {
        case '+':
          n = a * d + c * b;
          m = b * d;
        case '-':
          n = a * d - c * b;
          m = b * d;
        case '*':
          n = a * c;
          m = b * d;
        default:
          n = a * d;
          m = b * c;
      }
      final simplified = fraction(n, m);
      final parts = simplified.split('/');
      var mixed = simplified;
      if (parts.length == 2) {
        final top = int.parse(parts[0]);
        final bottom = int.parse(parts[1]);
        if (top.abs() > bottom) {
          mixed =
              '${top < 0 ? '-' : ''}${top.abs() ~/ bottom} ${top.abs() % bottom}/$bottom';
        }
      }
      return [
        ('Simplified fraction', simplified),
        ('Mixed number', mixed),
        ('Decimal', formatNumber(n / m)),
      ];
    },
  );

  return MathFormScreen(
    title: mt(context, 'Sehemu', 'Fractions'),
    modes: [
      mode('Add', '+'),
      mode('Subtract', '-'),
      mode('Multiply', '*'),
      mode('Divide', '/'),
    ],
  );
}

Widget numberToolsScreen(BuildContext context) => MathFormScreen(
  title: mt(context, 'Zana za namba', 'Number Tools'),
  modes: [
    MathMode('Prime factors', const [MathFormField('n', 'Number', '360')], (v) {
      final n = _integer(v, 'n');
      final factors = primeFactors(n);
      final divisors = <int>[];
      for (var d = 1; d * d <= n; d++) {
        if (n % d == 0) {
          divisors.add(d);
          if (d != n ~/ d) divisors.add(n ~/ d);
        }
      }
      divisors.sort();
      final counts = <int, int>{};
      for (final f in factors) {
        counts[f] = (counts[f] ?? 0) + 1;
      }
      return [
        (
          'Prime factorization',
          counts.entries
              .map((e) => e.value == 1 ? '${e.key}' : '${e.key}^${e.value}')
              .join(' × '),
        ),
        ('Prime', factors.length == 1 ? 'Yes' : 'No'),
        ('Number of divisors', '${divisors.length}'),
        ('Sum of divisors', '${divisors.fold<int>(0, (a, b) => a + b)}'),
        ('Divisors', divisors.join(', ')),
      ];
    }),
    MathMode(
      'GCD and LCM',
      const [
        MathFormField('a', 'First number', '24'),
        MathFormField('b', 'Second number', '36'),
      ],
      (v) {
        final a = _integer(v, 'a').abs(), b = _integer(v, 'b').abs();
        final g = gcd(a, b);
        final lcm = a == 0 || b == 0
            ? BigInt.zero
            : BigInt.from(a ~/ g) * BigInt.from(b);
        return [
          ('Greatest common divisor', '$g'),
          ('Least common multiple', '$lcm'),
          if (g != 0) ('Simplified ratio', '${a ~/ g} : ${b ~/ g}'),
        ];
      },
    ),
    MathMode(
      'Number bases',
      const [
        MathFormField('n', 'Number', '255', numeric: false),
        MathFormField('base', 'Input base (2–36)', '10'),
      ],
      (v) {
        final base = _integer(v, 'base');
        if (base < 2 || base > 36) {
          throw const FormatException('Base must be between 2 and 36');
        }
        final n = BigInt.tryParse(v.text('n'), radix: base);
        if (n == null) {
          throw FormatException('Invalid number for base $base');
        }
        return [
          ('Binary (base 2)', n.toRadixString(2)),
          ('Octal (base 8)', n.toRadixString(8)),
          ('Decimal (base 10)', n.toRadixString(10)),
          ('Hexadecimal (base 16)', n.toRadixString(16).toUpperCase()),
        ];
      },
    ),
    MathMode(
      'Permutations and combinations',
      const [
        MathFormField('n', 'n (total items)', '5'),
        MathFormField('r', 'r (items chosen)', '3'),
      ],
      (v) {
        final n = _integer(v, 'n'), r = _integer(v, 'r');
        if (n < 0 || r < 0 || r > n || n > 1000) {
          throw const FormatException(
            'Use whole numbers with 0 ≤ r ≤ n ≤ 1000',
          );
        }
        var p = BigInt.one;
        var c = BigInt.one;
        for (var i = 0; i < r; i++) {
          p *= BigInt.from(n - i);
          c = c * BigInt.from(n - i) ~/ BigInt.from(i + 1);
        }
        return [('Permutations nPr', '$p'), ('Combinations nCr', '$c')];
      },
      shortName: 'Permutations',
    ),
    MathMode('Factorial', const [MathFormField('n', 'Number (0–1000)', '6')], (
      v,
    ) {
      final n = _integer(v, 'n');
      if (n < 0 || n > 1000) {
        throw const FormatException('Enter a whole number from 0 to 1000');
      }
      var result = BigInt.one;
      for (var i = 2; i <= n; i++) {
        result *= BigInt.from(i);
      }
      return [('$n!', '$result'), ('Number of digits', '${'$result'.length}')];
    }),
    MathMode(
      'Division and remainder',
      const [
        MathFormField('a', 'Dividend', '47'),
        MathFormField('b', 'Divisor', '5'),
      ],
      (v) {
        final a = _integer(v, 'a'), b = _integer(v, 'b');
        if (b == 0) throw const FormatException('Divisor cannot be zero');
        return [
          ('Quotient', '${a ~/ b}'),
          ('Remainder', '${a.remainder(b)}'),
          ('Decimal', formatNumber(a / b)),
        ];
      },
      shortName: 'Division',
    ),
  ],
);

Widget matrixScreen(BuildContext context) => MathFormScreen(
  title: mt(context, 'Matriki', 'Matrices'),
  modes: [
    MathMode(
      '2 × 2 matrix',
      const [
        MathFormField('a', 'Row 1, column 1', '4'),
        MathFormField('b', 'Row 1, column 2', '7'),
        MathFormField('c', 'Row 2, column 1', '2'),
        MathFormField('d', 'Row 2, column 2', '6'),
      ],
      (v) {
        final a = v.number('a'), b = v.number('b');
        final c = v.number('c'), d = v.number('d');
        final det = a * d - b * c;
        String row(double x, double y) =>
            '[ ${formatNumber(x)},  ${formatNumber(y)} ]';
        return [
          ('Determinant', formatNumber(det)),
          ('Trace', formatNumber(a + d)),
          ('Transpose', '${row(a, c)}\n${row(b, d)}'),
          (
            'Inverse',
            det == 0
                ? 'This matrix has no inverse'
                : '${row(d / det, -b / det)}\n${row(-c / det, a / det)}',
          ),
        ];
      },
      matrix: true,
      shortName: '2 × 2',
    ),
    MathMode(
      '3 × 3 matrix',
      const [
        MathFormField('m11', 'Row 1, column 1', '1'),
        MathFormField('m12', 'Row 1, column 2', '2'),
        MathFormField('m13', 'Row 1, column 3', '3'),
        MathFormField('m21', 'Row 2, column 1', '0'),
        MathFormField('m22', 'Row 2, column 2', '1'),
        MathFormField('m23', 'Row 2, column 3', '4'),
        MathFormField('m31', 'Row 3, column 1', '5'),
        MathFormField('m32', 'Row 3, column 2', '6'),
        MathFormField('m33', 'Row 3, column 3', '0'),
      ],
      (v) {
        final m = [
          for (var r = 1; r <= 3; r++)
            [for (var c = 1; c <= 3; c++) v.number('m$r$c')],
        ];
        final cof = List.generate(3, (_) => List<double>.filled(3, 0));
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 3; c++) {
            final rows = [
              for (var i = 0; i < 3; i++)
                if (i != r) i,
            ];
            final cols = [
              for (var i = 0; i < 3; i++)
                if (i != c) i,
            ];
            final minor =
                m[rows[0]][cols[0]] * m[rows[1]][cols[1]] -
                m[rows[0]][cols[1]] * m[rows[1]][cols[0]];
            cof[r][c] = (r + c).isEven ? minor : -minor;
          }
        }
        final det =
            m[0][0] * cof[0][0] + m[0][1] * cof[0][1] + m[0][2] * cof[0][2];
        String show(List<List<double>> matrix) => matrix
            .map((r) => '[ ${r.map(formatNumber).join(',  ')} ]')
            .join('\n');
        return [
          ('Determinant', formatNumber(det)),
          ('Trace', formatNumber(m[0][0] + m[1][1] + m[2][2])),
          (
            'Transpose',
            show([
              for (var r = 0; r < 3; r++) [for (var c = 0; c < 3; c++) m[c][r]],
            ]),
          ),
          (
            'Inverse',
            det == 0
                ? 'This matrix has no inverse'
                : show([
                    for (var r = 0; r < 3; r++)
                      [for (var c = 0; c < 3; c++) cof[c][r] / det],
                  ]),
          ),
        ];
      },
      matrix: true,
      shortName: '3 × 3',
    ),
  ],
);

Widget percentageScreen(BuildContext context) => MathFormScreen(
  title: mt(context, 'Asilimia', 'Percentages'),
  modes: [
    MathMode(
      'Percentage of a number',
      const [
        MathFormField('p', 'Percentage (%)', '15'),
        MathFormField('x', 'Number', '200'),
      ],
      (v) {
        final p = v.number('p'), x = v.number('x');
        final result = p * x / 100;
        return [
          ('Value', formatNumber(result)),
          ('Decimal', formatNumber(p / 100)),
          ('Number plus percentage', formatNumber(x + result)),
          ('Number minus percentage', formatNumber(x - result)),
        ];
      },
      description: 'Result = percentage ÷ 100 × number',
      shortName: 'Percentage',
    ),
    MathMode(
      'Score percentage',
      const [
        MathFormField('s', 'Score', '45'),
        MathFormField('t', 'Total', '60'),
      ],
      (v) {
        final t = v.number('t');
        if (t == 0) throw const FormatException('Total cannot be zero');
        final s = v.number('s');
        return [
          ('Percentage', '${formatNumber(s / t * 100)}%'),
          ('Difference from total', formatNumber(t - s)),
          ('Decimal', formatNumber(s / t)),
        ];
      },
      description: 'Percentage = score ÷ total × 100',
      shortName: 'Score',
    ),
    MathMode(
      'Percentage change',
      const [
        MathFormField('a', 'Original value', '80'),
        MathFormField('b', 'New value', '100'),
      ],
      (v) {
        final a = v.number('a'), b = v.number('b');
        if (a == 0) {
          throw const FormatException('Original value cannot be zero');
        }
        final change = (b - a) / a.abs() * 100;
        return [
          ('Change', '${formatNumber(change)}%'),
          (
            'Type',
            change > 0
                ? 'Increase'
                : change < 0
                ? 'Decrease'
                : 'No change',
          ),
          ('Difference', formatNumber(b - a)),
        ];
      },
      description:
          'Change = (new value − original value) ÷ |original value| × 100',
      shortName: 'Change',
    ),
    MathMode(
      'Discount',
      const [
        MathFormField('price', 'Original price', '10000'),
        MathFormField('d', 'Discount (%)', '20'),
      ],
      (v) {
        final price = v.number('price'), d = v.number('d');
        if (price < 0 || d < 0 || d > 100) {
          throw const FormatException(
            'Enter a non-negative price and a discount from 0 to 100',
          );
        }
        final saving = price * d / 100;
        return [
          ('Final price', formatNumber(price - saving)),
          ('Amount saved', formatNumber(saving)),
        ];
      },
      description: 'Final price = price × (1 − discount ÷ 100)',
    ),
  ],
);
