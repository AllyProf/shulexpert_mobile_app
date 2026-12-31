import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'dictionary_api.dart';

class DictionaryAudio {
  final DictionaryApi api;
  DictionaryAudio(this.api);

  static const _channel = MethodChannel('shule_xpert/dictionary_audio');
  static final _unavailableHosts = <String, DateTime>{};
  final _cache = <String, (Uint8List, String)>{};
  int _generation = 0;

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void stop() {
    _generation++;
    if (supported) {
      unawaited(_channel.invokeMethod<void>('stop').catchError((Object _) {}));
    }
  }

  Future<void> _playBytes(Uint8List bytes, String extension) => _channel
      .invokeMethod<void>('play', {'bytes': bytes, 'extension': extension})
      .timeout(const Duration(seconds: 10));

  Future<bool> _tryUrl(Uri uri, int generation) async {
    try {
      var cached = _cache[uri.toString()];
      if (cached == null) {
        final failedAt = _unavailableHosts[uri.host];
        if (failedAt != null &&
            DateTime.now().difference(failedAt) < const Duration(minutes: 10)) {
          return false;
        }
        final bytes = await api.downloadAudio(uri);
        final path = uri.path.toLowerCase();
        cached = (bytes, path.endsWith('.ogg') ? 'ogg' : 'mp3');
        if (_cache.length >= 20) _cache.remove(_cache.keys.first);
        _cache[uri.toString()] = cached;
      }
      if (generation != _generation) return true;
      await _playBytes(cached.$1, cached.$2);
      return true;
    } catch (_) {
      if (uri.host == 'api.dictionaryapi.dev') {
        _unavailableHosts[uri.host] = DateTime.now();
      }
      return false;
    }
  }

  Future<void> pronounce({
    required String word,
    DictionaryPronunciation? pronunciation,
  }) async {
    stop();
    final generation = _generation;
    if (!supported) throw UnsupportedError('Audio is unavailable');

    final audio = pronunciation?.audio;
    if (audio != null && await _tryUrl(audio, generation)) return;
    if (generation != _generation) return;

    final source = pronunciation?.source;
    if (source != null) {
      try {
        final commons = await api.commonsAudio(source);
        if (generation != _generation) return;
        if (commons != null && await _tryUrl(commons, generation)) return;
      } catch (_) {}
    }
    if (generation != _generation) return;

    final accent = pronunciation?.accent ?? '';
    final language = switch (accent) {
      'UK' => 'en-GB',
      'AU' => 'en-AU',
      'CA' => 'en-CA',
      _ => 'en-US',
    };
    await _speak(word, language);
  }

  Future<void> speak(String text, String language) {
    stop();
    return _speak(text, language);
  }

  Future<void> _speak(String text, String language) => _channel
      .invokeMethod<void>('speak', {'text': text, 'language': language})
      .timeout(const Duration(seconds: 10));
}
