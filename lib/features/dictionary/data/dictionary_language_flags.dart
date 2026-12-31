import 'dictionary_translator.dart';

const _countries = <TranslateLanguage, (String, String)>{
  TranslateLanguage.afrikaans: ('ZA', 'South Africa'),
  TranslateLanguage.albanian: ('AL', 'Albania'),
  TranslateLanguage.arabic: ('SA', 'Saudi Arabia'),
  TranslateLanguage.belarusian: ('BY', 'Belarus'),
  TranslateLanguage.bengali: ('BD', 'Bangladesh'),
  TranslateLanguage.bulgarian: ('BG', 'Bulgaria'),
  TranslateLanguage.catalan: ('ES', 'Spain'),
  TranslateLanguage.chinese: ('CN', 'China'),
  TranslateLanguage.croatian: ('HR', 'Croatia'),
  TranslateLanguage.czech: ('CZ', 'Czechia'),
  TranslateLanguage.danish: ('DK', 'Denmark'),
  TranslateLanguage.dutch: ('NL', 'Netherlands'),
  TranslateLanguage.english: ('GB', 'United Kingdom'),
  TranslateLanguage.esperanto: ('', 'International'),
  TranslateLanguage.estonian: ('EE', 'Estonia'),
  TranslateLanguage.finnish: ('FI', 'Finland'),
  TranslateLanguage.french: ('FR', 'France'),
  TranslateLanguage.galician: ('ES', 'Spain'),
  TranslateLanguage.georgian: ('GE', 'Georgia'),
  TranslateLanguage.german: ('DE', 'Germany'),
  TranslateLanguage.greek: ('GR', 'Greece'),
  TranslateLanguage.gujarati: ('IN', 'India'),
  TranslateLanguage.haitian: ('HT', 'Haiti'),
  TranslateLanguage.hebrew: ('IL', 'Israel'),
  TranslateLanguage.hindi: ('IN', 'India'),
  TranslateLanguage.hungarian: ('HU', 'Hungary'),
  TranslateLanguage.icelandic: ('IS', 'Iceland'),
  TranslateLanguage.indonesian: ('ID', 'Indonesia'),
  TranslateLanguage.irish: ('IE', 'Ireland'),
  TranslateLanguage.italian: ('IT', 'Italy'),
  TranslateLanguage.japanese: ('JP', 'Japan'),
  TranslateLanguage.kannada: ('IN', 'India'),
  TranslateLanguage.korean: ('KR', 'South Korea'),
  TranslateLanguage.latvian: ('LV', 'Latvia'),
  TranslateLanguage.lithuanian: ('LT', 'Lithuania'),
  TranslateLanguage.macedonian: ('MK', 'North Macedonia'),
  TranslateLanguage.malay: ('MY', 'Malaysia'),
  TranslateLanguage.maltese: ('MT', 'Malta'),
  TranslateLanguage.marathi: ('IN', 'India'),
  TranslateLanguage.norwegian: ('NO', 'Norway'),
  TranslateLanguage.persian: ('IR', 'Iran'),
  TranslateLanguage.polish: ('PL', 'Poland'),
  TranslateLanguage.portuguese: ('PT', 'Portugal'),
  TranslateLanguage.romanian: ('RO', 'Romania'),
  TranslateLanguage.russian: ('RU', 'Russia'),
  TranslateLanguage.slovak: ('SK', 'Slovakia'),
  TranslateLanguage.slovenian: ('SI', 'Slovenia'),
  TranslateLanguage.spanish: ('ES', 'Spain'),
  TranslateLanguage.swahili: ('TZ', 'Tanzania'),
  TranslateLanguage.swedish: ('SE', 'Sweden'),
  TranslateLanguage.tagalog: ('PH', 'Philippines'),
  TranslateLanguage.tamil: ('LK', 'Sri Lanka'),
  TranslateLanguage.telugu: ('IN', 'India'),
  TranslateLanguage.thai: ('TH', 'Thailand'),
  TranslateLanguage.turkish: ('TR', 'Türkiye'),
  TranslateLanguage.ukrainian: ('UA', 'Ukraine'),
  TranslateLanguage.urdu: ('PK', 'Pakistan'),
  TranslateLanguage.vietnamese: ('VN', 'Vietnam'),
  TranslateLanguage.welsh: ('GB', 'United Kingdom'),
};

String translationCountry(TranslateLanguage language) =>
    _countries[language]?.$2 ?? '';

String translationFlag(TranslateLanguage language) {
  if (language == TranslateLanguage.welsh) return '🏴󠁧󠁢󠁷󠁬󠁳󠁿';
  final code = _countries[language]?.$1 ?? '';
  if (code.length != 2) return '🌐';
  return String.fromCharCodes(code.codeUnits.map((c) => 0x1F1E6 + c - 0x41));
}
