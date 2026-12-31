import 'dart:async';

import 'package:flutter/services.dart';

class ExplorerNarration {
  static const _channel = MethodChannel('shule_xpert/dictionary_audio');

  static void speak(String text) {
    unawaited(_send('speak', {'text': text, 'language': 'en'}));
  }

  static void stop() {
    unawaited(_send('stop', null));
  }

  static Future<void> _send(String method, Object? args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {
      // Narration is optional when the device has no speech engine.
    }
  }
}
