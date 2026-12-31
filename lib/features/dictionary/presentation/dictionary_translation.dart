import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../data/dictionary_api.dart';
import '../data/dictionary_language_flags.dart';
import '../data/dictionary_audio.dart';
import '../data/dictionary_translator.dart';

class DictionaryTranslationPanel extends StatefulWidget {
  final DictionaryTranslator translator;
  final DictionaryAudio audio;
  final DictionaryApi api;
  final String initialText;
  final String definitions;
  final bool standalone;
  final ValueChanged<String> onOpenEnglish;

  const DictionaryTranslationPanel({
    super.key,
    required this.translator,
    required this.audio,
    required this.api,
    required this.onOpenEnglish,
    this.initialText = '',
    this.definitions = '',
    this.standalone = false,
  });

  @override
  State<DictionaryTranslationPanel> createState() =>
      _DictionaryTranslationPanelState();
}

class _DictionaryTranslationPanelState
    extends State<DictionaryTranslationPanel> {
  late final TextEditingController _input;
  TranslateLanguage _source = TranslateLanguage.english;
  TranslateLanguage _target = TranslateLanguage.swahili;
  bool _loading = false;
  bool _downloading = false;
  bool _needsDownload = false;
  String? _error;
  String _result = '';
  String _translatedDefinitions = '';
  String _translatedInput = '';
  int _request = 0;
  Timer? _debounce;
  List<String> _suggestions = [];
  int _suggestionRequest = 0;
  bool _suggestionsLoading = false;
  final _suggestionCache = <String, List<String>>{};

  @override
  void initState() {
    super.initState();
    _input = TextEditingController(text: widget.initialText);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkModels());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _checkModels() async {
    if (!mounted || !widget.translator.supported) return;
    final request = _request;
    try {
      final ready = await widget.translator.modelsReady(_source, _target);
      if (!mounted || request != _request) return;
      setState(() => _needsDownload = !ready);
      if (ready && !widget.standalone && _input.text.trim().isNotEmpty) {
        await _translate();
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _needsDownload = true);
      }
    }
  }

  Future<void> _translate() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    _debounce?.cancel();
    _suggestionRequest++;
    _suggestionsLoading = false;
    final request = ++_request;
    final source = _source;
    final target = _target;
    setState(() {
      _loading = true;
      _downloading = _needsDownload;
      _error = null;
      _result = '';
      _translatedDefinitions = '';
      _suggestions = [];
    });
    try {
      final result = await widget.translator.translate(
        text,
        source: source,
        target: target,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _result = result;
        _translatedInput = text;
        _needsDownload = false;
        _downloading = false;
      });
      if (widget.definitions.isNotEmpty) {
        final definitions = await widget.translator.translate(
          widget.definitions,
          source: source,
          target: target,
        );
        if (!mounted || request != _request) return;
        setState(() => _translatedDefinitions = definitions);
      }
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = context.read<LocaleProvider>().t(
          'Imeshindwa kutafsiri. Angalia intaneti kisha ujaribu tena.',
          'Unable to translate. Check your internet connection and try again.',
        );
      });
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _downloading = false;
        });
      }
    }
  }

  void _setLanguages(TranslateLanguage source, TranslateLanguage target) {
    widget.audio.stop();
    _debounce?.cancel();
    _suggestionRequest++;
    setState(() {
      _suggestionsLoading = false;
      _source = source;
      _target = target;
      _request++;
      _loading = false;
      _downloading = false;
      _result = '';
      _translatedDefinitions = '';
      _error = null;
      _needsDownload = false;
      _suggestions = [];
    });
    _checkModels();
    if (widget.standalone && _input.text.trim().isNotEmpty) {
      _fetchSuggestions(_input.text);
    }
  }

  void _swap() {
    final previousResult = _result;
    if (widget.standalone && previousResult.isNotEmpty) {
      _input.text = previousResult;
    }
    _setLanguages(_target, _source);
  }

  void _onChanged(String value) {
    setState(() {
      if (_loading || _result.isNotEmpty || _error != null) {
        _request++;
        _loading = false;
        _downloading = false;
        _result = '';
        _translatedDefinitions = '';
        _error = null;
      }
    });
    _fetchSuggestions(value);
  }

  String _currentWord(String value) {
    if (value.isEmpty || RegExp(r'\s$').hasMatch(value)) return '';
    return value.split(RegExp(r'\s+')).last;
  }

  void _fetchSuggestions(String value) {
    _debounce?.cancel();
    final request = ++_suggestionRequest;
    final query = DictionaryApi.normalize(_currentWord(value));
    final language = _source.bcpCode;
    final key = '$language:$query';
    final cached = _suggestionCache[key];
    setState(() {
      _suggestions = query.isEmpty ? [] : (cached ?? []);
      _suggestionsLoading = query.isNotEmpty && cached == null;
    });
    if (query.isEmpty || cached != null) return;

    _debounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final words = await widget.api.suggest(query, language: language);
        final result = words.take(10).toList();
        _suggestionCache[key] = result;
        if (!mounted || request != _suggestionRequest) return;
        setState(() {
          _suggestions = result;
          _suggestionsLoading = false;
        });
      } catch (_) {
        if (!mounted || request != _suggestionRequest) return;
        setState(() => _suggestionsLoading = false);
      }
    });
  }

  void _chooseSuggestion(String word, {bool translate = false}) {
    final value = _input.text;
    final current = _currentWord(value);
    final prefix = value.substring(0, value.length - current.length);
    final next = '$prefix$word';
    _input.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _debounce?.cancel();
    _suggestionRequest++;
    setState(() {
      _suggestions = [];
      _suggestionsLoading = false;
    });
    if (translate) _translate();
  }

  Future<void> _speak(String text, TranslateLanguage language) async {
    try {
      await widget.audio.speak(text, language.bcpCode);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.read<LocaleProvider>().t(
              'Sauti ya lugha hii haipatikani kwenye kifaa hiki',
              'Speech for this language is unavailable on this device',
            ),
          ),
        ),
      );
    }
  }

  Widget _language(
    TranslateLanguage value,
    ValueChanged<TranslateLanguage> onChanged, {
    required bool source,
  }) {
    final p = context.palette;
    return Expanded(
      child: Material(
        color: p.chip,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            FocusScope.of(context).unfocus();
            final l = context.read<LocaleProvider>();
            final selected = await showAppPickerSheet(
              context: context,
              title: source
                  ? l.t('Tafsiri kutoka', 'Translate from')
                  : l.t('Tafsiri kwenda', 'Translate to'),
              searchHint: l.t(
                'Tafuta lugha au nchi…',
                'Search language or country…',
              ),
              options: [
                for (final language in TranslateLanguage.values)
                  AppPickerOption(
                    id: language.bcpCode,
                    label: translationLanguageName(language),
                    subtitle: translationCountry(language),
                    selected: language == value,
                    leading: SizedBox(
                      width: 44,
                      child: Center(
                        child: Text(
                          translationFlag(language),
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                    ),
                  ),
              ],
            );
            if (!mounted || selected == null) return;
            final language = BCP47Code.fromRawValue(selected.id);
            if (language != null && language != value) onChanged(language);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(
              children: [
                Text(
                  translationFlag(value),
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    translationLanguageName(value),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: p.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _suggestionList() {
    final p = context.palette;
    final accent = p.isDark ? const Color(0xFFFF8A80) : AppColors.primary;
    final l = context.read<LocaleProvider>();
    final query = DictionaryApi.normalize(_currentWord(_input.text));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.border),
        ),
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
                dense: true,
                contentPadding: const EdgeInsets.only(left: 12),
                leading: Icon(
                  Icons.menu_book_outlined,
                  color: p.muted,
                  size: 20,
                ),
                title: _highlighted(_suggestions[i], query, accent),
                trailing: IconButton(
                  tooltip: l.t('Weka neno', 'Fill in word'),
                  icon: Icon(
                    Icons.north_west_rounded,
                    size: 18,
                    color: p.muted,
                  ),
                  onPressed: () => _chooseSuggestion(_suggestions[i]),
                ),
                onTap: () =>
                    _chooseSuggestion(_suggestions[i], translate: true),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _highlighted(String word, String query, Color accent) {
    final style = TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 15,
      color: context.palette.text,
    );
    if (!word.toLowerCase().startsWith(query) || query.length > word.length) {
      return Text(word, style: style);
    }
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(
            text: word.substring(0, query.length),
            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: word.substring(query.length)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final p = context.palette;
    final accent = p.isDark ? const Color(0xFFFF8A80) : AppColors.primary;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.translate_rounded, color: accent, size: 20),
              const SizedBox(width: 8),
              Text(
                l.t('Tafsiri', 'Translation'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _language(
                _source,
                (v) => _setLanguages(v, _target),
                source: true,
              ),
              IconButton(
                tooltip: l.t('Badilisha lugha', 'Swap languages'),
                onPressed: _swap,
                icon: Icon(Icons.swap_horiz_rounded, color: accent),
              ),
              _language(
                _target,
                (v) => _setLanguages(_source, v),
                source: false,
              ),
            ],
          ),
          if (widget.standalone) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _input,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              onChanged: _onChanged,
              style: TextStyle(color: p.text),
              decoration: InputDecoration(
                hintText: l.t(
                  'Andika neno au sentensi…',
                  'Enter a word or sentence…',
                ),
                filled: true,
                fillColor: p.chip,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: p.border),
                ),
                suffixIcon: _input.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l.t('Futa', 'Clear'),
                        onPressed: () {
                          _input.clear();
                          _onChanged('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            if (_suggestions.isNotEmpty || _suggestionsLoading)
              _suggestionList(),
          ],
          if (!widget.translator.supported)
            Text(
              l.t(
                'Tafsiri inapatikana kwenye Android na iOS.',
                'Translation is available on Android and iOS.',
              ),
              style: TextStyle(color: p.muted),
            )
          else ...[
            if (_needsDownload && !_loading)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  l.t(
                    'Mara ya kwanza, kifurushi cha lugha (takriban MB 30 kwa kila lugha) kitapakiwa. Baada ya hapo tafsiri itafanya kazi bila intaneti.',
                    'The first translation downloads a language pack (about 30 MB per language). After that, translation works offline.',
                  ),
                  style: TextStyle(fontSize: 12, color: p.muted, height: 1.4),
                ),
              ),
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _downloading
                            ? l.t(
                                'Inapakua lugha…',
                                'Downloading language pack…',
                              )
                            : l.t('Inatafsiri…', 'Translating…'),
                        style: TextStyle(color: p.muted),
                      ),
                    ),
                  ],
                ),
              ),
            if (_result.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.chip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.standalone)
                      Text(
                        _translatedInput,
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    SelectableText(
                      _result,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                    if (_translatedDefinitions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SelectableText(
                        _translatedDefinitions,
                        style: TextStyle(
                          fontSize: 14,
                          color: p.text,
                          height: 1.4,
                        ),
                      ),
                    ],
                    Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: l.t('Sikiliza', 'Listen'),
                          onPressed: () => _speak(_result, _target),
                          icon: const Icon(Icons.volume_up_rounded),
                        ),
                        IconButton(
                          tooltip: l.t('Nakili', 'Copy'),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: _result),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l.t('Imenakiliwa', 'Copied')),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded),
                        ),
                        if (_target == TranslateLanguage.english)
                          TextButton.icon(
                            onPressed: () => widget.onOpenEnglish(_result),
                            icon: const Icon(Icons.menu_book_rounded, size: 18),
                            label: Text(
                              l.t(
                                'Tafuta kwenye kamusi',
                                'Look up in dictionary',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            if (!_loading && _result.isEmpty || _error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _loading || _input.text.trim().isEmpty
                      ? null
                      : _translate,
                  icon: const Icon(Icons.translate_rounded, size: 18),
                  label: Text(
                    _error != null
                        ? l.t('Jaribu tena', 'Try again')
                        : l.t('Tafsiri', 'Translate'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
