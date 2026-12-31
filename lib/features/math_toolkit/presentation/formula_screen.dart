import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../data/math_engine.dart';
import 'calculation_tools.dart';
import 'math_common.dart';

class Formula {
  final String subject;
  final String name;
  final String expression;
  final String explanation;
  final String output;
  final String calculate;
  final Map<String, String> variables;

  const Formula(
    this.subject,
    this.name,
    this.expression,
    this.explanation, {
    this.output = '',
    this.calculate = '',
    this.variables = const {},
  });
}

const formulas = <Formula>[
  Formula(
    'Mathematics',
    'Area of a circle',
    'A = πr²',
    'r is the radius.',
    output: 'Area',
    calculate: 'pi*r^2',
    variables: {'r': 'Radius'},
  ),
  Formula(
    'Mathematics',
    'Circumference of a circle',
    'C = 2πr',
    'r is the radius.',
    output: 'Circumference',
    calculate: '2*pi*r',
    variables: {'r': 'Radius'},
  ),
  Formula(
    'Mathematics',
    'Area of a triangle',
    'A = ½ × b × h',
    'b is the base and h is the perpendicular height.',
    output: 'Area',
    calculate: '0.5*b*h',
    variables: {'b': 'Base', 'h': 'Height'},
  ),
  Formula(
    'Mathematics',
    'Pythagoras theorem',
    'c = √(a² + b²)',
    'c is the hypotenuse of a right-angled triangle.',
    output: 'Hypotenuse',
    calculate: 'sqrt(a^2+b^2)',
    variables: {'a': 'Side a', 'b': 'Side b'},
  ),
  Formula(
    'Mathematics',
    'Quadratic formula',
    'x = (−b ± √(b² − 4ac)) / 2a',
    'Roots of ax² + bx + c = 0.',
  ),
  Formula(
    'Mathematics',
    'Volume of a sphere',
    'V = ⁴⁄₃ πr³',
    'r is the radius.',
    output: 'Volume',
    calculate: '4/3*pi*r^3',
    variables: {'r': 'Radius'},
  ),
  Formula(
    'Mathematics',
    'Volume of a cylinder',
    'V = πr²h',
    'r is the radius and h is the height.',
    output: 'Volume',
    calculate: 'pi*r^2*h',
    variables: {'r': 'Radius', 'h': 'Height'},
  ),
  Formula(
    'Mathematics',
    'Volume of a cone',
    'V = ⅓ πr²h',
    'r is the radius and h is the height.',
    output: 'Volume',
    calculate: 'pi*r^2*h/3',
    variables: {'r': 'Radius', 'h': 'Height'},
  ),
  Formula(
    'Mathematics',
    'Arithmetic sequence',
    'aₙ = a + (n − 1)d',
    'a is the first term, n is the term number and d is the common difference.',
    output: 'nth term',
    calculate: 'a+(n-1)*d',
    variables: {
      'a': 'First term',
      'n': 'Term number',
      'd': 'Common difference',
    },
  ),
  Formula(
    'Mathematics',
    'Geometric sequence',
    'aₙ = a × rⁿ⁻¹',
    'a is the first term, r is the common ratio and n is the term number.',
    output: 'nth term',
    calculate: 'a*r^(n-1)',
    variables: {'a': 'First term', 'r': 'Common ratio', 'n': 'Term number'},
  ),
  Formula(
    'Mathematics',
    'Probability',
    'P(E) = favourable outcomes / total outcomes',
    'For equally likely outcomes.',
    output: 'Probability',
    calculate: 'f/t',
    variables: {'f': 'Favourable outcomes', 't': 'Total outcomes'},
  ),
  Formula(
    'Physics',
    'Speed',
    'v = d / t',
    'Distance divided by time.',
    output: 'Speed (m/s)',
    calculate: 'd/t',
    variables: {'d': 'Distance (m)', 't': 'Time (s)'},
  ),
  Formula(
    'Physics',
    'Newton’s second law',
    'F = ma',
    'Force equals mass times acceleration.',
    output: 'Force (N)',
    calculate: 'm*a',
    variables: {'m': 'Mass (kg)', 'a': 'Acceleration (m/s²)'},
  ),
  Formula(
    'Physics',
    'Kinetic energy',
    'KE = ½ mv²',
    'm is mass and v is velocity.',
    output: 'Kinetic energy (J)',
    calculate: '0.5*m*v^2',
    variables: {'m': 'Mass (kg)', 'v': 'Velocity (m/s)'},
  ),
  Formula(
    'Physics',
    'Gravitational potential energy',
    'PE = mgh',
    'Uses g = 9.81 m/s².',
    output: 'Potential energy (J)',
    calculate: 'm*9.81*h',
    variables: {'m': 'Mass (kg)', 'h': 'Height (m)'},
  ),
  Formula(
    'Physics',
    'Final velocity',
    'v = u + at',
    'u is initial velocity, a is acceleration and t is time.',
    output: 'Final velocity (m/s)',
    calculate: 'u+a*t',
    variables: {
      'u': 'Initial velocity (m/s)',
      'a': 'Acceleration (m/s²)',
      't': 'Time (s)',
    },
  ),
  Formula(
    'Physics',
    'Displacement',
    's = ut + ½ at²',
    'For constant acceleration.',
    output: 'Displacement (m)',
    calculate: 'u*t+0.5*a*t^2',
    variables: {
      'u': 'Initial velocity (m/s)',
      'a': 'Acceleration (m/s²)',
      't': 'Time (s)',
    },
  ),
  Formula(
    'Physics',
    'Ohm’s law',
    'V = IR',
    'Voltage equals current times resistance.',
    output: 'Voltage (V)',
    calculate: 'i*r',
    variables: {'i': 'Current (A)', 'r': 'Resistance (Ω)'},
  ),
  Formula(
    'Physics',
    'Electrical power',
    'P = VI',
    'Power equals voltage times current.',
    output: 'Power (W)',
    calculate: 'v*i',
    variables: {'v': 'Voltage (V)', 'i': 'Current (A)'},
  ),
  Formula(
    'Physics',
    'Density',
    'ρ = m / V',
    'Mass divided by volume.',
    output: 'Density (kg/m³)',
    calculate: 'm/v',
    variables: {'m': 'Mass (kg)', 'v': 'Volume (m³)'},
  ),
  Formula(
    'Physics',
    'Wave speed',
    'v = fλ',
    'Frequency times wavelength.',
    output: 'Wave speed (m/s)',
    calculate: 'f*w',
    variables: {'f': 'Frequency (Hz)', 'w': 'Wavelength (m)'},
  ),
  Formula(
    'Physics',
    'Pressure',
    'P = F / A',
    'Force per unit area.',
    output: 'Pressure (Pa)',
    calculate: 'f/a',
    variables: {'f': 'Force (N)', 'a': 'Area (m²)'},
  ),
  Formula(
    'Physics',
    'Mass–energy equivalence',
    'E = mc²',
    'c is the speed of light, 299,792,458 m/s.',
    output: 'Energy (J)',
    calculate: 'm*299792458^2',
    variables: {'m': 'Mass (kg)'},
  ),
  Formula(
    'Chemistry',
    'Amount of substance',
    'n = m / M',
    'n is moles, m is mass and M is molar mass.',
    output: 'Amount (mol)',
    calculate: 'm/w',
    variables: {'m': 'Mass (g)', 'w': 'Molar mass (g/mol)'},
  ),
  Formula(
    'Chemistry',
    'Concentration',
    'C = n / V',
    'Moles of solute per litre of solution.',
    output: 'Concentration (mol/L)',
    calculate: 'n/v',
    variables: {'n': 'Amount (mol)', 'v': 'Volume (L)'},
  ),
  Formula(
    'Chemistry',
    'Ideal gas law',
    'PV = nRT',
    'R = 8.314462618 J/(mol·K). Calculates pressure.',
    output: 'Pressure (Pa)',
    calculate: 'n*8.314462618*t/v',
    variables: {
      'n': 'Amount (mol)',
      't': 'Temperature (K)',
      'v': 'Volume (m³)',
    },
  ),
  Formula(
    'Chemistry',
    'Dilution',
    'C₁V₁ = C₂V₂',
    'Finds the final concentration C₂.',
    output: 'Final concentration',
    calculate: 'c*a/b',
    variables: {
      'c': 'Initial concentration',
      'a': 'Initial volume',
      'b': 'Final volume',
    },
  ),
  Formula(
    'Chemistry',
    'pH',
    'pH = −log₁₀[H⁺]',
    '[H⁺] is the hydrogen ion concentration in mol/L.',
    output: 'pH',
    calculate: '-log(h)',
    variables: {'h': 'Hydrogen ion concentration (mol/L)'},
  ),
  Formula(
    'Chemistry',
    'Percentage yield',
    'Yield % = actual yield / theoretical yield × 100',
    'Compares the amount obtained with the amount expected.',
    output: 'Yield (%)',
    calculate: 'a/t*100',
    variables: {'a': 'Actual yield', 't': 'Theoretical yield'},
  ),
  Formula(
    'Biology',
    'Magnification',
    'Magnification = image size / actual size',
    'Use the same unit for both sizes.',
    output: 'Magnification',
    calculate: 'i/a',
    variables: {'i': 'Image size', 'a': 'Actual size'},
  ),
  Formula(
    'Biology',
    'Body mass index',
    'BMI = mass / height²',
    'Mass in kilograms and height in metres.',
    output: 'BMI (kg/m²)',
    calculate: 'm/h^2',
    variables: {'m': 'Mass (kg)', 'h': 'Height (m)'},
  ),
  Formula(
    'Biology',
    'Population growth',
    'N = N₀ × eʳᵗ',
    'Exponential growth model. r is the growth rate and t is time.',
    output: 'Population',
    calculate: 'n*exp(r*t)',
    variables: {
      'n': 'Initial population',
      'r': 'Growth rate (decimal)',
      't': 'Time',
    },
  ),
  Formula(
    'Biology',
    'Cardiac output',
    'CO = heart rate × stroke volume',
    'Volume of blood pumped by the heart per minute.',
    output: 'Cardiac output (L/min)',
    calculate: 'h*s/1000',
    variables: {'h': 'Heart rate (beats/min)', 's': 'Stroke volume (mL)'},
  ),
  Formula(
    'Economics and finance',
    'Simple interest',
    'I = P × R × T / 100',
    'P is principal, R is annual rate and T is time in years.',
    output: 'Interest',
    calculate: 'p*r*t/100',
    variables: {'p': 'Principal', 'r': 'Annual rate (%)', 't': 'Time (years)'},
  ),
  Formula(
    'Economics and finance',
    'Compound interest',
    'A = P(1 + R/100)ᵀ',
    'Final amount with interest compounded annually.',
    output: 'Final amount',
    calculate: 'p*(1+r/100)^t',
    variables: {'p': 'Principal', 'r': 'Annual rate (%)', 't': 'Time (years)'},
  ),
  Formula(
    'Economics and finance',
    'Profit',
    'Profit = Revenue − Cost',
    'A negative result is a loss.',
    output: 'Profit',
    calculate: 'r-c',
    variables: {'r': 'Revenue', 'c': 'Cost'},
  ),
  Formula(
    'Economics and finance',
    'Price elasticity of demand',
    'PED = % change in quantity demanded / % change in price',
    'Measures how demand responds to a change in price.',
    output: 'Price elasticity',
    calculate: 'q/p',
    variables: {'q': 'Change in quantity (%)', 'p': 'Change in price (%)'},
  ),
  Formula(
    'Geography',
    'Population density',
    'Density = population / area',
    'Number of people per unit area.',
    output: 'People per km²',
    calculate: 'p/a',
    variables: {'p': 'Population', 'a': 'Area (km²)'},
  ),
  Formula(
    'Geography',
    'Map distance',
    'Actual distance = map distance × scale',
    'Converts a map measurement to actual distance in kilometres.',
    output: 'Actual distance (km)',
    calculate: 'd*s/100000',
    variables: {'d': 'Map distance (cm)', 's': 'Scale denominator (1 : s)'},
  ),
  Formula(
    'Geography',
    'Birth rate',
    'Birth rate = births / population × 1000',
    'Number of births per 1,000 people.',
    output: 'Births per 1,000',
    calculate: 'b/p*1000',
    variables: {'b': 'Births', 'p': 'Population'},
  ),
];

