import 'dart:async';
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
import 'package:shule_xpert/core/widgets/ai_agent_button.dart';
import 'package:shule_xpert/features/ai/data/ai_api.dart';
import 'package:shule_xpert/features/ai/presentation/ai_chat_screen.dart';
import 'package:shule_xpert/features/auth/data/auth_api.dart';
import 'package:shule_xpert/features/auth/data/auth_provider.dart';
import 'package:shule_xpert/features/super_admin/data/super_admin_api.dart';
import 'package:shule_xpert/features/super_admin/presentation/super_admin_ai_settings_screen.dart';

class _Store extends TokenStore {
  @override
  Future<String?> read() async => 't';
  @override
  Future<void> write(String value) async {}
  @override
  Future<void> clear() async {}
}

class _Auth extends AuthProvider {
  _Auth(ApiClient client)
    : super(tokenStore: _Store(), authApi: AuthApi(client));
  @override
  bool get isAuthenticated => true;
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<(String, Map<String, dynamic>)> sent;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sent = [];
  });

  Future<void> open(
    WidgetTester tester, {
    Map<String, dynamic> bootstrap = const {},
    Future<http.Response> Function()? chat,
    Map<String, dynamic> settings = const {},
    List<Map<String, dynamic>> users = const [],
    String at = '/',
  }) async {
    final client = ApiClient(
      tokenStore: _Store(),
      langCode: () => 'en',
      httpClient: MockClient((req) async {
        final path = req.url.path.split('/api/v1').last;
        sent.add((
          path,
          req.body.isEmpty
              ? {}
              : Map<String, dynamic>.from(jsonDecode(req.body) as Map),
        ));
        if (path == '/ai/bootstrap') {
          return _json({
            'data': {
              'welcome': 'Hello!',
              'conversations': <Object>[],
              'enabled': true,
              'usage': {'limit': 20, 'used': 8, 'remaining': 12},
              'notice': 'AI can make mistakes. Check important information.',
              ...bootstrap,
            },
          });
        }
        if (path == '/ai/chat') return chat!();
        if (path == '/ai/stop') {
          return _json({
            'data': {
              'usage': {'limit': 20, 'used': 9, 'remaining': 11},
            },
          });
        }
        if (path == '/super-admin/ai-settings') {
          return _json({'data': settings});
        }
        if (path == '/super-admin/ai-settings/users') {
          return _json({'data': users});
        }
        return _json({'data': <Object>[]});
      }),
    );
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    final router = GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AiChatScreen()),
              ),
              child: const Text('open chat'),
            ),
          ),
        ),
        GoRoute(path: '/fees', builder: (_, _) => const Text('Fees page')),
        GoRoute(
          path: '/ai-settings',
          builder: (_, _) => const SuperAdminAiSettingsScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: locale),
          Provider(create: (_) => AiApi(client)),
          Provider(create: (_) => SuperAdminApi(client)),
          ChangeNotifierProvider(
            create: (_) =>
                AuthProvider(tokenStore: _Store(), authApi: AuthApi(client)),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    if (at == '/') {
      await tester.tap(find.text('open chat'));
      await tester.pump();
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<http.Response> Function() answer(Map<String, dynamic> message) =>
      () async => _json({
        'data': {
          'conversation_id': 1,
          'assistant_message': {
            'id': 5,
            'role': 'assistant',
            'content': 'Done.',
            ...message,
          },
          'usage': {'limit': 20, 'used': 9, 'remaining': 11},
        },
      });

  testWidgets('messages left, notice, page button and next questions', (
    tester,
  ) async {
    await open(
      tester,
      chat: answer({
        'actions': [
          {'key': 'fees', 'label': 'Open Fees', 'route': '/fees'},
        ],
        'next': ['How do I pay?'],
      }),
    );
    expect(find.text('12 messages left today'), findsOneWidget);
    expect(
      find.text('AI can make mistakes. Check important information.'),
      findsOneWidget,
    );

    await ask(tester, 'balance?');
    await settle(tester);
    expect(find.text('11 messages left today'), findsOneWidget);

    await tester.tap(find.text('How do I pay?'));
    await settle(tester);
    expect(
      sent.where((r) => r.$1 == '/ai/chat').last.$2['message'],
      'How do I pay?',
    );

    await tester.tap(find.text('Open Fees').last);
    await settle(tester);
    expect(find.text('Fees page'), findsOneWidget);
    expect(find.byType(AiChatScreen), findsNothing);
    await close(tester);
  });

  testWidgets('stop cancels the answer and gives the question back', (
    tester,
  ) async {
    final late = Completer<http.Response>();
    await open(tester, chat: () => late.future);
    await ask(tester, 'long question');
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();

    final stop = sent.lastWhere((r) => r.$1 == '/ai/stop');
    final chat = sent.lastWhere((r) => r.$1 == '/ai/chat');
    expect(stop.$2['request_id'], chat.$2['request_id']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'long question',
    );

    late.complete(await answer({'content': 'Too late'})());
    await settle(tester);
    expect(find.textContaining('Too late', findRichText: true), findsNothing);
    expect(find.text('11 messages left today'), findsOneWidget);
    await close(tester);
  });

  testWidgets('thumbs down is sent and can be taken back', (tester) async {
    await open(tester, chat: answer({}));
    await ask(tester, 'hi');
    await settle(tester);

    await tester.tap(find.byIcon(Icons.thumb_down_outlined));
    await settle(tester);
    expect(sent.last.$1, '/ai/messages/5/rating');
    expect(sent.last.$2['rating'], -1);
    await tester.tap(find.byIcon(Icons.thumb_down_rounded));
    await settle(tester);
    expect(sent.last.$2['rating'], 0);
    await close(tester);
  });

  testWidgets('teacher edits a draft and saves it to the notebook', (
    tester,
  ) async {
    await open(
      tester,
      chat: answer({
        'draft': {'type': 'quiz', 'title': 'Fractions', 'body': '**1.** Half?'},
      }),
    );
    await ask(tester, 'quiz');
    await settle(tester);
    await tester.tap(find.text('Edit and save'));
    await settle(tester);

    expect(find.text('1. Half?'), findsOneWidget);
    await tester.enterText(find.text('1. Half?'), '1. Quarter?');
    await tester.tap(find.text('Save to Notebook'));
    await settle(tester);

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getKeys().where((k) => k.startsWith('notebook_v1'));
    expect(saved, hasLength(1));
    expect(prefs.getString(saved.first), contains('1. Quarter?'));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('daily limit says more messages come tomorrow', (tester) async {
    await open(
      tester,
      bootstrap: {
        'limit': {'code': 'ai_daily_limit', 'retry_after': 7200},
        'usage': {'limit': 20, 'used': 20, 'remaining': 0},
      },
    );
    expect(find.text('You have used your messages for today'), findsOneWidget);
    expect(find.text('0 messages left today'), findsOneWidget);
    await close(tester);
  });

  testWidgets('AI that is turned off cannot be used', (tester) async {
    await open(
      tester,
      bootstrap: {'enabled': false, 'disabled_message': 'Turned off.'},
    );
    expect(find.text('Turned off.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await close(tester);
  });

  testWidgets('AI turned off during a chat closes the input', (tester) async {
    await open(
      tester,
      chat: () async =>
          _json({'code': 'ai_disabled', 'message': 'Turned off.'}, 403),
    );
    await ask(tester, 'hi');
    await settle(tester);
    expect(find.text('Turned off.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await close(tester);
  });

  testWidgets('AI button follows the Super Admin switch', (tester) async {
    var on = false;
    final client = ApiClient(
      tokenStore: _Store(),
      langCode: () => 'en',
      httpClient: MockClient(
        (_) async => _json({
          'data': {'enabled': on},
        }),
      ),
    );
    final auth = _Auth(client);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          Provider(create: (_) => AiApi(client)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ],
        child: const MaterialApp(home: AiAgentOverlay(child: Text('home'))),
      ),
    );
    await settle(tester);
    expect(find.text('AI'), findsNothing);

    on = true;
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);
    expect(find.text('AI'), findsOneWidget);

    on = false;
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);
    expect(find.text('AI'), findsNothing);
    expect(find.text('home'), findsOneWidget);
    await close(tester);
  });

  testWidgets('one person limit is chosen from a bottom sheet', (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 1.875;
    addTearDown(tester.view.reset);
    await open(
      tester,
      at: '/ai-settings',
      users: [
        {
          'user_id': 7,
          'name': 'Asha Juma',
          'user_type': 'parent',
          'group_limit': 20,
          'own_limit': null,
          'used_today': 3,
        },
      ],
    );
    Future<Object?> choose(Future<void> Function() pick) async {
      await tester.tap(find.text('Asha Juma'));
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      await pick();
      await settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      final body = sent
          .lastWhere((r) => r.$1 == '/super-admin/ai-settings/users/7')
          .$2;
      return body['daily_limit'];
    }

    await tester.tap(find.text('Limit for one person'));
    await settle(tester);
    expect(
      await choose(() => tester.tap(find.text('10 messages per day'))),
      10,
    );
    expect(
      await choose(() async {
        await tester.scrollUntilVisible(
          find.text('Other number'),
          80,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.text('Other number'));
        await settle(tester);
        await tester.tap(find.text('Other number'));
        await settle(tester);
        await tester.enterText(find.byType(TextField).last, '45');
        await tester.tap(find.text('Save').last);
        await settle(tester);
        // The shared form asks before it saves.
        await tester.tap(find.text('Save').last);
      }),
      45,
    );
    expect(await choose(() => tester.tap(find.text('Group limit'))), isNull);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('Super Admin saves limits, empty means no limit', (tester) async {
    tester.view.physicalSize = const Size(1080, 5200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await open(
      tester,
      at: '/ai-settings',
      settings: {
        'settings': {
          'enabled': true,
          'records_enabled': true,
          'drafts_enabled': true,
          'suggestions_enabled': true,
          'minute_limit': 20,
          'daily_limits': {'parent': 20, 'teacher': 30, 'other': 15},
          'notice_en': 'Check it.',
          'notice_sw': 'Hakikisha.',
        },
        'status': {'configured': true, 'credits_reset_in': 0},
        'stats': {'messages_today': 4, 'to_check': 2},
      },
    );
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, '30'), '');
    await tester.enterText(find.widgetWithText(TextField, '15'), '0');
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(sent.last.$1, '/ai/status');
    final saved = sent.lastWhere((r) => r.$1 == '/super-admin/ai-settings');
    expect(saved.$2['daily_limits'], {
      'parent': 20,
      'teacher': null,
      'other': 0,
    });
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
