import 'dart:async';

import 'package:flutter/foundation.dart';

/// Tracks user-initiated work that should block the screen with a spinner.
class AppBusy {
  AppBusy._();

  static final ValueNotifier<bool> active = ValueNotifier(false);
  static int _count = 0;
  static Timer? _release;
  static final _silentKey = Object();

  /// Keeps the overlay up briefly so back-to-back requests don't flicker.
  static const linger = Duration(milliseconds: 120);

  /// Writes the app makes on its own, or that already own their loader.
  static final _quietPath = RegExp(
    r'^/device-token'
    r'|^/ai/'
    r'|^/auth/(login|logout)$'
    r'|/check-answer$'
    r'|/tracking/location$'
    r'|/system-attendance/sync$'
    r'|/(mark-)?read(-all)?$',
  );

  static bool blocksFor(String path) =>
      Zone.current[_silentKey] != true &&
      !_quietPath.hasMatch(path.startsWith('/') ? path : '/$path');

  /// Runs [task] without ever showing the overlay (background sync).
  static Future<T> silent<T>(Future<T> Function() task) =>
      runZoned(task, zoneValues: {_silentKey: true});

  /// Shows the overlay until [task] finishes.
  static Future<T> run<T>(Future<T> Function() task) async {
    _release?.cancel();
    _count++;
    active.value = true;
    try {
      return await task();
    } finally {
      _count--;
      if (_count == 0) {
        _release = Timer(linger, () {
          if (_count == 0) active.value = false;
        });
      }
    }
  }

  static Future<T> forRequest<T>(String path, Future<T> Function() task) =>
      blocksFor(path) ? run(task) : task();
}
