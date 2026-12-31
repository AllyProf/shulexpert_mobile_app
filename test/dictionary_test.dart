import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shule_xpert/features/dictionary/data/dictionary_audio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/auth/data/auth_provider.dart';
import 'package:shule_xpert/features/auth/data/user_role.dart';
import 'package:shule_xpert/features/dictionary/data/dictionary_api.dart';
import 'package:shule_xpert/features/dictionary/presentation/dictionary_screen.dart';

const _entry = {
  'word': 'hello',
  'phonetic': 'həˈləʊ',
  'phonetics': [
    {'text': 'həˈləʊ', 'audio': '//ssl.gstatic.com/hello--_gb_1.mp3'},
  ],
  'origin': 'early 19th century',
  'meanings': [
    {
      'partOfSpeech': 'exclamation',
      'definitions': [
        {
          'definition': 'used as a greeting',
          'example': 'hello there!',
          'synonyms': ['hi'],
          'antonyms': ['goodbye'],
        },
      ],
    },
  ],
};

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  @override
  String get email => 'test@example.com';
  @override
  String get userName => 'Test';
  @override
  UserRole get role => UserRole.parent;
  @override
  String get landingRoute => '/home';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  DictionaryApi apiWith(List<http.Request> requests) => DictionaryApi(
    client: MockClient((request) async {
      requests.add(request);
      if (request.url.host == 'api.datamuse.com') {
        return http.Response(
          jsonEncode([
            {
              'word': 'hello',
              'tags': ['f:100.0'],
            },
            {
              'word': 'help',
              'tags': ['f:200.0'],
            },
          ]),
          200,
        );
      }
      final word = request.url.pathSegments.last;
      if (word == 'unknown') return http.Response('{}', 404);
      if (word == 'offline') return http.Response('', 500);
      return http.Response.bytes(utf8.encode(jsonEncode([_entry])), 200);
    }),
  );

  test('looks up encoded words and parses pronunciations', () async {
    final requests = <http.Request>[];
    final api = apiWith(requests);
    final entries = await api.lookup('  Ice   Cream ');
    expect(
      requests.single.url.toString(),
      'https://api.dictionaryapi.dev/api/v2/entries/en/ice%20cream',
    );
    expect(requests.single.headers.containsKey('authorization'), isFalse);
    final pronunciation = dictionaryPronunciations(entries).single;
    expect(
      pronunciation.audio.toString(),
      'https://ssl.gstatic.com/hello--_gb_1.mp3',
    );
    expect(pronunciation.accent, 'UK');
    await expectLater(
      api.lookup('unknown'),
      throwsA(isA<DictionaryNotFound>()),
    );
    await expectLater(
      api.lookup('offline'),
      throwsA(isA<http.ClientException>()),
    );
  });

  testWidgets('searches, follows synonyms and shows errors', (tester) async {
    SharedPreferences.setMockInitialValues({'lang': 'en'});
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    final requests = <http.Request>[];
    final router = GoRouter(
      initialLocation: '/dictionary',
      routes: [
        GoRoute(
          path: '/dictionary',
          builder: (_, _) => DictionaryScreen(api: apiWith(requests)),
        ),
        GoRoute(path: '/home', builder: (_, _) => const SizedBox()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LocaleProvider>.value(value: locale),
          ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> search(String word) async {
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), word);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField), 'hel');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('help'), findsOneWidget);
    await tester.tap(find.text('hello'));
    await tester.pumpAndSettle();
    expect(requests.last.url.pathSegments.last, 'hello');

    await search('hello');
    await tester.scrollUntilVisible(
      find.text('used as a greeting'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('used as a greeting'), findsOneWidget);
    expect(find.text('"hello there!"'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('hi'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('hi'));
    await tester.pumpAndSettle();
    expect(requests.last.url.pathSegments.last, 'hi');

    await search('unknown');
    expect(find.text('No definitions found for "unknown"'), findsOneWidget);

    await search('offline');
    expect(
      find.text('The dictionary is unavailable right now'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
  });

  test('falls back to Commons audio and then device speech', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('shule_xpert/dictionary_audio');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final audio = DictionaryAudio(
      DictionaryApi(
        client: MockClient((request) async {
          if (request.url.host == 'api.dictionaryapi.dev') {
            return http.Response(
              '<html>Forbidden</html>',
              403,
              headers: {'content-type': 'text/html'},
            );
          }
          if (request.url.host == 'commons.wikimedia.org') {
            return http.Response(
              jsonEncode({
                'query': {
                  'pages': {
                    '123': {
                      'videoinfo': [
                        {
                          'url': 'https://upload.wikimedia.org/hello.ogg',
                          'derivatives': [
                            {
                              'src': 'https://upload.wikimedia.org/hello.mp3',
                              'type': 'audio/mpeg',
                            },
                          ],
                        },
                      ],
                    },
                  },
                },
              }),
              200,
            );
          }
          return http.Response.bytes(
            [1, 2, 3],
            200,
            headers: {'content-type': 'audio/mpeg'},
          );
        }),
      ),
    );

    await audio.pronounce(
      word: 'hello',
      pronunciation: DictionaryPronunciation(
        text: '',
        audio: Uri.parse('https://api.dictionaryapi.dev/hello-uk.mp3'),
        source: Uri.parse(
          'https://commons.wikimedia.org/w/index.php?curid=123',
        ),
      ),
    );
    expect(calls.last.method, 'play');
    expect((calls.last.arguments as Map)['bytes'], [1, 2, 3]);

    await audio.pronounce(word: 'image');
    expect(calls.last.method, 'speak');
    expect((calls.last.arguments as Map)['text'], 'image');
  });
}
