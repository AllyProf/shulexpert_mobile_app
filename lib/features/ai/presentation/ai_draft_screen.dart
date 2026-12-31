import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../notebook/notebook_screen.dart';
import 'ai_markdown.dart';

/// Where a teacher checks and edits what the AI wrote, then saves or sends it.
class AiDraftScreen extends StatefulWidget {
  final Map<String, dynamic> draft;
  const AiDraftScreen({super.key, required this.draft});

  @override
  State<AiDraftScreen> createState() => _AiDraftScreenState();
}

class _AiDraftScreenState extends State<AiDraftScreen> {
  late final _title = TextEditingController(
    text: '${widget.draft['title'] ?? ''}',
  );
  late final _body = TextEditingController(
    text: aiPlainText('${widget.draft['body'] ?? ''}'),
  );
  // One note for this draft, so saving again updates it.
  final _noteId = const Uuid().v4();
  late String _kept = _text;
  bool _saving = false;
  bool _allowPop = false;

  String get _text => '${_title.text}\n${_body.text}';
  bool get _isMessage => widget.draft['type'] == 'message';

  /// Names the AI did not know, such as "[Name of parent]".
  bool get _hasBlanks => RegExp(r'\[[^\]\n]{2,40}\]').hasMatch(_body.text);

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  String _category(LocaleProvider l) => switch (widget.draft['type']) {
    'quiz' => l.t('Majaribio', 'Quizzes'),
    'lesson_plan' => l.t('Maandalio ya somo', 'Lesson plans'),
    'comment' => l.t('Maoni ya ripoti', 'Report comments'),
    'message' => l.t('Ujumbe kwa wazazi', 'Messages to parents'),
    _ => 'AI',
  };

  bool _isEmpty(LocaleProvider l) {
    if (_body.text.trim().isNotEmpty) return false;
    showAppToast(
      context,
      l.t('Andika maandishi kwanza.', 'Write some text first.'),
      error: true,
    );
    return true;
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    if (_saving || _isEmpty(l)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final text = _text;
    try {
      await NotebookStore.of(context).save(
        NotebookNote(
          id: _noteId,
          title: _title.text.trim().isEmpty ? _category(l) : _title.text.trim(),
          content: _body.text.trim(),
          category: _category(l),
          pinned: false,
          updated: DateTime.now(),
        ),
      );
      if (!mounted) return;
      _kept = text;
      showAppToast(
        context,
        l.t('Imehifadhiwa kwenye Daftari langu', 'Saved to My Notebook'),
      );
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          l.t('Imeshindwa kuhifadhi', 'Unable to save'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share() async {
    final l = context.read<LocaleProvider>();
    if (_isEmpty(l)) return;
    FocusScope.of(context).unfocus();
    if (_isMessage && _hasBlanks) {
      final go = await showAppConfirm(
        context,
        title: l.t('Kuna nafasi za kujaza', 'Some names are missing'),
        message: l.t(
          'Ujumbe bado una maneno kwenye mabano [ ]. Ungependa kuutuma hivyo?',
          'The message still has words in brackets [ ]. Send it like this?',
        ),
        confirmLabel: l.t('Tuma', 'Send'),
        cancelLabel: l.t('Hariri', 'Edit'),
      );
      if (!go || !mounted) return;
    }
    final title = _title.text.trim();
    final body = _body.text.trim();
    await SharePlus.instance.share(
      ShareParams(
        // Parents only need the message, not its title.
        text: _isMessage || title.isEmpty ? body : '$title\n\n$body',
        sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
      ),
    );
  }

  Future<void> _leave() async {
    final l = context.read<LocaleProvider>();
    final discard = await showAppConfirm(
      context,
      title: l.t('Mabadiliko hayajahifadhiwa', 'Unsaved changes'),
      message: l.t(
        'Ungependa kuondoka bila kuhifadhi?',
        'Leave without saving your changes?',
      ),
      confirmLabel: l.t('Ondoka', 'Discard'),
      cancelLabel: l.t('Endelea', 'Keep editing'),
    );
    if (discard && mounted) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    TextStyle style(double size, FontWeight weight, [Color? color]) =>
        TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: size,
          fontWeight: weight,
          color: color ?? palette.text,
          height: 1.45,
        );
    InputDecoration deco(String hint) => InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: palette.card,
      contentPadding: const EdgeInsets.all(14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.border),
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    return PopScope(
      canPop: _allowPop || _text == _kept,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppScreenScaffold(
        title: _isMessage
            ? l.t('Kagua ujumbe', 'Check the message')
            : l.t('Hariri', 'Edit'),
        subtitle: _category(l),
        bottomBar: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: palette.card,
            border: Border(top: BorderSide(color: palette.border)),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _save,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: palette.text,
                      side: BorderSide(color: palette.border),
                      shape: shape,
                    ),
                    icon: const Icon(Icons.bookmark_add_outlined, size: 19),
                    label: Text(l.t('Hifadhi', 'Save to Notebook')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _share,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: shape,
                    ),
                    icon: Icon(
                      _isMessage ? Icons.send_rounded : Icons.share_rounded,
                      size: 19,
                    ),
                    label: Text(
                      _isMessage
                          ? l.t('Tuma', 'Send')
                          : l.t('Shiriki', 'Share'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            Text(
              _isMessage
                  ? l.t(
                      'Soma ujumbe kabla ya kutuma. Utachagua WhatsApp, SMS au programu nyingine.',
                      'Read the message before you send it. You will choose WhatsApp, SMS or another app.',
                    )
                  : l.t(
                      'Kagua na uhariri kabla ya kuhifadhi au kushiriki.',
                      'Check and edit it before you save or share it.',
                    ),
              style: style(12.5, FontWeight.w600, palette.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.sentences,
              style: style(16, FontWeight.w700),
              decoration: deco(l.t('Kichwa', 'Title')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _body,
              onChanged: (_) => setState(() {}),
              minLines: 10,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: style(14, FontWeight.w500),
              decoration: deco(l.t('Andika hapa…', 'Write here…')),
            ),
          ],
        ),
      ),
    );
  }
}
