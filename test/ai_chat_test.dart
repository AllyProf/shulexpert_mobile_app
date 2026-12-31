import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/api/api_client.dart';
import 'package:shule_xpert/core/api/token_store.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/ai/data/ai_api.dart';
import 'package:shule_xpert/features/ai/presentation/ai_chat_screen.dart';
import 'package:shule_xpert/features/ai/presentation/ai_markdown.dart';
import 'package:shule_xpert/features/auth/data/auth_api.dart';
import 'package:shule_xpert/features/auth/data/auth_provider.dart';

class _Store extends TokenStore {
  @override
  Future<String?> read() async => 't';
  @override
  Future<void> write(String value) async {}
  @override
  Future<void> clear() async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(
    WidgetTester tester, {
    Map<String, dynamic>? limit,
    http.Response Function()? chat,
  }) async {
    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    final client = ApiClient(
      tokenStore: _Store(),
      langCode: () => 'en',
      httpClient: MockClient((req) async {
        if (req.url.path.endsWith('/ai/bootstrap')) {
          return json({
            'data': {
              'welcome': 'Hello!',
              'conversations': <Object>[],
              'limit': limit,
            },
          });
        }
        if (req.url.path.endsWith('/ai/chat')) return chat!();
        return json({'data': <Object>[]});
      }),
    );
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: locale),
          Provider(create: (_) => AiApi(client)),
          ChangeNotifierProvider(
            create: (_) =>
                AuthProvider(tokenStore: _Store(), authApi: AuthApi(client)),
          ),
        ],
        child: const MaterialApp(home: AiChatScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  bool sendEnabled(WidgetTester tester) =>
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.send_rounded),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed !=
      null;

  String shown(WidgetTester tester) => tester
      .widgetList<RichText>(find.byType(RichText))
      .map((r) => r.text.toPlainText())
      .join('\n');

  test('half-written bold never shows stars', () {
    expect(closeOpenMarks('Open the **Results'), 'Open the **Results**');
    expect(closeOpenMarks('Open the **'), 'Open the ');
    expect(closeOpenMarks('**Results** tab'), '**Results** tab');
    expect(aiPlainText('Go to **Results**'), 'Go to Results');
    expect(aiPlainText('2*3*4 = 24'), '2*3*4 = 24');
  });

  testWidgets('reply is written out without stars', (tester) async {
    await open(
      tester,
      chat: () => http.Response(
        jsonEncode({
          'data': {
            'conversation_id': 1,
            'assistant_message': {
              'role': 'assistant',
              'content':
                  'Open the **Results** screen:\n\n* First **step**\n* Second',
            },
          },
        }),
        200,
      ),
    );
    await tester.enterText(find.byType(TextField), 'results?');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(shown(tester), isNot(contains('*')));
    }
    expect(shown(tester), contains('Open the Results screen:'));
    expect(shown(tester), contains('First step'));
    expect(find.text('Copy'), findsOneWidget);
    await close(tester);
  });

  testWidgets('used-up credits stop sending until the reset', (tester) async {
    await open(
      tester,
      chat: () => http.Response(
        jsonEncode({
          'success': false,
          'message': 'used up',
          'code': 'ai_quota_reached',
          'retry_after': 7200,
        }),
        429,
      ),
    );
    await tester.enterText(find.byType(TextField), 'what is biology');
    await tester.pump();
    expect(sendEnabled(tester), isTrue);
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('AI credits are used up for now'), findsOneWidget);
    expect(sendEnabled(tester), isFalse);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isFalse);
    // The unanswered question is kept for later.
    expect(field.controller!.text, 'what is biology');
    await close(tester);
  });

  testWidgets('an active limit is shown as soon as the chat opens', (
    tester,
  ) async {
    await open(tester, limit: {'code': 'ai_user_limit', 'retry_after': 40});
    expect(find.text('Let’s take a short break'), findsOneWidget);
    expect(sendEnabled(tester), isFalse);
    await close(tester);
  });

  testWidgets('emoji button adds an emoji to the message', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
    await tester.pump();
    await tester.tap(find.text('😀'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '😀',
    );
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
