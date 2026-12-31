import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/api/api_client.dart';
import 'package:shule_xpert/core/api/api_exception.dart';
import 'package:shule_xpert/core/api/app_busy.dart';
import 'package:shule_xpert/core/api/session_events.dart';
import 'package:shule_xpert/core/api/token_store.dart';
import 'package:shule_xpert/core/widgets/professional_loading_overlay.dart';
import 'package:shule_xpert/features/auth/data/auth_api.dart';
import 'package:shule_xpert/features/auth/data/auth_provider.dart';

class _Store extends TokenStore {
  String? token;
  _Store([this.token]);
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

ApiClient _client(_Store store, MockClientHandler handler) => ApiClient(
  tokenStore: store,
  langCode: () => 'en',
  httpClient: MockClient(handler),
);

Future<void> _settle() =>
    Future<void>.delayed(AppBusy.linger + const Duration(milliseconds: 50));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var expired = 0;

  setUp(() {
    expired = 0;
    SharedPreferences.setMockInitialValues({});
    SessionEvents.onUnauthorized = () => expired++;
  });

  test('a late 401 from an earlier session is ignored', () async {
    final store = _Store('old');
    final reply = Completer<http.Response>();
    final client = _client(store, (_) => reply.future);
    final pending = client.get('/parent/results/hub');
    await pumpEventQueue();
    store.token = 'new';
    reply.complete(_json({'message': 'no'}, 401));
    await expectLater(pending, throwsA(isA<ApiException>()));
    expect(expired, 0);
  });

  test('a 401 without a token is ignored', () async {
    final client = _client(_Store(), (_) async => _json({}, 401));
    await expectLater(client.get('/x'), throwsA(isA<ApiException>()));
    expect(expired, 0);
  });

  test('a 401 for the current token ends the session', () async {
    final client = _client(_Store('t'), (_) async => _json({}, 401));
    await expectLater(client.get('/x'), throwsA(isA<ApiException>()));
    expect(expired, 1);
  });

  group('auth', () {
    late _Store store;
    late List<String> calls;
    var rejectProfile = false;
    var logins = 0;
    Completer<void>? hold;

    AuthProvider build() {
      store = _Store();
      calls = [];
      logins = 0;
      hold = null;
      rejectProfile = false;
      final client = _client(store, (req) async {
        final path = req.url.path.replaceFirst('/api/v1', '');
        calls.add(path);
        await hold?.future;
        if (path == '/auth/login') {
          return _json({
            'data': {
              'token': 't${++logins}',
              'user': {'user_type': 'parent', 'name': 'p'},
            },
          });
        }
        if (rejectProfile) return _json({'message': 'no'}, 401);
        return _json({'data': <String, dynamic>{}});
      });
      return AuthProvider(tokenStore: store, authApi: AuthApi(client));
    }

    test('repeated logout sends one request and blocks the screen', () async {
      final auth = build();
      // The local notifications plugin is unavailable in unit tests.
      final signedIn = Completer<bool>();
      runZonedGuarded(
        () => auth.login('u', 'p', 'd').then(signedIn.complete),
        (_, _) {},
      );
      expect(await signedIn.future, isTrue);
      await _settle();
      expect(AppBusy.active.value, isFalse);

      hold = Completer();
      final a = auth.logout();
      final b = auth.logout();
      expect(AppBusy.active.value, isTrue);
      hold!.complete();
      await Future.wait([a, b]);
      expect(calls.where((c) => c == '/auth/logout'), hasLength(1));
      expect(auth.isAuthenticated, isFalse);
      await _settle();
      expect(AppBusy.active.value, isFalse);
    });

    test('login fails cleanly if the new token is rejected', () async {
      final auth = build();
      rejectProfile = true;
      expect(await auth.login('u', 'p', 'd'), isFalse);
      expect(auth.isAuthenticated, isFalse);
      expect(auth.isLoading, isFalse);
      expect(store.token, isNull);
    });
  });

  test('only user actions block the screen', () {
    expect(AppBusy.blocksFor('/teacher/results/save'), isTrue);
    expect(AppBusy.blocksFor('/device-token'), isFalse);
    expect(AppBusy.blocksFor('/transport/tracking/location'), isFalse);
    expect(AppBusy.blocksFor('/parent/notifications/read'), isFalse);
    expect(AppBusy.blocksFor('/board/messages/mark-read'), isFalse);
    expect(AppBusy.blocksFor('/auth/forgot-password/check-answer'), isFalse);
  });

  test('silent work does not block the screen', () async {
    var seen = true;
    final client = _client(_Store('t'), (_) async {
      seen = AppBusy.active.value;
      return _json({});
    });
    await _settle();
    await AppBusy.silent(() => client.post('/teacher/x'));
    expect(seen, isFalse);
    await client.post('/teacher/x');
    expect(seen, isTrue);
    await _settle();
  });

  testWidgets('overlay blocks taps until the action ends', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => AppBusyOverlay(child: child!),
        home: Scaffold(
          body: Center(
            child: TextButton(onPressed: () => taps++, child: const Text('Go')),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final done = Completer<void>();
    unawaited(AppBusy.run(() => done.future));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Go'), warnIfMissed: false);
    expect(taps, 0);

    done.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });
}
