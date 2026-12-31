import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exception.dart';
import 'app_busy.dart';
import 'session_events.dart';
import 'token_store.dart';

typedef LangCodeGetter = String Function();

class ApiClient {
  final TokenStore tokenStore;
  final LangCodeGetter langCode;
  final http.Client _http;

  ApiClient({
    required this.tokenStore,
    required this.langCode,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client() {
    errorLangResolver = langCode;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return Uri.parse('${ApiConfig.baseUrl}$normalized')
        .replace(queryParameters: query?.isEmpty ?? true ? null : query);
  }

  Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Accept-Language': langCode(),
      'Content-Type': 'application/json',
    };
    if (auth) {
      final token = await tokenStore.read();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  /// Turns transport-level failures into plain, user-friendly [ApiException]s.
  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(friendlyError(e));
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
    bool auth = true,
  }) {
    return _guard(() async {
      final headers = await _headers(auth: auth);
      final res = await _http
          .get(_uri(path, query), headers: headers)
          .timeout(ApiConfig.timeout);
      return _handle(res, headers, path);
    });
  }

  /// Authenticated binary download (documents, files).
  Future<http.Response> getBytes(String absoluteUrl, {Duration? timeout}) {
    return _guardAction(absoluteUrl, () async {
      final headers = await _headers();
      headers['Accept'] = '*/*';
      headers.remove('Content-Type');
      final res = await _http
          .get(Uri.parse(absoluteUrl), headers: headers)
          .timeout(timeout ?? ApiConfig.timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        var msg = '';
        try {
          final decoded = jsonDecode(utf8.decode(res.bodyBytes));
          if (decoded is Map) {
            msg = '${decoded['message'] ?? decoded['error'] ?? ''}'.trim();
          }
        } catch (_) {}
        throw ApiException(
          msg.isNotEmpty
              ? msg
              : friendlyError(ApiException('', statusCode: res.statusCode)),
          statusCode: res.statusCode,
        );
      }
      return res;
    });
  }

  /// Authenticated binary download via POST (e.g. bulk PDF).
  Future<http.Response> postBytes(String path, {Map<String, dynamic>? body}) {
    return _guardAction(path, () async {
      final headers = await _headers();
      headers['Accept'] = '*/*';
      final res = await _http
          .post(
            _uri(path),
            headers: headers,
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(ApiConfig.timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException(
          friendlyError(ApiException('', statusCode: res.statusCode)),
          statusCode: res.statusCode,
        );
      }
      return res;
    });
  }

  /// Completing [abort] cancels the request while it is still running.
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    Duration? timeout,
    Future<void>? abort,
  }) {
    return _guardAction(path, () async {
      final headers = await _headers(auth: auth);
      final json = body == null ? null : jsonEncode(body);
      Future<http.Response> send() async {
        if (abort == null) {
          return _http.post(_uri(path), headers: headers, body: json);
        }
        final req = http.AbortableRequest(
          'POST',
          _uri(path),
          abortTrigger: abort,
        )..headers.addAll(headers);
        if (json != null) req.body = json;
        return http.Response.fromStream(await _http.send(req));
      }

      final res = await send().timeout(timeout ?? ApiConfig.timeout);
      return _handle(res, headers, path);
    });
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) {
    return _guardAction(path, () async {
      final headers = await _headers(auth: auth);
      final res = await _http
          .put(
            _uri(path),
            headers: headers,
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(ApiConfig.timeout);
      return _handle(res, headers, path);
    });
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _guardAction(path, () async {
      final headers = await _headers();
      final res = await _http
          .delete(
            _uri(path),
            headers: headers,
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(ApiConfig.timeout);
      return _handle(res, headers, path);
    });
  }

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required Map<String, String> fields,
    List<http.MultipartFile> files = const [],
  }) {
    return _guardAction(path, () async {
      final req = http.MultipartRequest('POST', _uri(path));
      final headers = await _headers(auth: true);
      headers.remove('Content-Type');
      req.headers.addAll(headers);
      req.fields.addAll(fields);
      req.files.addAll(files);
      final streamed = await req.send().timeout(ApiConfig.timeout);
      final res = await http.Response.fromStream(
        streamed,
      ).timeout(ApiConfig.timeout);
      return _handle(res, headers, path);
    });
  }

  /// Like [_guard], but blocks the screen while a user action is in flight.
  Future<T> _guardAction<T>(String path, Future<T> Function() run) =>
      AppBusy.forRequest(path, () => _guard(run));

  /// Session errors only count when the request carried the token that is
  /// still in use. A late reply from an earlier session is ignored.
  Future<Map<String, dynamic>> _handle(
    http.Response res,
    Map<String, String> headers,
    String path,
  ) async {
    var current = false;
    final sent = headers['Authorization'];
    if (sent != null && res.statusCode == 401) {
      final token = await tokenStore.read();
      current = token != null && sent == 'Bearer $token';
    }
    return _decode(res, auth: current, path: path);
  }

  Map<String, dynamic> _decode(
    http.Response res, {
    bool auth = true,
    String path = '',
  }) {
    Map<String, dynamic> json;
    try {
      final raw = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
      if (raw is Map<String, dynamic>) {
        json = raw;
      } else {
        json = {'success': false, 'message': '', 'data': raw};
      }
    } catch (_) {
      throw ApiException(
        friendlyError(ApiException('', statusCode: res.statusCode)),
        statusCode: res.statusCode,
      );
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return json;
    }

    var message = (json['message'] as String?)?.trim() ?? '';
    if (message.isEmpty) {
      message = (json['error'] as String?)?.trim() ?? '';
    }
    // Prefer the first field-level validation message: it says what to fix.
    final errs = json['errors'];
    if (errs is Map && errs.isNotEmpty) {
      final first = errs.values.first;
      final text = first is List && first.isNotEmpty
          ? '${first.first}'
          : '$first';
      if (text.trim().isNotEmpty) message = text.trim();
    }
    final code =
        json['code']?.toString() ?? json['error_code']?.toString();
    if (code == 'password_change_required') {
      SessionEvents.onPasswordChangeRequired?.call();
    } else if (res.statusCode == 401 &&
        auth &&
        !path.contains('/auth/password') &&
        !path.contains('/auth/logout')) {
      SessionEvents.onUnauthorized?.call();
    }
    final retryRaw = json['retry_after'];
    final retryAfter = retryRaw is int
        ? retryRaw
        : int.tryParse('${retryRaw ?? ''}');
    Map<String, dynamic>? errorBag;
    if (json['errors'] is Map<String, dynamic>) {
      errorBag = Map<String, dynamic>.from(
        json['errors'] as Map<String, dynamic>,
      );
    }
    final hint = (json['hint'] as String?)?.trim();
    if (hint != null && hint.isNotEmpty) {
      errorBag = {...?errorBag, 'hint': hint};
    }
    if (json['restart'] == true) {
      errorBag = {...?errorBag, 'restart': true};
    }
    final attemptsLeft = json['attempts_left'];
    if (attemptsLeft != null) {
      errorBag = {...?errorBag, 'attempts_left': attemptsLeft};
    }
    final exception = ApiException(
      message,
      code: code,
      statusCode: res.statusCode,
      retryAfter: retryAfter,
      errors: errorBag,
    );
    throw ApiException(
      friendlyError(exception),
      statusCode: res.statusCode,
      code: exception.code,
      errors: exception.errors,
      retryAfter: exception.retryAfter,
    );
  }
}
