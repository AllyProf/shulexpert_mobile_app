import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/math_toolkit/data/math_engine.dart';
import 'package:shule_xpert/features/math_toolkit/presentation/conversion_tools.dart';
import 'package:shule_xpert/features/math_toolkit/presentation/formula_screen.dart';
import 'package:shule_xpert/features/math_toolkit/presentation/math_toolkit_screen.dart';

void main() {
  test('evaluates scientific expressions', () {
    expect(MathExpression.evaluate('2+3×4'), 14);
    expect(MathExpression.evaluate('-2^2'), -4);
    expect(MathExpression.evaluate('2^3^2'), 512);
    expect(MathExpression.evaluate('sin(30)'), closeTo(0.5, 1e-10));
    expect(MathExpression.evaluate('5!'), 120);
    expect(MathExpression.evaluate('2(3+4)'), 14);
    expect(MathExpression.evaluate('log(1000)'), closeTo(3, 1e-10));
    expect(MathExpression.evaluate('1.5e-3'), closeTo(0.0015, 1e-12));
    expect(() => MathExpression.evaluate('1/0'), throwsFormatException);
  });

  test('calculates calculus and conversions', () {
    expect(Calculus.derivative('x^2', 3), closeTo(6, 1e-6));
    expect(Calculus.integrate('x^2', 0, 3), closeTo(9, 1e-6));
    expect(
      convertUnit('Temperature', 'Celsius (°C)', 'Fahrenheit (°F)', 100),
      closeTo(212, 1e-10),
    );
    expect(convertUnit('Length', 'Kilometre (km)', 'Metre (m)', 2), 2000);
    for (final f in formulas.where((f) => f.calculate.isNotEmpty)) {
      final result = MathExpression.evaluate(
        f.calculate,
        variables: {for (final key in f.variables.keys) key: 2},
      );
      expect(result.isFinite, isTrue, reason: f.name);
    }
  });

  testWidgets('opens every mathematics tool', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: locale,
        child: const MaterialApp(home: MathToolkitScreen()),
      ),
    );
    await tester.pumpAndSettle();

    for (final name in [
      'Scientific Calculator',
      'Logarithms',
      'Unit Converter',
      'Periodic Table',
      'Calculus',
      'Formulas',
      'Equation Solver',
      'Statistics',
      'Fractions',
      'Number Tools',
      'Matrices',
      'Percentages',
    ]) {
      await tester.ensureVisible(find.text(name));
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
      expect(find.byType(MathToolkitScreen), findsNothing, reason: name);
      if (name == 'Periodic Table') {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        expect(find.text('H'), findsOneWidget);
      }
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
    }
  });
}
