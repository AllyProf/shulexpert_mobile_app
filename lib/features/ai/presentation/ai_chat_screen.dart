import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/emoji_picker.dart';
import '../../auth/data/auth_provider.dart';
import '../data/ai_api.dart';
import '../data/ai_limit.dart';
import 'ai_draft_screen.dart';
import 'ai_markdown.dart';

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  static const _revealTick = Duration(milliseconds: 35);
  static const _maxLength = 4000;

  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _messages = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _conversations = [];
  int? _conversationId;
  String _welcome = '';
  bool _loading = true;
  bool _sending = false;
  bool _emojiOpen = false;
  String? _error;

  /// Set when the Super Admin turned the AI off for this person.
  String? _disabled;
  String _notice = '';
  bool _records = false;

  /// Messages left today. Null when there is no daily limit.
  int? _left;

  /// The question being answered now. Completing [_abort] cancels it.
  String? _requestId;
  Completer<void>? _abort;

  AiLimit? _limit;
  Timer? _limitTimer;

  /// The newest reply is written out word by word.
  Map<String, dynamic>? _revealing;
  List<String> _words = const [];
  int _shownWords = 0;
  Timer? _revealTimer;

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(() {
      if (_inputFocus.hasFocus && _emojiOpen) {
        setState(() => _emojiOpen = false);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _limitTimer?.cancel();
    _revealTimer?.cancel();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- loading -------------------------------------------------------------

  Future<void> _bootstrap() async {
    final api = context.read<AiApi>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await api.bootstrap();
      if (!mounted) return;
      final conversations = (data['conversations'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _welcome = '${data['welcome'] ?? ''}';
      _conversations = conversations;
      _notice = '${data['notice'] ?? ''}';
      _records = data['records_enabled'] == true;
      _disabled = data['enabled'] == false
          ? '${data['disabled_message'] ?? ''}'
          : null;
      _applyUsage(data['usage']);
      _applyLimit(AiLimit.fromBootstrap(data['limit']));
      if (_disabled != null) return;
      if (conversations.isNotEmpty) {
        await _openConversation((conversations.first['id'] as num).toInt());
      } else {
        _showWelcome();
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = friendlyError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showWelcome() {
    _messages.clear();
    if (_welcome.isNotEmpty) {
      _messages.add({'role': 'assistant', 'content': _welcome, 'intro': true});
    }
  }

  Future<void> _openConversation(int id) async {
    final rows = await context.read<AiApi>().messages(id);
    if (!mounted) return;
    _stopReveal();
    setState(() {
      _conversationId = id;
      _messages
        ..clear()
        ..addAll(rows);
      if (_messages.isEmpty) _showWelcome();
    });
    _jumpToEnd();
  }

  /// Opens a chat from a tap, where a failure has to be shown.
  Future<void> _switchTo(int id) async {
    try {
      await _openConversation(id);
    } catch (e) {
      if (mounted) showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _newChat() async {
    final api = context.read<AiApi>();
    final locale = context.read<LocaleProvider>().isSwahili ? 'sw' : 'en';
    try {
      final created = await api.createConversation(locale: locale);
      final id = (created['id'] as num?)?.toInt();
      if (id == null) return;
      final list = await api.conversations();
      if (!mounted) return;
      _stopReveal();
      setState(() {
        _conversations = list;
        _conversationId = id;
        _showWelcome();
      });
    } on ApiException catch (e) {
      if (mounted) showAppToast(context, e.message, error: true);
    }
  }

  // ---- limit ---------------------------------------------------------------

  void _applyUsage(Object? usage) {
    if (usage is Map) _left = (usage['remaining'] as num?)?.toInt();
  }

  Future<void> _refreshUsage() async {
    try {
      final data = await context.read<AiApi>().bootstrap();
      if (mounted) setState(() => _applyUsage(data['usage']));
    } catch (_) {
      // The next answer brings the number again.
    }
  }

  void _applyLimit(AiLimit? limit) {
    _limitTimer?.cancel();
    _limit = limit;
    if (limit == null) return;
    _emojiOpen = false;
    _limitTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (limit.isOver) {
        timer.cancel();
        _limit = null;
        if (limit.kind == AiLimitKind.daily) _refreshUsage();
        final l = context.read<LocaleProvider>();
        showAppToast(
          context,
          l.t('Unaweza kutumia AI tena sasa.', 'You can use the AI again now.'),
          animate: false,
        );
      }
      setState(() {});
    });
  }

  // ---- sending -------------------------------------------------------------

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || _loading || _limit != null) return;
    if (_disabled != null) return;
    _input.clear();
    _ask(text);
  }

  Future<void> _ask(String text) async {
    if (_sending || _limit != null) return;
    final api = context.read<AiApi>();
    final locale = context.read<LocaleProvider>().isSwahili ? 'sw' : 'en';
    final question = {'role': 'user', 'content': text};
    final requestId = const Uuid().v4();
    final abort = Completer<void>();
    _requestId = requestId;
    _abort = abort;
    _stopReveal();
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      _sending = true;
      _messages.add(question);
    });
    _jumpToEnd();
    try {
      final data = await api.chat(
        message: text,
        conversationId: _conversationId,
        locale: locale,
        requestId: requestId,
        abort: abort.future,
      );
      // Stopped by the user: _stop() already cleaned up.
      if (!mounted || _requestId != requestId) return;
      _requestId = null;
      final reply = Map<String, dynamic>.from(
        data['assistant_message'] as Map? ?? {},
      );
      setState(() {
        _sending = false;
        _applyUsage(data['usage']);
        _conversationId =
            (data['conversation_id'] as num?)?.toInt() ?? _conversationId;
        if (reply.isNotEmpty) {
          _messages.add(reply);
          _startReveal(reply);
        }
      });
      HapticFeedback.lightImpact();
      _jumpToEnd();
      unawaited(_refreshConversations());
    } catch (e) {
      if (!mounted || _requestId != requestId) return;
      _requestId = null;
      final limit = e is ApiException ? AiLimit.fromError(e) : null;
      setState(() {
        _sending = false;
        if (limit != null) {
          // Not answered: give the question back so it is ready to send later.
          _messages.remove(question);
          if (_input.text.isEmpty) _input.text = text;
          if (limit.kind == AiLimitKind.daily) _left = 0;
          _applyLimit(limit);
        } else if (e is ApiException && e.code == AiApi.disabledCode) {
          // Turned off while this chat was open.
          _messages.remove(question);
          _emojiOpen = false;
          _disabled = e.message;
        } else {
          _messages.add({
            'role': 'assistant',
            'content': friendlyError(e),
            'error': true,
            'retry': question,
          });
        }
      });
      if (limit != null) {
        FocusScope.of(context).unfocus();
        HapticFeedback.mediumImpact();
      }
      _jumpToEnd();
    }
  }

  /// Cancels the answer and gives the question back for editing.
  Future<void> _stop() async {
    final requestId = _requestId;
    if (requestId == null) return;
    final api = context.read<AiApi>();
    HapticFeedback.selectionClick();
    setState(() {
      _requestId = null;
      _sending = false;
      final question = _messages.removeLast();
      if (_input.text.isEmpty) _input.text = '${question['content']}';
    });
    _abort?.complete();
    _abort = null;
    try {
      final usage = await api.stop(requestId);
      if (mounted) setState(() => _applyUsage(usage));
    } catch (_) {
      // The answer is already gone from the screen.
    }
  }

  // ---- answer buttons --------------------------------------------------------

  void _openPage(String route) {
    if (!route.startsWith('/')) return;
    final router = GoRouter.of(context);
    final current = router.routerDelegate.currentConfiguration;
    final here = current.isEmpty ? '' : current.last.matchedLocation;
    Navigator.of(context).pop();
    if (here == route) return;
    // Tabs are switched to; other pages open on top, so Back returns here.
    route.contains('?tab=') ? router.go(route) : router.push(route);
  }

  Future<void> _rate(Map<String, dynamic> row, int value) async {
    final l = context.read<LocaleProvider>();
    final before = row['rating'];
    final rating = before == value ? 0 : value;
    HapticFeedback.selectionClick();
    setState(() => row['rating'] = rating);
    try {
      await context.read<AiApi>().rate((row['id'] as num).toInt(), rating);
      if (mounted && rating == -1) {
        showAppToast(
          context,
          l.t(
            'Asante. Tutakagua jibu hili.',
            'Thank you. We will check this answer.',
          ),
          animate: false,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => row['rating'] = before);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  void _retry(Map<String, dynamic> failed) {
    if (_sending || _limit != null) return;
    final question = failed['retry'] as Map;
    setState(() {
      _messages
        ..remove(failed)
        ..remove(question);
    });
    _ask('${question['content']}');
  }

  Future<void> _refreshConversations() async {
    try {
      final list = await context.read<AiApi>().conversations();
      if (mounted) setState(() => _conversations = list);
    } catch (_) {
      // The reply is already on screen; the history list can wait.
    }
  }

  // ---- writing effect ------------------------------------------------------

  void _startReveal(Map<String, dynamic> reply) {
    _words = RegExp(r'\s*\S+')
        .allMatches('${reply['content'] ?? ''}')
        .map((m) => m[0]!)
        .toList();
    if (_words.isEmpty) return;
    _revealing = reply;
    _shownWords = 1;
    // Long answers write faster, so none takes more than about six seconds.
    final step = math.max(1, (_words.length / 170).ceil());
    _revealTimer = Timer.periodic(_revealTick, (_) {
      if (!mounted) return;
      setState(() {
        _shownWords += step;
        if (_shownWords >= _words.length) _stopReveal();
      });
    });
  }

  void _stopReveal() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _revealing = null;
  }

  void _jumpToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  // ---- emoji ---------------------------------------------------------------

  void _toggleEmoji() {
    if (_emojiOpen) {
      _inputFocus.requestFocus();
      return;
    }
    _inputFocus.unfocus();
    setState(() => _emojiOpen = true);
  }

  void _insertEmoji(String emoji) {
    final text = _input.text;
    if (text.length + emoji.length > _maxLength) return;
    final sel = _input.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    _input.value = TextEditingValue(
      text: text.replaceRange(start, end, emoji),
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  // ---- history -------------------------------------------------------------

  Future<void> _showHistory() async {
    final l = context.read<LocaleProvider>();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  l.t('Historia ya mazungumzo', 'Chat history'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _newChat();
                  },
                  child: Text(l.t('Mpya', 'New')),
                ),
              ),
              if (_conversations.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l.t('Hakuna historia bado.', 'No history yet.')),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _conversations.length,
                    itemBuilder: (_, i) {
                      final row = _conversations[i];
                      final id = (row['id'] as num).toInt();
                      return ListTile(
                        title: Text(
                          '${row['title'] ?? l.t('Mazungumzo', 'Conversation')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        selected: id == _conversationId,
                        onTap: () {
                          Navigator.pop(ctx);
                          _switchTo(id);
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _deleteConversation(id);
                          },
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _deleteConversation(int id) async {
    final api = context.read<AiApi>();
    try {
      await api.deleteConversation(id);
      _conversations = await api.conversations();
      if (!mounted) return;
      if (_conversationId == id) {
        if (_conversations.isNotEmpty) {
          await _openConversation((_conversations.first['id'] as num).toInt());
        } else {
          _stopReveal();
          setState(() {
            _conversationId = null;
            _showWelcome();
          });
        }
      } else {
        setState(() {});
      }
    } on ApiException catch (e) {
      if (mounted) showAppToast(context, e.message, error: true);
    }
  }

  // ---- view ----------------------------------------------------------------

  List<String> _suggestions(LocaleProvider l) {
    final auth = context.read<AuthProvider>();
    return [
      l.t('Unaweza kunisaidia nini? 🤖', 'What can you help me with? 🤖'),
      if (auth.isParent && _records) ...[
        l.t('Salio la ada ni kiasi gani? 💰', 'What is the fee balance? 💰'),
        l.t(
          'Mtoto wangu alikuwa shuleni leo? 🏫',
          'Was my child at school today? 🏫',
        ),
        l.t('Nionyeshe matokeo mapya 📊', 'Show the latest results 📊'),
      ] else if (auth.isTeacher && _records) ...[
        l.t(
          'Wanafunzi gani wanafeli somo langu? 📉',
          'Which of my students are failing? 📉',
        ),
        l.t('Andaa jaribio fupi 📝', 'Write a short quiz 📝'),
        l.t('Andika ujumbe kwa wazazi ✉️', 'Write a message to parents ✉️'),
      ] else if (auth.isParent) ...[
        l.t('Naonaje matokeo ya mtoto? 📊', 'How do I see exam results? 📊'),
        l.t('Nalipaje ada? 💰', 'How do I pay school fees? 💰'),
      ] else if (auth.isTeacher) ...[
        l.t('Naingizaje matokeo? 📝', 'How do I enter results? 📝'),
        l.t('Nipe wazo la somo 💡', 'Give me a lesson idea 💡'),
      ] else
        l.t('Nabadilishaje nenosiri? 🔑', 'How do I change my password? 🔑'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final writing = _sending || _revealing != null;
    final locked = _sending || _loading || _disabled != null;

    return PopScope(
      canPop: !_emojiOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _emojiOpen = false);
      },
      child: Scaffold(
        backgroundColor: palette.page,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          centerTitle: false,
          titleSpacing: 0,
          title: Row(
            children: [
              const _Avatar(onHeader: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.t('Msaidizi wa AI', 'AI Agent'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      _disabled != null
                          ? l.t('Imezimwa', 'Turned off')
                          : _limit != null
                          ? l.t('Imepumzika', 'Resting')
                          : writing
                          ? l.t('Inaandika…', 'Typing…')
                          : l.t('Tayari kukusaidia', 'Ready to help'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: l.t('Historia', 'History'),
              disabledColor: Colors.white54,
              onPressed: locked ? null : _showHistory,
              icon: const Icon(Icons.history_rounded),
            ),
            IconButton(
              tooltip: l.t('Mazungumzo mapya', 'New chat'),
              disabledColor: Colors.white54,
              onPressed: locked ? null : _newChat,
              icon: const Icon(Icons.add_comment_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(child: _buildMessages(l)),
            SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_limit != null) _LimitCard(limit: _limit!),
                  if (_disabled == null) ...[_buildInput(l), _buildNotice(l)],
                  if (_emojiOpen)
                    ColoredBox(
                      color: palette.card,
                      child: EmojiPicker(onPick: _insertEmoji, height: 210),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessages(LocaleProvider l) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _bootstrap,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l.t('Jaribu tena', 'Try again')),
              ),
            ],
          ),
        ),
      );
    }

    if (_disabled != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_disabled!, textAlign: TextAlign.center),
        ),
      );
    }

    // Questions to tap: some to start with, then the ones after each answer.
    final List<String> chips;
    if (_sending || _revealing != null) {
      chips = const [];
    } else if (!_messages.any((m) => m['role'] == 'user')) {
      chips = _suggestions(l);
    } else {
      chips = [
        for (final q in _messages.last['next'] as List? ?? const []) '$q',
      ];
    }
    final extra = _sending || chips.isNotEmpty ? 1 : 0;
    // Newest at the bottom, so the view follows the reply as it is written.
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      itemCount: _messages.length + extra,
      itemBuilder: (_, i) {
        if (i < extra) {
          if (_sending) return const _Thinking();
          return Padding(
            padding: const EdgeInsets.only(left: 42, bottom: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                for (final s in chips)
                  ActionChip(
                    label: Text(s, maxLines: 2),
                    labelStyle: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.palette.text,
                    ),
                    backgroundColor: context.palette.card,
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                    onPressed: _limit != null ? null : () => _ask(s),
                  ),
              ],
            ),
          );
        }
        final row = _messages[_messages.length - 1 - (i - extra)];
        final revealing = identical(row, _revealing);
        final content = '${row['content'] ?? ''}';
        return _Bubble(
          key: ObjectKey(row),
          mine: row['role'] == 'user',
          text: revealing
              ? '${closeOpenMarks(_words.take(_shownWords).join())} ▍'
              : content,
          error: row['error'] == true,
          onTap: revealing ? () => setState(_stopReveal) : null,
          onRetry: row['retry'] != null && _limit == null
              ? () => _retry(row)
              : null,
          canCopy: !revealing && row['error'] != true && row['intro'] != true,
          rating: (row['rating'] as num?)?.toInt() ?? 0,
          onRate: row['role'] == 'assistant' && row['id'] is num
              ? (value) => _rate(row, value)
              : null,
          buttons: revealing ? const [] : _answerButtons(row, l),
        );
      },
    );
  }

  List<Widget> _answerButtons(Map<String, dynamic> row, LocaleProvider l) {
    final draft = row['draft'];
    return [
      if (draft is Map)
        _AnswerButton(
          icon: Icons.edit_note_rounded,
          label: draft['type'] == 'message'
              ? l.t('Kagua na utume', 'Check and send')
              : l.t('Hariri na uhifadhi', 'Edit and save'),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  AiDraftScreen(draft: Map<String, dynamic>.from(draft)),
            ),
          ),
        ),
      for (final a in row['actions'] as List? ?? const [])
        if (a is Map && a['route'] is String)
          _AnswerButton(
            icon: Icons.arrow_forward_rounded,
            label: '${a['label']}',
            onTap: () => _openPage(a['route'] as String),
          ),
    ];
  }

  Widget _buildNotice(LocaleProvider l) {
    final palette = context.palette;
    final left = _left;
    if (_notice.isEmpty && left == null) return const SizedBox.shrink();
    TextStyle style(Color color, FontWeight weight) => TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 11,
      height: 1.35,
      fontWeight: weight,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        children: [
          if (left != null)
            Text(
              left == 1
                  ? l.t('Umebakiwa na ujumbe 1 leo', '1 message left today')
                  : l.t(
                      'Umebakiwa na ujumbe $left leo',
                      '$left messages left today',
                    ),
              textAlign: TextAlign.center,
              style: style(
                left <= 3 ? const Color(0xFFEF6C00) : palette.text,
                FontWeight.w700,
              ),
            ),
          if (_notice.isNotEmpty)
            Text(
              _notice,
              textAlign: TextAlign.center,
              style: style(palette.muted, FontWeight.w500),
            ),
        ],
      ),
    );
  }

  Widget _buildInput(LocaleProvider l) {
    final palette = context.palette;
    final blocked = _limit != null;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: color, width: width),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _inputFocus,
              enabled: !blocked,
              minLines: 1,
              maxLines: 4,
              inputFormatters: [LengthLimitingTextInputFormatter(_maxLength)],
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: blocked
                    ? l.t('Subiri AI irudi…', 'Waiting for the AI to return…')
                    : l.t('Andika ujumbe…', 'Type a message…'),
                filled: true,
                fillColor: palette.card,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 14,
                ),
                prefixIcon: IconButton(
                  tooltip: _emojiOpen
                      ? l.t('Kibodi', 'Keyboard')
                      : l.t('Emoji', 'Emoji'),
                  onPressed: blocked ? null : _toggleEmoji,
                  icon: Icon(
                    _emojiOpen
                        ? Icons.keyboard_rounded
                        : Icons.emoji_emotions_outlined,
                    color: blocked ? palette.border : palette.muted,
                  ),
                ),
                border: border(palette.border),
                enabledBorder: border(palette.border),
                disabledBorder: border(palette.border),
                focusedBorder: border(AppColors.primary, 1.4),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder(
            valueListenable: _input,
            builder: (_, value, _) {
              if (_sending) {
                return IconButton.filled(
                  tooltip: l.t('Simamisha', 'Stop'),
                  onPressed: _stop,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: palette.text,
                    foregroundColor: palette.card,
                  ),
                  icon: const Icon(Icons.stop_rounded),
                );
              }
              final ready =
                  !blocked && !_loading && value.text.trim().isNotEmpty;
              return IconButton.filled(
                tooltip: l.t('Tuma', 'Send'),
                onPressed: ready ? _send : null,
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: palette.border,
                  disabledForegroundColor: palette.muted,
                ),
                icon: const Icon(Icons.send_rounded),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Says why sending is off and counts down to when it is back.
class _LimitCard extends StatelessWidget {
  final AiLimit limit;
  const _LimitCard({required this.limit});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    const amber = Color(0xFFEF6C00);

    final clock = TimeOfDay.fromDateTime(limit.until).format(context);
    final today = DateUtils.isSameDay(limit.until, DateTime.now());
    final left = limit.left + const Duration(milliseconds: 999);
    final h = left.inHours, m = left.inMinutes % 60, s = left.inSeconds % 60;
    final wait = h > 0
        ? l.t('saa $h dk $m', '${h}h ${m}m')
        : m > 0
        ? l.t('dk $m sek $s', '${m}m ${s}s')
        : l.t('sek $s', '${s}s');

    TextStyle style(double size, FontWeight weight, Color color) => TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: 1.35,
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: amber.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Text('⏳', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch (limit.kind) {
                  AiLimitKind.credits => l.t(
                    'Matumizi ya AI yameisha kwa sasa',
                    'AI credits are used up for now',
                  ),
                  AiLimitKind.minute => l.t(
                    'Tupumzike kidogo',
                    'Let’s take a short break',
                  ),
                  AiLimitKind.daily => l.t(
                    'Umemaliza ujumbe wako wa leo',
                    'You have used your messages for today',
                  ),
                }, style: style(13.5, FontWeight.w800, palette.text)),
                const SizedBox(height: 2),
                Text(
                  limit.kind == AiLimitKind.daily
                      ? l.t(
                          'Utapata ujumbe mwingine kesho.',
                          'You will get more tomorrow.',
                        )
                      : today
                      ? l.t(
                          'Unaweza kutuma tena saa $clock.',
                          'You can send again at $clock.',
                        )
                      : l.t(
                          'Unaweza kutuma tena kesho saa $clock.',
                          'You can send again tomorrow at $clock.',
                        ),
                  style: style(12, FontWeight.w500, palette.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(wait, style: style(13, FontWeight.w800, amber)),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final bool onHeader;
  const _Avatar({this.onHeader = false});

  @override
  Widget build(BuildContext context) {
    final size = onHeader ? 38.0 : 34.0;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: onHeader ? Colors.white : context.palette.border,
        ),
      ),
      // The logo file has wide empty edges; enlarge it to fill the circle.
      child: Transform.scale(
        scale: 1.12,
        child: Image.asset(
          'assets/images/image.png',
          cacheWidth: 160,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Moving dots, with words that change the longer the answer takes.
class _Thinking extends StatefulWidget {
  const _Thinking();

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking>
    with SingleTickerProviderStateMixin {
  late final _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();
  late final Timer _timer;
  int _stage = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_stage < 2) setState(() => _stage++);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final label = switch (_stage) {
      0 => l.t('Inafikiri', 'Thinking'),
      1 => l.t('Inaandaa jibu lako', 'Preparing your answer'),
      _ => l.t('Karibu tayari', 'Almost there'),
    };
    return _AiRow(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: _bubbleBox(palette.card, palette.border),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                label,
                key: ValueKey(_stage),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.muted,
                ),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedBuilder(
              animation: _dots,
              builder: (_, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    Transform.translate(
                      offset: Offset(
                        0,
                        -4 *
                            math.max(
                              0.0,
                              math.sin((_dots.value - i * 0.16) * 2 * math.pi),
                            ),
                      ),
                      child: Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

BoxDecoration _bubbleBox(Color color, Color border) => BoxDecoration(
  color: color,
  borderRadius: const BorderRadius.only(
    topLeft: Radius.circular(4),
    topRight: Radius.circular(18),
    bottomLeft: Radius.circular(18),
    bottomRight: Radius.circular(18),
  ),
  border: Border.all(color: border),
);

class _AiRow extends StatelessWidget {
  final Widget child;
  const _AiRow({required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12, right: 28),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Avatar(),
        const SizedBox(width: 8),
        Flexible(child: child),
      ],
    ),
  );
}

class _Bubble extends StatelessWidget {
  final bool mine;
  final String text;
  final bool error;
  final bool canCopy;
  final int rating;
  final ValueChanged<int>? onRate;
  final List<Widget> buttons;
  final VoidCallback? onTap;
  final VoidCallback? onRetry;

  const _Bubble({
    super.key,
    required this.mine,
    required this.text,
    this.error = false,
    this.canCopy = false,
    this.rating = 0,
    this.onRate,
    this.buttons = const [],
    this.onTap,
    this.onRetry,
  });

  Future<void> _copy(BuildContext context) async {
    final l = context.read<LocaleProvider>();
    await Clipboard.setData(
      ClipboardData(text: mine ? text : aiPlainText(text)),
    );
    if (context.mounted) {
      showAppToast(context, l.t('Imenakiliwa', 'Copied'), animate: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final style = TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 14,
      color: mine ? Colors.white : palette.text,
      height: 1.4,
    );

    final Widget bubble;
    if (mine) {
      bubble = Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onLongPress: () => _copy(context),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12, left: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Text(text, style: style),
          ),
        ),
      );
    } else {
      final errorTone = error
          ? (palette.isDark ? const Color(0xFF3A1717) : const Color(0xFFFFEBEE))
          : palette.card;
      bubble = _AiRow(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: onTap,
              onLongPress: canCopy ? () => _copy(context) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: _bubbleBox(errorTone, palette.border),
                child: AiMarkdown(text, style: style),
              ),
            ),
            if (buttons.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
              ),
            if (canCopy)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BubbleAction(
                    icon: Icons.copy_rounded,
                    label: l.t('Nakili', 'Copy'),
                    onTap: () => _copy(context),
                  ),
                  if (onRate != null) ...[
                    _RateButton(
                      icon: rating == 1
                          ? Icons.thumb_up_rounded
                          : Icons.thumb_up_outlined,
                      tooltip: l.t('Jibu zuri', 'Good answer'),
                      color: rating == 1 ? AppColors.success : palette.muted,
                      onTap: () => onRate!(1),
                    ),
                    _RateButton(
                      icon: rating == -1
                          ? Icons.thumb_down_rounded
                          : Icons.thumb_down_outlined,
                      tooltip: l.t('Jibu si sahihi', 'Wrong answer'),
                      color: rating == -1 ? AppColors.error : palette.muted,
                      onTap: () => onRate!(-1),
                    ),
                  ],
                ],
              ),
            if (onRetry != null)
              _BubbleAction(
                icon: Icons.refresh_rounded,
                label: l.t('Jaribu tena', 'Try again'),
                onTap: onRetry!,
              ),
          ],
        ),
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: child,
        ),
      ),
      child: bubble,
    );
  }
}

class _AnswerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _AnswerButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
    ),
    icon: Icon(icon, size: 18),
    label: Text(label),
  );
}

class _RateButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _RateButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
    padding: EdgeInsets.zero,
    icon: Icon(icon, size: 17, color: color),
  );
}

class _BubbleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _BubbleAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final muted = context.palette.muted;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: muted),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
