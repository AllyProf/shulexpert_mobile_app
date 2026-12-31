import 'package:flutter/foundation.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

export 'package:google_mlkit_translation/google_mlkit_translation.dart'
    show TranslateLanguage, BCP47Code;

class DictionaryTranslator {
  final _cache = <String, String>{};
  final _translators = <String, OnDeviceTranslator>{};

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<bool> modelsReady(
    TranslateLanguage source,
    TranslateLanguage target,
  ) async {
    if (source == target) return true;
    final manager = OnDeviceTranslatorModelManager();
    for (final language in {source, target}) {
      if (!await manager.isModelDownloaded(language.bcpCode)) return false;
    }
    return true;
  }

  Future<String> translate(
    String text, {
    required TranslateLanguage source,
    required TranslateLanguage target,
  }) async {
    final input = text.trim();
    if (input.isEmpty || source == target) return input;
    if (!supported) {
      throw UnsupportedError('Translation is available on Android and iOS');
    }
    final pair = '${source.bcpCode}-${target.bcpCode}';
    final key = '$pair:$input';
    final cached = _cache[key];
    if (cached != null) return cached;

    final manager = OnDeviceTranslatorModelManager();
    for (final language in {source, target}) {
      if (!await manager.isModelDownloaded(language.bcpCode)) {
        final ok = await manager.downloadModel(
          language.bcpCode,
          isWifiRequired: false,
        );
        if (!ok) throw StateError('Unable to download language model');
      }
    }
    final translator = _translators.putIfAbsent(
      pair,
      () => OnDeviceTranslator(sourceLanguage: source, targetLanguage: target),
    );
    final result = await translator.translateText(input);
    _cache[key] = result;
    return result;
  }

  void dispose() {
    for (final translator in _translators.values) {
      translator.close().catchError((Object _) {});
    }
    _translators.clear();
  }
}

String translationLanguageName(TranslateLanguage language) {
  final name = language.name;
  return '${name[0].toUpperCase()}${name.substring(1)}';
}
