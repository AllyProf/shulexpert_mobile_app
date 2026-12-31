import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/core/widgets/app_update_gate.dart';
import 'package:shule_xpert/core/widgets/in_app_notifier.dart';
import 'package:shule_xpert/features/auth/data/auth_provider.dart';
import 'package:shule_xpert/features/splash/presentation/splash_screen.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  bool get isAuthenticated => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('shule_xpert/app_update');
  final calls = <String>[];
  var available = true;
  var priority = 0;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SplashStatus.instance.finish();
    calls.clear();
    available = true;
    priority = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'check') {
            return {
              'available': available,
              'versionCode': 2,
              'priority': priority,
            };
          }
          return 'accepted';
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> show(WidgetTester tester) async {
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LocaleProvider>.value(value: locale),
          ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
        ],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          builder: (_, child) => AppUpdateGate(child: child!),
          home: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('shows update and starts Google Play update', (tester) async {
    await show(tester);
    expect(find.text('Update available'), findsOneWidget);
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    expect(calls, ['check', 'start']);
    expect(find.text('Update available'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: android);

  testWidgets('allows postponing an optional update', (tester) async {
    await show(tester);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    expect(calls, ['check']);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: android);

  testWidgets('keeps required update visible', (tester) async {
    priority = 5;
    await show(tester);
    expect(find.text('Later'), findsNothing);
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: android);

  testWidgets('shows nothing when the app is up to date', (tester) async {
    available = false;
    await show(tester);
    expect(find.text('Update available'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: android);
}
