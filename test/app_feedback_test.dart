import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_xpert/core/widgets/app_feedback.dart';

void main() {
  late BuildContext ctx;

  Future<void> open(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          ctx = context;
          return const Scaffold();
        },
      ),
    ),
  );

  Finder tick() => find.byWidgetPredicate(
    (w) => '${w.runtimeType}' == '_SuccessPop',
  );

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('success shows only the tick', (tester) async {
    await open(tester);
    showAppToast(ctx, 'Status updated');
    await tester.pump();
    expect(tick(), findsOneWidget);
    expect(find.text('Status updated'), findsNothing);
    await finish(tester);
    expect(tick(), findsNothing);
  });

  testWidgets('success clears an old error', (tester) async {
    await open(tester);
    showAppToast(ctx, 'No internet', error: true);
    await tester.pump();
    expect(find.text('No internet'), findsOneWidget);
    expect(tick(), findsNothing);
    showAppToast(ctx, 'Saved');
    await tester.pump();
    await tester.pump();
    expect(find.text('No internet'), findsNothing);
    expect(tick(), findsOneWidget);
    await finish(tester);
  });

  testWidgets('messages that must be read show as text only', (tester) async {
    await open(tester);
    for (final (message, animate) in [
      ('Downloading…', false),
      ('Sent: 5, Failed: 2', true),
    ]) {
      showAppToast(ctx, message, animate: animate);
      await tester.pump();
      await tester.pump();
      expect(find.text(message), findsOneWidget);
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      expect(tick(), findsNothing);
      await finish(tester);
    }
  });
}
