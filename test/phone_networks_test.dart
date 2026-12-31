import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/core/services/phone_networks.dart';
import 'package:shule_xpert/core/widgets/app_form_fields.dart';
import 'package:shule_xpert/features/board/presentation/board_widgets.dart';
import 'package:shule_xpert/features/teacher/presentation/teacher_kit.dart';

Widget _app(LocaleProvider locale, Widget child) =>
    ChangeNotifierProvider<LocaleProvider>.value(
      value: locale,
      child: MaterialApp(
        home: Scaffold(
          body: Column(children: [child, const TextField(key: Key('other'))]),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final networks = PhoneNetworks.instance;

  test('every prefix gives its network', () {
    const expected = {
      'Vodacom': ['072', '074', '075', '076', '079'],
      'Airtel': ['066', '068', '069', '078'],
      'Yas': ['065', '067', '070', '071', '077'],
      'Halotel': ['061', '062', '063'],
      'TTCL': ['073'],
    };
    expected.forEach((name, prefixes) {
      for (final p in prefixes) {
        expect(networks.detect('${p}1234567').network?.name, name, reason: p);
      }
    });
  });

  test('all ways of writing a number', () {
    for (final v in ['0754123456', '754123456', '+255 754 123 456']) {
      expect(networks.detect(v).network?.name, 'Vodacom', reason: v);
    }
    expect(networks.detect('').status, PhoneNetworkStatus.empty);
    expect(networks.detect('255').status, PhoneNetworkStatus.empty);
    expect(networks.detect('075412345').status, PhoneNetworkStatus.incomplete);
    expect(networks.detect('0641234567').status, PhoneNetworkStatus.unknown);
    expect(networks.detect('07541234567').status, PhoneNetworkStatus.unknown);
  });

  test('a bad server reply keeps the current list', () {
    expect(networks.apply(null), isFalse);
    expect(networks.apply({'networks': []}), isFalse);
    expect(networks.detect('0754123456').network?.name, 'Vodacom');
  });

  testWidgets('form field: searching, then the network', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      _app(LocaleProvider(), AppPhoneField(controller: controller)),
    );
    final field = find.byType(TextFormField);

    await tester.enterText(field, '0754');
    await tester.pump();
    expect(controller.text, '754');
    expect(find.text('Searching...').evaluate().length +
        find.text('Inatafuta...').evaluate().length, 1);
    expect(find.text('Vodacom'), findsNothing);

    // The leading zero must not cost the last digit.
    await tester.enterText(field, '0754123456');
    await tester.pump();
    expect(controller.text, '754123456');
    expect(find.text('Vodacom'), findsOneWidget);

    await tester.enterText(field, '255688123456');
    await tester.pump();
    expect(controller.text, '688123456');
    expect(find.text('Airtel'), findsOneWidget);

    // Left unfinished: nothing is shown.
    await tester.enterText(field, '7541');
    await tester.tap(find.byKey(const Key('other')));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('edit profile form shows the network and sends the number', (
    tester,
  ) async {
    Map<String, String>? saved;
    await tester.pumpWidget(
      _app(
        LocaleProvider(),
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showSpecForm(
              context,
              title: 'Edit profile',
              submit: 'Save',
              fields: const [
                FSpec(
                  'phone_number',
                  'Phone number',
                  type: FType.phone,
                  initial: '0616775800',
                ),
              ],
              onSubmit: (values, _) async {
                saved = values;
                return 'ok';
              },
            ),
            child: const Text('edit'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    expect(find.text('Halotel'), findsOneWidget);

    await tester.enterText(find.text('0616775800'), '0754123456');
    await tester.pump();
    expect(find.text('Vodacom'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // The form asks to confirm first.
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(saved, {'phone_number': '0754123456'});
  });

  testWidgets('board field: phone only', (tester) async {
    final controller = TextEditingController(text: '255713123456');
    await tester.pumpWidget(
      _app(
        LocaleProvider(),
        BoardTextField(
          label: 'Contact',
          controller: controller,
          keyboardType: TextInputType.phone,
        ),
      ),
    );
    expect(find.text('Yas'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        LocaleProvider(),
        BoardTextField(label: 'Name', controller: controller),
      ),
    );
    expect(find.text('Yas'), findsNothing);
  });
}
