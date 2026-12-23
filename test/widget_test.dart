import 'package:flutter_test/flutter_test.dart';
import 'package:shule_xpert/main.dart';

void main() {
  testWidgets('ShuleXpert app boots to login', (tester) async {
    await tester.pumpWidget(const ShuleXpertApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('ShuleXpert'), findsWidgets);
  });
}
