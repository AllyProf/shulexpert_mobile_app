import 'dart:async';
import 'dart:io';

/// Resolves the current UI language code ('sw' / 'en') for error text.
/// Set once from [ApiClient].
String Function() errorLangResolver = () => 'en';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? errors;

  /// Machine-readable reason from the server, e.g. password_change_required.
  final String? code;

  /// Seconds until retry is allowed (e.g. forgot-password 429).
  final int? retryAfter;

  const ApiException(
    this.message, {
    this.statusCode,
    this.errors,
    this.code,
    this.retryAfter,
  });

  @override
  String toString() => message;
}

bool get _sw => errorLangResolver() == 'sw';

String _t(String sw, String en) => _sw ? sw : en;

/// User-facing text for any error — never exposes exception class names,
/// URLs, ports or status codes.
String friendlyError(Object? error) {
  if (error is ApiException) {
    final code = error.statusCode;
    final msg = error.message.trim();
    if (code != null && code >= 500) {
      return _t(
        'Seva ina tatizo kwa sasa. Tafadhali jaribu tena baadaye.',
        'The server is having trouble. Please try again later.',
      );
    }
    if (code == 404) {
      return _t(
        'Taarifa hazikupatikana.',
        'We could not find what you were looking for.',
      );
    }
    if (code == 401) {
      if (msg.isNotEmpty && !_looksTechnical(msg)) return msg;
      return _t(
        'Kikao chako kimeisha. Tafadhali ingia tena.',
        'Your session has expired. Please sign in again.',
      );
    }
    if (msg.isEmpty || _looksTechnical(msg)) {
      return _t(
        'Kuna tatizo. Tafadhali jaribu tena.',
        'Something went wrong. Please try again.',
      );
    }
    return msg;
  }
  if (isNetworkError(error)) {
    return _t(
      'Imeshindwa kuunganisha. Angalia mtandao wako kisha jaribu tena.',
      'Can’t connect right now. Check your internet connection and try again.',
    );
  }
  return _t(
    'Kuna tatizo. Tafadhali jaribu tena.',
    'Something went wrong. Please try again.',
  );
}

/// True when [error] is a connectivity / transport failure (safe to queue offline).
bool isNetworkError(Object? error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is HandshakeException ||
      error is HttpException) {
    return true;
  }
  // ApiClient wraps transport failures as [ApiException] without a status code.
  if (error is ApiException) {
    if (error.statusCode != null) return false;
    final m = error.message.toLowerCase();
    return m.contains('connect') ||
        m.contains('internet') ||
        m.contains('intaneti') ||
        m.contains('mtandao') ||
        m.contains('kuunganisha') ||
        m.contains('offline') ||
        m.contains('timeout');
  }
  final lower = '$error'.toLowerCase();
  return lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('connection') ||
      lower.contains('timeout') ||
      lower.contains('no route to host') ||
      lower.contains('failed host lookup');
}

bool _looksTechnical(String m) {
  final l = m.toLowerCase();
  return l.contains('exception') ||
      l.contains('errno') ||
      l.contains('socket') ||
      l.contains('uri=') ||
      l.contains('http://') ||
      l.contains('https://') ||
      l.contains('request failed (') ||
      l.contains('invalid response') ||
      l.contains('unexpected response') ||
      l.contains('stack') ||
      l.contains('sqlstate');
}
