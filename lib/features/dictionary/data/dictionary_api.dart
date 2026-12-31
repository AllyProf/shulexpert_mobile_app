import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class DictionaryNotFound implements Exception {
  const DictionaryNotFound();
}

class DictionaryApi {
  final http.Client? client;
  const DictionaryApi({this.client});

  static String normalize(String input) =>
      input.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// Public dictionary requests never carry the signed-in user's credentials.
  Future<List<Map<String, dynamic>>> lookup(String word) async {
    final uri = Uri.https(
      'api.dictionaryapi.dev',
      '/api/v2/entries/en/${normalize(word)}',
    );
    final response = await (client?.get(uri) ?? http.get(uri)).timeout(
      const Duration(seconds: 20),
    );
    if (response.statusCode == 404) throw const DictionaryNotFound();
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Dictionary returned ${response.statusCode}',
        uri,
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) {
      throw const FormatException('Unexpected dictionary response');
    }
    final entries = dictMaps(data);
    if (entries.isEmpty) throw const DictionaryNotFound();
    return entries;
  }

  Future<dynamic> _getJson(Uri uri) async {
    const headers = {'User-Agent': 'ShuleXpert/1.0 (school dictionary)'};
    final response =
        await (client?.get(uri, headers: headers) ??
                http.get(uri, headers: headers))
            .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw http.ClientException('Returned ${response.statusCode}', uri);
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// Prefix suggestions, ranked by how common the English word is.
  Future<List<String>> suggest(
    String input, {
    bool swahili = false,
    String? language,
  }) async {
    final query = normalize(input);
    if (query.isEmpty) return [];

    final code = language ?? (swahili ? 'sw' : 'en');
    if (code == 'en') {
      try {
        final data = await _getJson(
          Uri.https('api.datamuse.com', '/words', {
            'sp': '${query.replaceAll(RegExp(r'[*?]'), '')}*',
            'md': 'f',
            'max': '40',
          }),
        );
        final ranked = <(String, double)>[];
        for (final row in dictMaps(data)) {
          final word = dictText(row['word']);
          if (word.isEmpty || !word.toLowerCase().startsWith(query)) continue;
          var frequency = 0.0;
          for (final tag in dictStrings(row['tags'])) {
            if (tag.startsWith('f:')) {
              frequency = double.tryParse(tag.substring(2)) ?? 0;
            }
          }
          ranked.add((word, frequency));
        }
        ranked.sort((a, b) {
          if (a.$1.toLowerCase() == query) return -1;
          if (b.$1.toLowerCase() == query) return 1;
          return b.$2.compareTo(a.$2);
        });
        final words = <String>{
          for (final item in ranked)
            if (item.$2 > 0 || ranked.length <= 8) item.$1,
        }.take(10).toList();
        if (words.isNotEmpty) return words;
      } catch (_) {
        // Wiktionary is the fallback when Datamuse is unavailable.
      }
    }

    final data = await _getJson(
      Uri.https('$code.wiktionary.org', '/w/api.php', {
        'action': 'opensearch',
        'search': query,
        'limit': '10',
        'format': 'json',
        'origin': '*',
      }),
    );
    if (data is List && data.length > 1) return dictStrings(data[1]);
    return [];
  }

  /// Resolves the original Wikimedia Commons recording when the dictionary's
  /// own audio file is unavailable.
  Future<Uri?> commonsAudio(Uri source) async {
    if (source.host != 'commons.wikimedia.org') return null;
    final id = source.queryParameters['curid'];
    if (id == null || int.tryParse(id) == null) return null;
    final data = await _getJson(
      Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'pageids': id,
        'prop': 'videoinfo',
        'viprop': 'url|derivatives',
        'format': 'json',
      }),
    );
    if (data is! Map || data['query'] is! Map) return null;
    final pages = (data['query'] as Map)['pages'];
    if (pages is! Map) return null;
    for (final page in pages.values) {
      if (page is! Map) continue;
      for (final info in dictMaps(page['videoinfo'])) {
        for (final derivative in dictMaps(info['derivatives'])) {
          if (derivative['type'] == 'audio/mpeg') {
            final uri = dictUri(derivative['src']);
            if (uri != null) return uri;
          }
        }
        final original = dictUri(info['url']);
        if (original != null) return original;
      }
    }
    return null;
  }

  Future<Uint8List> downloadAudio(Uri uri) async {
    const headers = {'User-Agent': 'ShuleXpert/1.0 (school dictionary)'};
    final response =
        await (client?.get(uri, headers: headers) ??
                http.get(uri, headers: headers))
            .timeout(const Duration(seconds: 8));
    final type = response.headers['content-type'] ?? '';
    if (response.statusCode != 200 ||
        response.bodyBytes.isEmpty ||
        type.contains('text/html')) {
      throw http.ClientException('Audio returned ${response.statusCode}', uri);
    }
    return response.bodyBytes;
  }
}

String dictText(Object? value) => value is String ? value.trim() : '';

List<Map<String, dynamic>> dictMaps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : <Map<String, dynamic>>[];

List<String> dictStrings(Object? value) => value is List
    ? [
        for (final item in value)
          if (dictText(item).isNotEmpty) dictText(item),
      ]
    : <String>[];

Uri? dictUri(Object? value) {
  var text = dictText(value);
  if (text.isEmpty) return null;
  if (text.startsWith('//')) text = 'https:$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  return uri;
}

class DictionaryPronunciation {
  final String text;
  final Uri? audio;
  final String accent;
  final Uri? source;
  const DictionaryPronunciation({
    required this.text,
    this.audio,
    this.accent = '',
    this.source,
  });
}

List<DictionaryPronunciation> dictionaryPronunciations(
  List<Map<String, dynamic>> entries,
) {
  final result = <DictionaryPronunciation>[];
  final seen = <String>{};

  void add(String text, Uri? audio, [Uri? source]) {
    if (text.isEmpty && audio == null) return;
    final key = audio?.toString() ?? 'text:$text';
    if (!seen.add(key)) return;
    final match = RegExp(
      r'[-_](uk|gb|us|au|ca)(?:_\d+)?\.mp3',
      caseSensitive: false,
    ).firstMatch(audio?.path ?? '');
    var accent = match?.group(1)?.toUpperCase() ?? '';
    if (accent == 'GB') accent = 'UK';
    result.add(
      DictionaryPronunciation(
        text: text,
        audio: audio,
        accent: accent,
        source: source,
      ),
    );
  }

  for (final entry in entries) {
    for (final p in dictMaps(entry['phonetics'])) {
      add(dictText(p['text']), dictUri(p['audio']), dictUri(p['sourceUrl']));
    }
    final phonetic = dictText(entry['phonetic']);
    if (phonetic.isNotEmpty && !result.any((p) => p.text == phonetic)) {
      add(phonetic, null);
    }
  }
  return result;
}
