import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../data/dictionary_api.dart';
import '../data/dictionary_audio.dart';
import '../data/dictionary_translator.dart';
import 'dictionary_translation.dart';

class DictionaryScreen extends StatefulWidget {
  final DictionaryApi api;
  final DictionaryTranslator? translator;
  const DictionaryScreen({
    super.key,
    this.api = const DictionaryApi(),
    this.translator,
  });

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

enum _LookupError { none, notFound, failed }

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _cache = <String, List<Map<String, dynamic>>>{};
  final _suggestionCache = <String, List<String>>{};
  late final DictionaryAudio _audio;
  late final DictionaryTranslator _translator;

  bool _loading = false;
  bool _showSuggestions = false;
  bool _suggestionsLoading = false;
  bool _translating = false;
  String _translationInput = '';
  _LookupError _error = _LookupError.none;
  String _word = '';
  String? _partOfSpeech;
  List<Map<String, dynamic>> _entries = [];
  List<String> _recent = [];
  List<String> _saved = [];
  List<String> _suggestions = [];
  final List<String> _trail = [];
  int _request = 0;
  int _suggestionRequest = 0;
  Timer? _debounce;
  bool _audioLoading = false;
  int _audioRequest = 0;
  late final String _historyKey;
  late final String _savedKey;

  @override
  void initState() {
    super.initState();
    _audio = DictionaryAudio(widget.api);
    _translator = widget.translator ?? DictionaryTranslator();
    final auth = context.read<AuthProvider>();
    final user = auth.email.isNotEmpty ? auth.email : auth.userName;
    _historyKey = 'dictionary_recent_${auth.role.name}_$user';
    _savedKey = 'dictionary_saved_${auth.role.name}_$user';
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_historyKey) ?? [];
      final favorites = prefs.getStringList(_savedKey) ?? [];
      if (!mounted) return;
      setState(() {
        _recent = {..._recent, ...saved}.take(12).toList();
        _saved = {..._saved, ...favorites}.toList();
      });
    } catch (_) {}
  }

  Future<void> _saveList(String key, List<String> values) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, values);
    } catch (_) {}
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _audio.stop();
    _translator.dispose();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _stopAudio() {
    _audio.stop();
    _audioRequest++;
    _audioLoading = false;
  }

  void _cancelSuggestions() {
    _debounce?.cancel();
    _suggestionRequest++;
    _showSuggestions = false;
    _suggestionsLoading = false;
    _suggestions = [];
  }

  List<String> _localSuggestions(String query) => {
    for (final word in [..._recent, ..._saved])
      if (word.startsWith(query)) word,
  }.toList();

  void _onChanged(String value) {
    _debounce?.cancel();
    final query = DictionaryApi.normalize(value);
    final request = ++_suggestionRequest;
    if (query.isEmpty) {
      _reset();
      return;
    }
    final cached = _suggestionCache[query];
    setState(() {
      _showSuggestions = true;
      _suggestions = {
        ..._localSuggestions(query),
        ...?cached,
      }.take(10).toList();
      _suggestionsLoading = cached == null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (cached != null) return;

    _debounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final words = await widget.api.suggest(query);
        _suggestionCache[query] = words;
        if (!mounted || request != _suggestionRequest) return;
        setState(() {
          _suggestions = {
            ..._localSuggestions(query),
            ...words,
          }.take(10).toList();
          _suggestionsLoading = false;
        });
      } catch (_) {
        if (!mounted || request != _suggestionRequest) return;
        setState(() => _suggestionsLoading = false);
      }
    });
  }

  void _reset() {
    _stopAudio();
    setState(() {
      _request++;
      _cancelSuggestions();
      _word = '';
      _entries = [];
      _loading = false;
      _error = _LookupError.none;
      _partOfSpeech = null;
      _trail.clear();
      _controller.clear();
    });
  }

  Future<void> _lookup([String? value, bool remember = true]) async {
    final word = DictionaryApi.normalize(value ?? _controller.text);
    if (word.isEmpty) {
      _focus.requestFocus();
      return;
    }
    _focus.unfocus();
    _stopAudio();
    final request = ++_request;
    setState(() {
      if (remember && _word.isNotEmpty && _word != word) {
        _trail.add(_word);
        if (_trail.length > 20) _trail.removeAt(0);
      }
      _cancelSuggestions();
      _translating = false;
      _controller.text = word;
      _controller.selection = TextSelection.collapsed(offset: word.length);
      _word = word;
      _error = _LookupError.none;
      _entries = [];
      _partOfSpeech = null;
      _loading = true;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);

    try {
      final entries = _cache[word] ?? await widget.api.lookup(word);
      if (!mounted || request != _request) return;
      _cache[word] = entries;
      setState(() {
        _entries = entries;
        _loading = false;
        _recent = [word, ..._recent.where((w) => w != word)].take(12).toList();
      });
      unawaited(_saveList(_historyKey, _recent));
    } on DictionaryNotFound {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = _LookupError.notFound;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = _LookupError.failed;
      });
    }
  }

  void _back() {
    if (_translating) {
      _focus.unfocus();
      setState(() {
        _stopAudio();
        _translating = false;
      });
      return;
    }
    if (_showSuggestions) {
      _focus.unfocus();
      if (_word.isEmpty) {
        _reset();
      } else {
        setState(() {
          _cancelSuggestions();
          _controller.text = _word;
        });
      }
      return;
    }
    if (_trail.isNotEmpty) {
      final previous = _trail.removeLast();
      _lookup(previous, false);
      return;
    }
    if (_word.isNotEmpty) {
      _reset();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(context.read<AuthProvider>().landingRoute);
    }
  }

  void _openTranslator([String text = '']) {
    _focus.unfocus();
    setState(() {
      _stopAudio();
      _translationInput = text;
      _translating = true;
    });
  }

  void _toggleSaved() {
    final word = _word;
    setState(() {
      if (_saved.contains(word)) {
        _saved = [..._saved]..remove(word);
      } else {
        _saved = [word, ..._saved];
      }
    });
    unawaited(_saveList(_savedKey, _saved));
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _play([DictionaryPronunciation? pronunciation]) async {
    final request = ++_audioRequest;
    setState(() => _audioLoading = true);
    try {
      final word = _entries.isEmpty
          ? _word
          : dictText(_entries.first['word']).isEmpty
          ? _word
          : dictText(_entries.first['word']);
      await _audio.pronounce(word: word, pronunciation: pronunciation);
    } catch (_) {
      if (!mounted || request != _audioRequest) return;
      _message(
        context.read<LocaleProvider>().t(
          'Imeshindwa kucheza matamshi',
          'Unable to play pronunciation',
        ),
      );
    } finally {
      if (mounted && request == _audioRequest) {
        setState(() => _audioLoading = false);
      }
    }
  }

  Future<void> _openLink(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (!mounted) return;
    _message(
      context.read<LocaleProvider>().t(
        'Imeshindwa kufungua kiungo',
        'Unable to open link',
      ),
    );
  }

  Future<void> _share(BuildContext buttonContext) async {
    final buf = StringBuffer();
    for (final entry in _entries) {
      buf.writeln(dictText(entry['word']));
      for (final meaning in dictMaps(entry['meanings'])) {
        buf.writeln(dictText(meaning['partOfSpeech']));
        for (final d in dictMaps(meaning['definitions'])) {
          buf.writeln('- ${dictText(d['definition'])}');
          final example = dictText(d['example']);
          if (example.isNotEmpty) buf.writeln('  "$example"');
        }
      }
      buf.writeln();
    }
    final box = buttonContext.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: buf.toString().trim(),
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _message(
        context.read<LocaleProvider>().t(
          'Imeshindwa kushiriki',
          'Unable to share',
        ),
      );
    }
  }

  TextStyle _style({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    bool italic = false,
  }) => TextStyle(
    fontFamily: 'Century Gothic',
    fontSize: size,
    fontWeight: weight,
    color: color ?? context.palette.text,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    height: 1.4,
  );

  Color get _accent =>
      context.palette.isDark ? const Color(0xFFFF8A80) : AppColors.primary;

  Widget _card(Widget child) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.palette.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: context.palette.border),
    ),
    child: child,
  );

  Widget _chips(Iterable<String> words) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final word in words)
        ActionChip(
          label: Text(word, style: _style(size: 13)),
          backgroundColor: context.palette.chip,
          side: BorderSide(color: context.palette.border),
          onPressed: () => _lookup(word),
        ),
    ],
  );

  Widget _wordCollection(
    String title,
    List<String> words, {
    VoidCallback? onClear,
  }) {
    final l = context.read<LocaleProvider>();
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: _style(size: 15, weight: FontWeight.w700),
                ),
              ),
              if (onClear != null)
                TextButton(
                  onPressed: onClear,
                  child: Text(l.t('Futa', 'Clear')),
                ),
            ],
          ),
          if (onClear == null) const SizedBox(height: 10),
          _chips(words),
        ],
      ),
    );
  }

  Widget _initial(LocaleProvider l) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Icon(
                  Icons.menu_book_rounded,
                  size: 52,
                  color: p.isDark ? AppColors.primaryLight : AppColors.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  l.t('Tafuta maana ya neno', 'Look up a word'),
                  textAlign: TextAlign.center,
                  style: _style(size: 18, weight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  l.t(
                    'Ona maana, matamshi, mifano na visawe vya maneno ya Kiingereza.',
                    'See definitions, pronunciations, examples and synonyms for English words.',
                  ),
                  textAlign: TextAlign.center,
                  style: _style(color: p.muted),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),
        if (_recent.isNotEmpty)
          _wordCollection(
            l.t('Ulitafuta hivi karibuni', 'Recent searches'),
            _recent,
            onClear: () {
              setState(() => _recent = []);
              unawaited(_saveList(_historyKey, _recent));
            },
          ),
        _wordCollection(l.t('Jaribu maneno haya', 'Try these words'), const [
          'school',
          'education',
          'knowledge',
          'teacher',
          'learn',
          'hello',
        ]),
        if (_saved.isNotEmpty)
          _wordCollection(l.t('Maneno uliyohifadhi', 'Saved words'), _saved),
        Material(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: p.border),
            ),
            leading: Icon(Icons.translate_rounded, color: _accent),
            title: Text(
              l.t('Mtafsiri', 'Translator'),
              style: _style(size: 15, weight: FontWeight.w700),
            ),
            subtitle: Text(
              l.t(
                'Tafsiri maneno na sentensi',
                'Translate words and sentences',
              ),
              style: _style(size: 12, color: p.muted),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _openTranslator(),
          ),
        ),
      ],
    );
  }

  Widget _suggestionList(LocaleProvider l) {
    final p = context.palette;
    final query = DictionaryApi.normalize(_controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (_suggestionsLoading)
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.primary,
                ),
              for (var i = 0; i < _suggestions.length; i++) ...[
                if (i > 0) Divider(height: 1, color: p.divider),
                ListTile(
                  leading: Icon(
                    _recent.contains(_suggestions[i])
                        ? Icons.history_rounded
                        : Icons.menu_book_outlined,
                    color: p.muted,
                    size: 21,
                  ),
                  title: _highlighted(_suggestions[i], query),
                  trailing: IconButton(
                    tooltip: l.t('Weka kwenye utafutaji', 'Fill in search'),
                    icon: Icon(
                      Icons.north_west_rounded,
                      size: 18,
                      color: p.muted,
                    ),
                    onPressed: () {
                      final word = _suggestions[i];
                      _controller.text = word;
                      _controller.selection = TextSelection.collapsed(
                        offset: word.length,
                      );
                      _focus.requestFocus();
                      _onChanged(word);
                    },
                  ),
                  onTap: () => _lookup(_suggestions[i]),
                ),
              ],
              if (_suggestions.isNotEmpty) Divider(height: 1, color: p.divider),
              ListTile(
                leading: Icon(Icons.search_rounded, color: _accent),
                title: Text(
                  l.t('Tafuta "$query"', 'Search for "$query"'),
                  style: _style(weight: FontWeight.w600, color: _accent),
                ),
                onTap: () => _lookup(query),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _highlighted(String word, String query) {
    final matches = word.toLowerCase().startsWith(query);
    if (!matches) return Text(word, style: _style(size: 15));
    return Text.rich(
      TextSpan(
        style: _style(size: 15),
        children: [
          TextSpan(
            text: word.substring(0, query.length),
            style: TextStyle(color: _accent, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: word.substring(query.length)),
        ],
      ),
    );
  }

  Widget _messageState(LocaleProvider l) {
    final notFound = _error == _LookupError.notFound;
    final p = context.palette;
    return _card(
      Column(
        children: [
          Icon(
            notFound ? Icons.search_off_rounded : Icons.cloud_off_rounded,
            size: 48,
            color: p.muted,
          ),
          const SizedBox(height: 12),
          Text(
            notFound
                ? l.t(
                    'Hakuna maana iliyopatikana kwa "$_word"',
                    'No definitions found for "$_word"',
                  )
                : l.t(
                    'Kamusi haipatikani kwa sasa',
                    'The dictionary is unavailable right now',
                  ),
            textAlign: TextAlign.center,
            style: _style(size: 16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            notFound
                ? l.t(
                    'Hakikisha umeandika neno la Kiingereza kwa usahihi.',
                    'Check the spelling of the English word and try again.',
                  )
                : l.t(
                    'Angalia muunganisho wako wa intaneti kisha ujaribu tena.',
                    'Check your internet connection and try again.',
                  ),
            textAlign: TextAlign.center,
            style: _style(color: p.muted),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: notFound
                ? () {
                    _focus.requestFocus();
                    _controller.selection = TextSelection(
                      baseOffset: 0,
                      extentOffset: _controller.text.length,
                    );
                  }
                : () => _lookup(_word),
            icon: Icon(notFound ? Icons.search_rounded : Icons.refresh_rounded),
            label: Text(
              notFound
                  ? l.t('Tafuta neno lingine', 'Search another word')
                  : l.t('Jaribu tena', 'Try again'),
            ),
          ),
          if (notFound)
            TextButton.icon(
              onPressed: () => _openTranslator(_word),
              icon: const Icon(Icons.translate_rounded),
              label: Text(l.t('Tafsiri neno hili', 'Translate this word')),
            ),
        ],
      ),
    );
  }

  List<Widget> _results(LocaleProvider l) {
    final p = context.palette;
    final accent = _accent;
    final entryWord = dictText(_entries.first['word']);
    final word = entryWord.isEmpty ? _word : entryWord;
    final pronunciations = dictionaryPronunciations(_entries);
    final meanings = [for (final e in _entries) ...dictMaps(e['meanings'])];
    final parts = <String>{
      for (final m in meanings)
        if (dictText(m['partOfSpeech']).isNotEmpty) dictText(m['partOfSpeech']),
    };
    final origins = {
      for (final e in _entries)
        if (dictText(e['origin']).isNotEmpty) dictText(e['origin']),
    };
    final sources = <String, Uri>{};
    final licenses = <String, Uri>{};
    for (final e in _entries) {
      for (final s in dictStrings(e['sourceUrls'])) {
        final uri = dictUri(s);
        if (uri != null) sources[uri.toString()] = uri;
      }
      final license = e['license'];
      if (license is Map) {
        final uri = dictUri(license['url']);
        final name = dictText(license['name']);
        if (uri != null && name.isNotEmpty) licenses[name] = uri;
      }
    }

    final primaryDefinitions = <String>[];
    for (final m in meanings) {
      final defs = dictMaps(m['definitions']);
      if (defs.isNotEmpty) {
        final definition = dictText(defs.first['definition']);
        if (definition.isNotEmpty) primaryDefinitions.add(definition);
      }
      if (primaryDefinitions.length == 2) break;
    }
    final saved = _saved.contains(_word);

    return [
      _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              word,
              style: _style(size: 32, weight: FontWeight.w800),
            ),
            if (parts.isNotEmpty)
              Text(
                parts.join(' · '),
                style: _style(color: accent, italic: true),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final pronunciation in pronunciations)
                  _pronunciation(pronunciation, l, accent),
                if (!pronunciations.any((p) => p.audio != null))
                  ActionChip(
                    avatar: Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: accent,
                    ),
                    label: Text(l.t('Sikiliza', 'Listen')),
                    onPressed: () => _play(),
                  ),
                if (_audioLoading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            Divider(height: 24, color: p.divider),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: _toggleSaved,
                    icon: Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 20,
                    ),
                    label: Text(
                      saved
                          ? l.t('Imehifadhiwa', 'Saved')
                          : l.t('Hifadhi', 'Save'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: word));
                      _message(l.t('Imenakiliwa', 'Copied'));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(
                      l.t('Nakili', 'Copy'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (ctx) => TextButton.icon(
                      onPressed: () => _share(ctx),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: Text(
                        l.t('Shiriki', 'Share'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      DictionaryTranslationPanel(
        key: ValueKey('translation-$_word'),
        translator: _translator,
        audio: _audio,
        api: widget.api,
        initialText: word,
        definitions: primaryDefinitions.join('\n'),
        onOpenEnglish: (text) => _lookup(text),
      ),
      if (parts.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final part in <String?>[null, ...parts])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(part ?? l.t('Zote', 'All')),
                      selected: _partOfSpeech == part,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        color: _partOfSpeech == part ? Colors.white : p.text,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _partOfSpeech = part),
                    ),
                  ),
              ],
            ),
          ),
        ),
      for (final meaning in meanings)
        if (_partOfSpeech == null ||
            dictText(meaning['partOfSpeech']) == _partOfSpeech)
          _meaning(meaning, l, accent),
      if (origins.isNotEmpty)
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.t('Asili ya neno', 'Origin'),
                style: _style(size: 16, weight: FontWeight.w700, color: accent),
              ),
              const SizedBox(height: 8),
              for (final origin in origins) Text(origin, style: _style()),
            ],
          ),
        ),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(
            '${l.t('Chanzo', 'Source')}: Free Dictionary API',
            style: _style(size: 12, color: p.muted),
          ),
          for (final source in sources.values)
            TextButton(
              onPressed: () => _openLink(source),
              child: const Text('Wiktionary'),
            ),
          for (final license in licenses.entries)
            TextButton(
              onPressed: () => _openLink(license.value),
              child: Text(license.key),
            ),
        ],
      ),
    ];
  }

  Widget _pronunciation(
    DictionaryPronunciation pronunciation,
    LocaleProvider l,
    Color accent,
  ) {
    final label = [
      if (pronunciation.accent.isNotEmpty) pronunciation.accent,
      if (pronunciation.text.isNotEmpty) pronunciation.text,
    ].join('  ');
    if (pronunciation.audio == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Text(
          label,
          style: TextStyle(fontSize: 14, color: context.palette.muted),
        ),
      );
    }
    return ActionChip(
      tooltip: l.t('Sikiliza matamshi', 'Listen to pronunciation'),
      avatar: Icon(Icons.volume_up_rounded, size: 18, color: accent),
      label: Text(
        label.isEmpty ? l.t('Sikiliza', 'Listen') : label,
        style: TextStyle(fontSize: 14, color: context.palette.text),
      ),
      backgroundColor: context.palette.chip,
      side: BorderSide(color: context.palette.border),
      onPressed: () => _play(pronunciation),
    );
  }

  Widget _meaning(
    Map<String, dynamic> meaning,
    LocaleProvider l,
    Color accent,
  ) {
    final p = context.palette;
    final definitions = dictMaps(meaning['definitions']);
    final synonyms = <String>{
      ...dictStrings(meaning['synonyms']),
      for (final d in definitions) ...dictStrings(d['synonyms']),
    };
    final antonyms = <String>{
      ...dictStrings(meaning['antonyms']),
      for (final d in definitions) ...dictStrings(d['antonyms']),
    };

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dictText(meaning['partOfSpeech']),
            style: _style(size: 17, weight: FontWeight.w700, color: accent),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < definitions.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == definitions.length - 1 ? 0 : 12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text('${i + 1}.', style: _style(color: p.muted)),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(
                          dictText(definitions[i]['definition']),
                          style: _style(size: 15),
                        ),
                        if (dictText(definitions[i]['example']).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '"${dictText(definitions[i]['example'])}"',
                              style: _style(color: p.muted, italic: true),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (synonyms.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              l.t('Visawe', 'Synonyms'),
              style: _style(weight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            _chips(synonyms),
          ],
          if (antonyms.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              l.t('Vinyume', 'Antonyms'),
              style: _style(weight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            _chips(antonyms),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final p = context.palette;
    final internalBack = _translating || _showSuggestions || _word.isNotEmpty;

    return PopScope(
      canPop: !internalBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppScreenScaffold(
        title: _translating
            ? l.t('Mtafsiri', 'Translator')
            : l.t('Kamusi', 'Dictionary'),
        subtitle: _translating
            ? l.t('Tafsiri kwenye kifaa', 'On-device translation')
            : l.t('Kamusi ya Kiingereza', 'English dictionary'),
        onBack: _back,
        actions: [
          IconButton(
            tooltip: _translating
                ? l.t('Kamusi', 'Dictionary')
                : l.t('Mtafsiri', 'Translator'),
            onPressed: () {
              if (_translating) {
                _back();
              } else {
                _openTranslator(DictionaryApi.normalize(_controller.text));
              }
            },
            icon: Icon(
              _translating ? Icons.menu_book_rounded : Icons.translate_rounded,
              color: Colors.white,
            ),
          ),
          if (!_translating)
            IconButton(
              tooltip: l.t('Tafuta', 'Search'),
              onPressed: () {
                _focus.requestFocus();
                _controller.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _controller.text.length,
                );
              },
              icon: const Icon(Icons.search_rounded, color: Colors.white),
            ),
        ],
        body: _translating
            ? ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                children: [
                  DictionaryTranslationPanel(
                    translator: _translator,
                    audio: _audio,
                    api: widget.api,
                    initialText: _translationInput,
                    standalone: true,
                    onOpenEnglish: (text) => _lookup(text),
                  ),
                ],
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      autocorrect: false,
                      maxLength: 100,
                      textInputAction: TextInputAction.search,
                      onChanged: _onChanged,
                      onSubmitted: (_) => _lookup(),
                      style: _style(),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: l.t(
                          'Andika neno la Kiingereza…',
                          'Enter an English word…',
                        ),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _controller.text.isEmpty
                            ? IconButton(
                                tooltip: l.t('Tafuta', 'Search'),
                                onPressed: () => _lookup(),
                                icon: const Icon(Icons.arrow_forward_rounded),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: l.t('Futa', 'Clear'),
                                    onPressed: () {
                                      _reset();
                                      _focus.requestFocus();
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                                  IconButton(
                                    tooltip: l.t('Tafuta', 'Search'),
                                    onPressed: () => _lookup(),
                                    icon: const Icon(
                                      Icons.arrow_forward_rounded,
                                    ),
                                  ),
                                ],
                              ),
                        filled: true,
                        fillColor: p.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: p.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: p.border),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                      children: [
                        if (_showSuggestions)
                          _suggestionList(l)
                        else if (_loading) ...[
                          const SkeletonBox(height: 120, radius: 16),
                          const SizedBox(height: 12),
                          const SkeletonBox(height: 180, radius: 16),
                        ] else if (_error != _LookupError.none)
                          _messageState(l)
                        else if (_entries.isNotEmpty)
                          ..._results(l)
                        else
                          _initial(l),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
