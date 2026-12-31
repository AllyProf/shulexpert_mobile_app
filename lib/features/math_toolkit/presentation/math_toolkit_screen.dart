import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import 'additional_tools.dart';
import 'calculation_tools.dart';
import 'conversion_tools.dart';
import 'formula_screen.dart';
import 'math_common.dart';
import 'periodic_table_screen.dart';

class MathToolkitScreen extends StatelessWidget {
  const MathToolkitScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    final tools = <(IconData, Color, String, String, WidgetBuilder)>[
      (
        Icons.calculate_rounded,
        const Color(0xFF940000),
        l.t('Kikokotoo cha sayansi', 'Scientific Calculator'),
        l.t(
          'Trigonometria, mizizi na historia',
          'Trigonometry, roots and history',
        ),
        (_) => const ScientificCalculatorScreen(),
      ),
      (
        Icons.functions_rounded,
        const Color(0xFF1565C0),
        l.t('Logarithimu', 'Logarithms'),
        l.t(
          'Logarithimu na milinganyo',
          'Logarithms and exponential equations',
        ),
        logarithmScreen,
      ),
      (
        Icons.swap_horiz_rounded,
        const Color(0xFF00897B),
        l.t('Kibadilisha vipimo', 'Unit Converter'),
        l.t(
          'Urefu, uzito, joto na zaidi',
          'Length, mass, temperature and more',
        ),
        (_) => const UnitConverterScreen(),
      ),
      (
        Icons.science_rounded,
        const Color(0xFF7E57C2),
        l.t('Jedwali la elementi', 'Periodic Table'),
        l.t('Elementi zote 118', 'All 118 chemical elements'),
        (_) => const PeriodicTableScreen(),
      ),
      (
        Icons.show_chart_rounded,
        const Color(0xFFEF6C00),
        l.t('Kalkulasi', 'Calculus'),
        l.t(
          'Derivatives, integrals na grafu',
          'Derivatives, integrals and graphs',
        ),
        (_) => const CalculusScreen(),
      ),
      (
        Icons.menu_book_rounded,
        const Color(0xFF2E7D32),
        l.t('Fomula', 'Formulas'),
        l.t(
          'Hisabati, fizikia, kemia na zaidi',
          'Maths, physics, chemistry and more',
        ),
        (_) => const FormulaScreen(),
      ),
      (
        Icons.balance_rounded,
        const Color(0xFFC2185B),
        l.t('Kutatua milinganyo', 'Equation Solver'),
        l.t(
          'Milinganyo ya quadratic na sambamba',
          'Quadratic and simultaneous equations',
        ),
        equationSolverScreen,
      ),
      (
        Icons.bar_chart_rounded,
        const Color(0xFF0277BD),
        l.t('Takwimu', 'Statistics'),
        l.t(
          'Wastani, kati na mtawanyiko',
          'Mean, median and standard deviation',
        ),
        statisticsScreen,
      ),
      (
        Icons.pie_chart_outline_rounded,
        const Color(0xFF6D4C41),
        l.t('Sehemu', 'Fractions'),
        l.t(
          'Kokotoa na kurahisisha sehemu',
          'Calculate and simplify fractions',
        ),
        fractionScreen,
      ),
      (
        Icons.pin_rounded,
        const Color(0xFF455A64),
        l.t('Zana za namba', 'Number Tools'),
        l.t(
          'Namba tangu, besi na michanganyiko',
          'Primes, number bases and combinations',
        ),
        numberToolsScreen,
      ),
      (
        Icons.grid_on_rounded,
        const Color(0xFF5E35B1),
        l.t('Matriki', 'Matrices'),
        l.t('Determinant na inverse', 'Determinant, transpose and inverse'),
        matrixScreen,
      ),
      (
        Icons.percent_rounded,
        const Color(0xFFAD1457),
        l.t('Asilimia', 'Percentages'),
        l.t('Alama na mabadiliko ya asilimia', 'Scores and percentage changes'),
        percentageScreen,
      ),
    ];

    return MathPage(
      title: l.t('Zana za Hisabati', 'Mathematics Toolkit'),
      subtitle: l.t('Zana za kujifunzia', 'Learning tools'),
      children: [
        HomeServicesActionGrid(
          items: [
            for (final tool in tools)
              (
                tool.$1,
                context.palette.isDark
                    ? Color.lerp(tool.$2, Colors.white, 0.5)!
                    : tool.$2,
                tool.$3,
                () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: tool.$5)),
              ),
          ],
        ),
      ],
    );
  }
}
