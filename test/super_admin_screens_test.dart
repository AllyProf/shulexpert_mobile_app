import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/api/api_client.dart';
import 'package:shule_xpert/core/api/token_store.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/dashboard/presentation/widgets/home_chrome.dart';
import 'package:shule_xpert/features/shell/presentation/role_bottom_nav.dart';
import 'package:shule_xpert/features/super_admin/data/super_admin_api.dart';
import 'package:shule_xpert/features/super_admin/data/super_admin_provider.dart';
import 'package:shule_xpert/features/super_admin/presentation/super_admin_tickets_screen.dart';

class _Store extends TokenStore {
  @override
  Future<String?> read() async => 't';
}

void main() {
  late List<Uri> asked;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    asked = [];
  });

  Future<void> open(WidgetTester tester, Widget page, {double text = 1}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = SuperAdminApi(
      ApiClient(
        tokenStore: _Store(),
        langCode: () => 'en',
        httpClient: MockClient((req) async {
          asked.add(req.url);
          return http.Response(
            jsonEncode({
              'data': {
                'tickets': {
                  'data': [
                    {
                      'id': 1,
                      'subject': 'Cannot print results',
                      'status': 'open',
                      'status_label': 'Open',
                      'priority_label': 'High',
                      'school': {'school_name': 'Sample School'},
                      'created_human': '2 hours ago',
                    },
                  ],
                  'current_page': 1,
                  'last_page': 1,
                },
                'summary': {'queue': 3},
                'options': {
                  'statuses': {'open': 'Open', 'closed': 'Closed'},
                  'priorities': {'high': 'High'},
                  'categories': {'bug': 'Bug'},
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: locale),
          Provider.value(value: api),
          ChangeNotifierProvider(create: (_) => SuperAdminProvider(api)),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          routerConfig: GoRouter(
            routes: [GoRoute(path: '/', builder: (_, _) => page)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tickets: one filter button, filters can be removed', (
    tester,
  ) async {
    await open(
      tester,
      SuperAdminTicketsScreen(embedded: true, onBack: () {}),
    );
    // Back, search and filter only, so the title has room.
    expect(find.byType(IconButton), findsNWidgets(3));

    await tester.tap(find.byTooltip('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    expect(asked.last.queryParameters['status'], 'closed');
    expect(find.text('Status: Closed'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(asked.last.queryParameters['status'] ?? '', '');
    expect(find.text('Status: Closed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ticket Send button is clear of the bottom bar', (tester) async {
    const nav = [
      NavSpec(Icons.home_rounded, 'Home'),
      NavSpec(Icons.mail_rounded, 'Inquiries', center: true),
      NavSpec(Icons.person_outline_rounded, 'Account'),
    ];
    await open(
      tester,
      Scaffold(
        resizeToAvoidBottomInset: false,
        body: const RoleNavInset(
          active: true,
          child: SuperAdminTicketDetailScreen(ticketId: 1),
        ),
        bottomNavigationBar: RoleBottomNav(
          items: nav,
          index: 0,
          onTap: (_) {},
        ),
      ),
    );
    final send = tester.getRect(find.widgetWithText(ElevatedButton, 'Send'));
    final centre = tester.getRect(
      find.descendant(
        of: find.byType(RoleBottomNav),
        matching: find.widgetWithIcon(GestureDetector, Icons.mail_rounded),
      ),
    );
    expect(send.bottom, lessThan(centre.top));
    expect(tester.takeException(), isNull);
  });

  for (final text in [1.0, 1.6]) {
    testWidgets('service cards fit at text size $text', (tester) async {
      await open(
        tester,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HomeServicesGrid(
                cards: true,
                items: [
                  for (var i = 0; i < 9; i++)
                    (Icons.sms_rounded, Colors.teal, 'My Notebook $i', '/'),
                ],
                badges: const [3],
              ),
            ],
          ),
        ),
        text: text,
      );
      expect(find.textContaining('My Notebook'), findsNWidgets(9));
      expect(tester.takeException(), isNull);
    });
  }
}