class FormulaScreen extends StatefulWidget {
  const FormulaScreen({super.key});

  @override
  State<FormulaScreen> createState() => _FormulaScreenState();
}

class _FormulaScreenState extends State<FormulaScreen> {
  final _search = TextEditingController();
  String _subject = 'All';
  bool _searchOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Formula f) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MathFormScreen(
          title: f.name,
          modes: [
            MathMode(
              f.name,
              [
                for (final v in f.variables.entries)
                  MathFormField(v.key, v.value, ''),
              ],
              (values) {
                final result = MathExpression.evaluate(
                  f.calculate,
                  variables: {
                    for (final key in f.variables.keys) key: values.number(key),
                  },
                );
                return [(f.output, formatNumber(result))];
              },
              description: '${f.expression}\n${f.explanation}',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _search.text.trim().toLowerCase();
    final subjects = [
      'All',
      ...{for (final f in formulas) f.subject},
    ];
    final filtered = formulas.where((f) {
      return (_subject == 'All' || f.subject == _subject) &&
          (q.isEmpty ||
              f.name.toLowerCase().contains(q) ||
              f.expression.toLowerCase().contains(q) ||
              f.subject.toLowerCase().contains(q));
    }).toList();

    return MathPage(
      title: mt(context, 'Fomula', 'Formulas'),
      actions: [
        MathSearchAction(
          open: _searchOpen,
          onPressed: () => setState(() {
            _searchOpen = !_searchOpen;
            if (!_searchOpen) {
              _search.clear();
              FocusScope.of(context).unfocus();
            }
          }),
        ),
      ],
      children: [
        if (_searchOpen)
          MathSearchField(
            controller: _search,
            hint: mt(context, 'Tafuta fomula', 'Search formulas'),
            onChanged: (_) => setState(() {}),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in subjects)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s == 'All' ? mt(context, 'Zote', 'All') : s),
                    labelStyle: mathText(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: _subject == s ? Colors.white : p.text,
                    ),
                    selected: _subject == s,
                    showCheckmark: false,
                    selectedColor: AppColors.primary,
                    backgroundColor: p.chip,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (_) => setState(() => _subject = s),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                mt(context, 'Hakuna fomula', 'No formulas found'),
                style: TextStyle(color: p.muted),
              ),
            ),
          ),
        for (final f in filtered)
          MathCard(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.name,
                          style: mathText(
                            context,
                            size: 15,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          f.subject,
                          style: mathText(
                            context,
                            size: 11.5,
                            weight: FontWeight.w500,
                            color: p.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: mt(context, 'Nakili', 'Copy'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => copyMath(context, f.expression),
                    icon: Icon(Icons.copy_rounded, size: 18, color: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: p.chip,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  f.expression,
                  style: mathText(
                    context,
                    size: 15,
                    weight: FontWeight.w700,
                    color: mathAccent(context),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      f.explanation,
                      style: mathText(
                        context,
                        size: 12,
                        weight: FontWeight.w500,
                        color: p.muted,
                      ),
                    ),
                  ),
                  if (f.calculate.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _open(f),
                      style: TextButton.styleFrom(
                        foregroundColor: mathAccent(context),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        mt(context, 'Kokotoa', 'Calculate'),
                        style: mathText(
                          context,
                          size: 12,
                          weight: FontWeight.w700,
                          color: mathAccent(context),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
      ],
    );
  }
}
