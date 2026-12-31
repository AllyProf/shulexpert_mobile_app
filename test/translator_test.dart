import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/dictionary/data/dictionary_api.dart';
import 'package:shule_xpert/features/dictionary/data/dictionary_audio.dart';
import 'package:shule_xpert/features/dictionary/data/dictionary_language_flags.dart';
import 'package:shule_xpert/features/dictionary/data/dictionary_translator.dart';
import 'package:shule_xpert/features/dictionary/presentation/dictionary_translation.dart';

class _Api extends DictionaryApi {
  @override
  Future<List<String>> suggest(
    String input, {
    bool swahili = false,
    String? language,
  }) async => ['school', 'science'];
}

class _Translator extends DictionaryTranslator {
  @override
  bool get supported => true;
  @override
  Future<bool> modelsReady(
    TranslateLanguage source,
    TranslateLanguage target,
  ) async => true;
  @override
  Future<String> translate(
    String text, {
    required TranslateLanguage source,
    required TranslateLanguage target,
  }) async => 'translated $text';
}

void main() {
  test('every language has a flag', () {
    for (final language in TranslateLanguage.values) {
      expect(translationFlag(language), isNotEmpty);
      expect(translationCountry(language), isNotEmpty);
    }
  });

  testWidgets('selects language from bottom sheet and suggests words', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    final api = _Api();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: locale,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DictionaryTranslationPanel(
                translator: _Translator(),
                audio: DictionaryAudio(api),
                api: api,
                standalone: true,
                onOpenEnglish: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Swahili'));
    await tester.pumpAndSettle();
    expect(find.text('Translate to'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'French');
    await tester.pumpAndSettle();
    await tester.tap(find.text('French').last);
    await tester.pumpAndSettle();
    expect(find.text('French'), findsOneWidget);
    expect(find.text('🇫🇷'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'sc');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('school'), findsOneWidget);
    await tester.tap(find.text('school'));
    await tester.pumpAndSettle();
    expect(find.text('translated school'), findsOneWidget);
  });
}
