import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/notifications/alarm_tones.dart';
import '../../core/notifications/local_notifications.dart';
import '../../core/notifications/session_alarms.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/emoji_picker.dart';
import '../../core/widgets/app_feedback.dart';
import '../auth/data/auth_provider.dart';
import '../math_toolkit/presentation/math_common.dart';

const _urgentRed = Color(0xFFD32F2F);

String _two(int n) => n.toString().padLeft(2, '0');
String _formatDate(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} · ${_two(d.hour)}:${_two(d.minute)}';

class NotebookNote {
  final String id;
  final String title;
  final String content;
  final String category;
  final bool pinned;
  final DateTime updated;
  final bool urgent;
  final String emoji;
  final DateTime? alarmAt;
  final bool alarmDaily;
  final String alarmTone;

  const NotebookNote({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.pinned,
    required this.updated,
    this.urgent = false,
    this.emoji = '',
    this.alarmAt,
    this.alarmDaily = false,
    this.alarmTone = 'default',
  });

  NotebookNote copyWith({bool? pinned, String? content}) => NotebookNote(
    id: id,
    title: title,
    content: content ?? this.content,
    category: category,
    pinned: pinned ?? this.pinned,
    updated: updated,
    urgent: urgent,
    emoji: emoji,
    alarmAt: alarmAt,
    alarmDaily: alarmDaily,
    alarmTone: alarmTone,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    'category': category,
    'pinned': pinned,
    'updated': updated.toIso8601String(),
    'urgent': urgent,
    'emoji': emoji,
    'alarmAt': alarmAt?.toIso8601String(),
    'alarmDaily': alarmDaily,
    'alarmTone': alarmTone,
  };

  factory NotebookNote.fromJson(Map<String, dynamic> j) => NotebookNote(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    content: j['content'] as String? ?? '',
    category: j['category'] as String? ?? '',
    pinned: j['pinned'] as bool? ?? false,
    updated: DateTime.tryParse('${j['updated']}') ?? DateTime.now(),
    urgent: j['urgent'] as bool? ?? false,
    emoji: j['emoji'] as String? ?? '',
    alarmAt: j['alarmAt'] == null ? null : DateTime.tryParse('${j['alarmAt']}'),
    alarmDaily: j['alarmDaily'] as bool? ?? false,
    alarmTone: j['alarmTone'] as String? ?? 'default',
  );
}

abstract class NotebookAlarms {
  Future<void> schedule(String owner, NotebookNote note);
  Future<void> cancel(String owner, String noteId);
}

class SystemNotebookAlarms implements NotebookAlarms {
  int _id(String owner, String noteId) {
    var hash = 0x811c9dc5;
    for (final c in utf8.encode('$owner|$noteId')) {
      hash ^= c;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 0x40000000 | (hash & 0x1fffffff);
  }

  @override
  Future<void> schedule(String owner, NotebookNote note) async {
    final at = note.alarmAt;
    if (at == null) return;
    await SessionAlarms.ensureTimezone();
    var when = at;
    final now = DateTime.now();
    if (note.alarmDaily && !when.isAfter(now)) {
      when = DateTime(now.year, now.month, now.day, at.hour, at.minute);
      if (!when.isAfter(now)) {
        when = DateTime(now.year, now.month, now.day + 1, at.hour, at.minute);
      }
    }
    await LocalNotifications.scheduleNotebook(
      id: _id(owner, note.id),
      title: note.emoji.isEmpty ? note.title : '${note.emoji} ${note.title}',
      body: note.content.isEmpty ? 'Reminder from My Notebook' : note.content,
      when: when,
      owner: owner,
      noteId: note.id,
      urgent: note.urgent,
      daily: note.alarmDaily,
      tone: AlarmTone.fromId(note.alarmTone),
    );
  }

  @override
  Future<void> cancel(String owner, String noteId) =>
      LocalNotifications.cancel(_id(owner, noteId));
}

class NotebookStore {
  final String key;
  NotebookStore(this.key);

  static NotebookAlarms alarms = SystemNotebookAlarms();
  static Future<void>? _queue;

  factory NotebookStore.of(BuildContext context) {
    AuthProvider? auth;
    try {
      auth = Provider.of<AuthProvider>(context, listen: false);
    } on ProviderNotFoundException {
      auth = null;
    }
    if (auth == null || !auth.isAuthenticated) {
      return NotebookStore('notebook_v1_local');
    }
    final identity = auth.email.trim().isNotEmpty
        ? auth.email.trim().toLowerCase()
        : auth.userName.trim().toLowerCase();
    return NotebookStore(
      'notebook_v1_${Uri.encodeComponent('${auth.schoolName}|${auth.role.name}|$identity')}',
    );
  }

  Future<List<NotebookNote>> load() async {
    final pending = _queue;
    if (pending != null) await pending;
    final prefs = await SharedPreferences.getInstance();
    return _read(prefs);
  }

  List<NotebookNote> _read(SharedPreferences prefs) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    final list = (jsonDecode(raw) as List)
        .map((e) => NotebookNote.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updated.compareTo(a.updated);
    });
    return list;
  }

  Future<void> _write(SharedPreferences prefs, List<NotebookNote> notes) async {
    final ok = await prefs.setString(
      key,
      jsonEncode(notes.map((n) => n.toJson()).toList()),
    );
    if (!ok) throw Exception('Unable to save notes');
  }

  Future<void> _enqueue(
    Future<void> Function(SharedPreferences prefs, List<NotebookNote> notes)
    change,
  ) {
    Future<void> run() async {
      final prefs = await SharedPreferences.getInstance();
      await change(prefs, _read(prefs));
    }

    final previous = _queue;
    final next = previous == null ? run() : previous.then((_) => run());
    late final Future<void> settled;
    settled = next.catchError((Object _) {}).whenComplete(() {
      if (identical(_queue, settled)) _queue = null;
    });
    _queue = settled;
    return next;
  }

  Future<void> save(NotebookNote note) => _enqueue((prefs, notes) async {
    final index = notes.indexWhere((n) => n.id == note.id);
    final previous = index < 0 ? null : notes[index];
    final alarmChanged =
        previous?.alarmAt != note.alarmAt ||
        (note.alarmAt != null &&
            (previous?.alarmDaily != note.alarmDaily ||
                previous?.alarmTone != note.alarmTone ||
                previous?.title != note.title ||
                previous?.content != note.content ||
                previous?.urgent != note.urgent ||
                previous?.emoji != note.emoji));

    var scheduled = false;
    if (alarmChanged && note.alarmAt != null) {
      if (note.alarmAt!.isAfter(DateTime.now()) || note.alarmDaily) {
        await alarms.schedule(key, note);
        scheduled = true;
      } else if (previous?.alarmAt != note.alarmAt) {
        throw const NotebookAlarmException(
          'Choose an alarm time in the future.',
        );
      }
    }

    if (index >= 0) notes.removeAt(index);
    notes.add(note);
    try {
      await _write(prefs, notes);
    } catch (_) {
      if (scheduled) {
        try {
          await alarms.cancel(key, note.id);
          if (previous?.alarmAt != null &&
              (previous!.alarmAt!.isAfter(DateTime.now()) ||
                  previous.alarmDaily)) {
            await alarms.schedule(key, previous);
          }
        } catch (_) {}
      }
      rethrow;
    }
    if (note.alarmAt == null && previous?.alarmAt != null) {
      try {
        await alarms.cancel(key, note.id);
      } catch (_) {
        notes.removeWhere((n) => n.id == note.id);
        notes.add(previous!);
        await _write(prefs, notes);
        rethrow;
      }
    }
  });

  Future<void> delete(String id) => _enqueue((prefs, notes) async {
    final index = notes.indexWhere((n) => n.id == id);
    if (index < 0) return;
    final note = notes.removeAt(index);
    if (note.alarmAt != null) await alarms.cancel(key, id);
    try {
      await _write(prefs, notes);
    } catch (_) {
      if (note.alarmAt != null &&
          (note.alarmAt!.isAfter(DateTime.now()) || note.alarmDaily)) {
        try {
          await alarms.schedule(key, note);
        } catch (_) {}
      }
      rethrow;
    }
  });
}

Future<void> openNotebookEditor(
  BuildContext context, {
  NotebookNote? note,
  String initialTitle = '',
  String initialContent = '',
  String category = '',
}) {
  final store = NotebookStore.of(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => NotebookEditor(
        store: store,
        note: note,
        initialTitle: initialTitle,
        initialContent: initialContent,
        category: category,
      ),
    ),
  );
}

Future<T?> _sheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext ctx) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ctx.palette.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mathText(ctx, size: 17, weight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: mt(ctx, 'Funga', 'Close'),
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 12),
                child: builder(ctx),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _sheetAction(
  BuildContext ctx, {
  required String value,
  required IconData icon,
  required String label,
  Color? color,
  bool selected = false,
}) {
  final c = color ?? ctx.palette.text;
  return ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    leading: Icon(icon, color: c),
    title: Text(label, style: mathText(ctx, size: 14, color: c)),
    trailing: selected
        ? Icon(Icons.check_rounded, color: mathAccent(ctx), size: 20)
        : null,
    onTap: () => Navigator.pop(ctx, value),
  );
}

List<String> _categoriesOf(List<NotebookNote> notes) {
  final seen = <String>{};
  final result = <String>[];
  for (final n in notes) {
    final c = n.category.trim();
    if (c.isNotEmpty && seen.add(c.toLowerCase())) result.add(c);
  }
  return result;
}

class NotebookScreen extends StatefulWidget {
  const NotebookScreen({super.key});

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen> {
  late final NotebookStore _store;
  final _search = TextEditingController();
  List<NotebookNote> _notes = [];
  bool _loading = true;
  bool _searchOpen = false;
  bool _urgentOnly = false;
  String? _error;
  String? _category;

  @override
  void initState() {
    super.initState();
    _store = NotebookStore.of(context);
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final notes = await _store.load();
      if (mounted) {
        setState(() {
          _notes = notes;
          _loading = false;
          _error = null;
          if (_category != null &&
              !_categoriesOf(notes)
                  .any((c) => c.toLowerCase() == _category!.toLowerCase())) {
            _category = null;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = mt(
            context,
            'Imeshindwa kufungua daftari',
            'Unable to open notebook',
          );
        });
      }
    }
  }

  Future<void> _edit([NotebookNote? note]) async {
    await openNotebookEditor(
      context,
      note: note,
      category: note?.category ?? _category ?? '',
    );
    if (mounted) await _load();
  }

  Future<void> _pin(NotebookNote note) async {
    try {
      await _store.save(note.copyWith(pinned: !note.pinned));
      await _load();
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          mt(context, 'Imeshindwa kuhifadhi', 'Unable to save note'),
          error: true,
        );
      }
    }
  }

  Future<void> _delete(NotebookNote note) async {
    final ok = await confirmAction(
      context,
      sw: 'Ungependa kufuta maelezo haya?',
      en: 'Delete this note?',
    );
    if (!ok) return;
    try {
      await _store.delete(note.id);
      await _load();
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          mt(context, 'Imeshindwa kufuta', 'Unable to delete note'),
          error: true,
        );
      }
    }
  }

  Future<void> _options(NotebookNote note) async {
    final action = await _sheet<String>(
      context,
      title: note.title,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _sheetAction(
            ctx,
            value: 'edit',
            icon: Icons.edit_outlined,
            label: mt(ctx, 'Hariri', 'Edit'),
          ),
          _sheetAction(
            ctx,
            value: 'share',
            icon: Icons.share_outlined,
            label: mt(ctx, 'Shiriki', 'Share'),
          ),
          _sheetAction(
            ctx,
            value: 'pin',
            icon: note.pinned
                ? Icons.push_pin_rounded
                : Icons.push_pin_outlined,
            label: note.pinned
                ? mt(ctx, 'Ondoa kubandika', 'Unpin')
                : mt(ctx, 'Bandika', 'Pin'),
          ),
          _sheetAction(
            ctx,
            value: 'delete',
            icon: Icons.delete_outline_rounded,
            label: mt(ctx, 'Futa', 'Delete'),
            color: _urgentRed,
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await _edit(note);
      case 'pin':
        await _pin(note);
      case 'delete':
        await _delete(note);
      case 'share':
        await SharePlus.instance.share(
          ShareParams(
            text:
                '${note.emoji.isEmpty ? '' : '${note.emoji} '}${note.title}\n\n${note.content}',
            sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
          ),
        );
    }
  }

  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    Color? color,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: color ?? AppColors.primary,
        backgroundColor: p.chip,
        side: BorderSide.none,
        labelStyle: mathText(
          context,
          size: 12,
          color: selected ? Colors.white : (color ?? p.text),
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _search.text.trim().toLowerCase();
    final categories = _categoriesOf(_notes);
    final notes = _notes.where((n) {
      return (_category == null ||
              n.category.trim().toLowerCase() == _category!.toLowerCase()) &&
          (!_urgentOnly || n.urgent) &&
          (q.isEmpty ||
              n.title.toLowerCase().contains(q) ||
              n.content.toLowerCase().contains(q) ||
              n.category.toLowerCase().contains(q));
    }).toList();

    return MathPage(
      title: mt(context, 'Daftari langu', 'My Notebook'),
      subtitle: mt(
        context,
        'Imehifadhiwa kwenye simu hii',
        'Saved on this device',
      ),
      actions: [
        MathSearchAction(
          open: _searchOpen,
          onPressed: () => setState(() {
            _searchOpen = !_searchOpen;
            if (!_searchOpen) {
              _search.clear();
              FocusScope.of(context).unfocus();
            }
          }),
        ),
      ],
      children: [
        if (_searchOpen)
          MathSearchField(
            controller: _search,
            hint: mt(context, 'Tafuta maelezo', 'Search notes'),
            onChanged: (_) => setState(() {}),
          ),
        FilledButton.icon(
          onPressed: () => _edit(),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.add_rounded),
          label: Text(mt(context, 'Andika maelezo mapya', 'New note')),
        ),
        const SizedBox(height: 14),
        if (categories.isNotEmpty || _notes.any((n) => n.urgent)) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(
                  mt(context, 'Zote', 'All'),
                  _category == null && !_urgentOnly,
                  () => setState(() {
                    _category = null;
                    _urgentOnly = false;
                  }),
                ),
                for (final c in categories)
                  _chip(
                    c,
                    _category?.toLowerCase() == c.toLowerCase(),
                    () => setState(() => _category = c),
                  ),
                if (_notes.any((n) => n.urgent) || _urgentOnly)
                  _chip(
                    mt(context, 'Ya dharura', 'Urgent'),
                    _urgentOnly,
                    () => setState(() => _urgentOnly = !_urgentOnly),
                    color: _urgentRed,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          MathResult(error: _error)
        else if (notes.isEmpty)
          MathCard(
            children: [
              const SizedBox(height: 24),
              Icon(Icons.edit_note_rounded, size: 52, color: p.muted),
              const SizedBox(height: 12),
              Text(
                _notes.isEmpty
                    ? mt(context, 'Bado hujaandika maelezo', 'No notes yet')
                    : mt(
                        context,
                        'Hakuna maelezo yaliyopatikana',
                        'No notes found',
                      ),
                textAlign: TextAlign.center,
                style: mathText(context, size: 15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
            ],
          )
        else
          for (final note in notes) _noteCard(note),
      ],
    );
  }

  Widget _noteCard(NotebookNote note) {
    final p = context.palette;
    final red = p.isDark ? const Color(0xFFFF6B6B) : _urgentRed;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: note.urgent
            ? Color.alphaBlend(_urgentRed.withValues(alpha: 0.09), p.card)
            : p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: note.urgent ? red : p.border,
          width: note.urgent ? 1.2 : 0.8,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _edit(note),
          onLongPress: () => _options(note),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (note.emoji.isNotEmpty) ...[
                      Text(note.emoji, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        note.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mathText(
                          context,
                          size: 15,
                          weight: FontWeight.w700,
                          color: note.urgent ? red : p.text,
                        ),
                      ),
                    ),
                    if (note.pinned)
                      Icon(
                        Icons.push_pin_rounded,
                        size: 16,
                        color: mathAccent(context),
                      ),
                    IconButton(
                      tooltip: mt(context, 'Chaguo zaidi', 'More options'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _options(note),
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
                if (note.content.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 10),
                    child: Text(
                      note.content,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: mathText(
                        context,
                        size: 13,
                        weight: FontWeight.w500,
                        color: p.text,
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (note.urgent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _urgentRed,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          mt(context, 'Ya dharura', 'Urgent'),
                          style: mathText(
                            context,
                            size: 10.5,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    Text(
                      '${note.category.isEmpty ? '' : '${note.category} · '}${_formatDate(note.updated)}',
                      style: mathText(
                        context,
                        size: 11,
                        weight: FontWeight.w500,
                        color: p.muted,
                      ),
                    ),
                    if (note.alarmAt != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.alarm_rounded,
                            size: 14,
                            color: note.urgent ? red : p.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            note.alarmDaily
                                ? '${mt(context, 'Kila siku', 'Daily')} ${_two(note.alarmAt!.hour)}:${_two(note.alarmAt!.minute)}'
                                : _formatDate(note.alarmAt!),
                            style: mathText(
                              context,
                              size: 11,
                              color: note.urgent ? red : p.muted,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _ListStyle {
  bullet,
  dash,
  arrow,
  star,
  numbered,
  lettered,
  roman,
  check,
  none,
}

final _listPrefix = RegExp(
  r'^(\s*)(?:[•–→★☐☑]|(\d+)\.|([a-z])\.|([ivxlcdm]+)\)|-)\s',
);

String _roman(int n) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const symbols = [
    'm',
    'cm',
    'd',
    'cd',
    'c',
    'xc',
    'l',
    'xl',
    'x',
    'ix',
    'v',
    'iv',
    'i',
  ];
  var rest = n;
  final out = StringBuffer();
  for (var i = 0; i < values.length; i++) {
    while (rest >= values[i]) {
      out.write(symbols[i]);
      rest -= values[i];
    }
  }
  return out.toString();
}

String _listMarker(_ListStyle style, int index) => switch (style) {
  _ListStyle.bullet => '• ',
  _ListStyle.dash => '– ',
  _ListStyle.arrow => '→ ',
  _ListStyle.star => '★ ',
  _ListStyle.numbered => '${index + 1}. ',
  _ListStyle.lettered =>
    index < 26 ? '${String.fromCharCode(97 + index)}. ' : '${index + 1}. ',
  _ListStyle.roman => '${_roman(index + 1)}) ',
  _ListStyle.check => '☐ ',
  _ListStyle.none => '',
};

class NotebookEditor extends StatefulWidget {
  final NotebookStore store;
  final NotebookNote? note;
  final String initialTitle;
  final String initialContent;
  final String category;

  const NotebookEditor({
    super.key,
    required this.store,
    this.note,
    this.initialTitle = '',
    this.initialContent = '',
    this.category = '',
  });

  @override
  State<NotebookEditor> createState() => _NotebookEditorState();
}

class _NotebookEditorState extends State<NotebookEditor> {
  late final TextEditingController _title;
  late final TextEditingController _content;
  late final TextEditingController _category;
  final _contentFocus = FocusNode();
  late bool _pinned;
  late bool _urgent;
  late String _emoji;
  DateTime? _alarmAt;
  late bool _alarmDaily;
  late String _alarmTone;
  late String _previousContent;
  bool _saving = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _title = TextEditingController(text: n?.title ?? widget.initialTitle);
    _content = TextEditingController(text: n?.content ?? widget.initialContent);
    _category = TextEditingController(text: n?.category ?? widget.category);
    _pinned = n?.pinned ?? false;
    _urgent = n?.urgent ?? false;
    _emoji = n?.emoji ?? '';
    _alarmAt = n?.alarmAt;
    _alarmDaily = n?.alarmDaily ?? false;
    _alarmTone = n?.alarmTone ?? 'default';
    _previousContent = _content.text;
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _category.dispose();
    _contentFocus.dispose();
    super.dispose();
  }

  bool get _dirty {
    final n = widget.note;
    return _title.text != (n?.title ?? widget.initialTitle) ||
        _content.text != (n?.content ?? widget.initialContent) ||
        _category.text != (n?.category ?? widget.category) ||
        _pinned != (n?.pinned ?? false) ||
        _urgent != (n?.urgent ?? false) ||
        _emoji != (n?.emoji ?? '') ||
        _alarmAt != n?.alarmAt ||
        _alarmDaily != (n?.alarmDaily ?? false) ||
        _alarmTone != (n?.alarmTone ?? 'default');
  }

  void _error(String message) => showAppToast(context, message, error: true);

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    final content = _content.text.trim();
    if (title.isEmpty && content.isEmpty) {
      _error(
        mt(context, 'Andika kichwa au maelezo', 'Write a title or some notes'),
      );
      return;
    }
    if (_alarmAt != null &&
        !_alarmDaily &&
        !_alarmAt!.isAfter(DateTime.now()) &&
        _alarmAt != widget.note?.alarmAt) {
      _error(
        mt(
          context,
          'Chagua muda wa kengele ujao',
          'Choose an alarm time in the future.',
        ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await confirmAction(
      context,
      sw: 'Ungependa kuhifadhi maelezo haya?',
      en: 'Save this note?',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      var category = _category.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (category.isNotEmpty) {
        final existing = _categoriesOf(await widget.store.load());
        for (final c in existing) {
          if (c.toLowerCase() == category.toLowerCase()) {
            category = c;
            break;
          }
        }
      }
      if (!mounted) return;
      await widget.store.save(
        NotebookNote(
          id: widget.note?.id ?? const Uuid().v4(),
          title: title.isEmpty ? mt(context, 'Bila kichwa', 'Untitled') : title,
          content: content,
          category: category,
          pinned: _pinned,
          updated: DateTime.now(),
          urgent: _urgent,
          emoji: _emoji,
          alarmAt: _alarmAt,
          alarmDaily: _alarmAt != null && _alarmDaily,
          alarmTone: _alarmTone,
        ),
      );
      if (!mounted) return;
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _error(
          e is NotebookAlarmException
              ? e.message
              : mt(
                  context,
                  'Imeshindwa kuhifadhi maelezo',
                  'Unable to save note',
                ),
        );
      }
    }
  }

  Future<void> _leave() async {
    final discard = await showAppConfirm(
      context,
      title: mt(context, 'Mabadiliko hayajahifadhiwa', 'Unsaved changes'),
      message: mt(
        context,
        'Ungependa kuondoka bila kuhifadhi?',
        'Leave without saving your changes?',
      ),
      confirmLabel: mt(context, 'Ondoka', 'Discard'),
      cancelLabel: mt(context, 'Endelea', 'Keep editing'),
    );
    if (discard && mounted) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  void _setContent(String text, int cursor) {
    _content.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
    _previousContent = text;
    setState(() {});
  }

  void _onContentChanged(String value) {
    final previous = _previousContent;
    _previousContent = value;
    final cursor = _content.selection.baseOffset;
    if (value.length == previous.length + 1 &&
        cursor > 0 &&
        cursor <= value.length &&
        value[cursor - 1] == '\n' &&
        value.replaceRange(cursor - 1, cursor, '') == previous) {
      final lineEnd = cursor - 1;
      final lineStart = lineEnd == 0
          ? 0
          : value.lastIndexOf('\n', lineEnd - 1) + 1;
      final line = value.substring(lineStart, lineEnd);
      final match = _listPrefix.firstMatch(line);
      if (match != null) {
        final prefix = match.group(0)!;
        if (line.length == prefix.length) {
          _setContent(value.replaceRange(lineStart, cursor, ''), lineStart);
          return;
        }
        final indent = match.group(1)!;
        final marker = prefix.substring(indent.length);
        String next;
        if (match.group(2) != null) {
          next = '${(int.tryParse(match.group(2)!) ?? 0) + 1}. ';
        } else if (match.group(3) != null) {
          final code = match.group(3)!.codeUnitAt(0);
          next = code < 122 ? '${String.fromCharCode(code + 1)}. ' : 'a. ';
        } else if (match.group(4) != null) {
          final roman = match.group(4)!;
          var index = 1;
          while (index < 200 && _roman(index) != roman) {
            index++;
          }
          next = '${_roman(index + 1)}) ';
        } else if (marker.startsWith('☑')) {
          next = '☐ ';
        } else {
          next = marker;
        }
        final insertion = '$indent$next';
        _setContent(
          value.replaceRange(cursor, cursor, insertion),
          cursor + insertion.length,
        );
        return;
      }
    }
    setState(() {});
  }

  Future<void> _chooseList() async {
    FocusScope.of(context).unfocus();
    final options = <(_ListStyle, IconData, String)>[
      (_ListStyle.bullet, Icons.circle, mt(context, 'Vitone', 'Bullet points')),
      (_ListStyle.dash, Icons.remove_rounded, mt(context, 'Mistari', 'Dashes')),
      (
        _ListStyle.numbered,
        Icons.format_list_numbered_rounded,
        mt(context, 'Namba', 'Numbered list'),
      ),
      (
        _ListStyle.lettered,
        Icons.sort_by_alpha_rounded,
        mt(context, 'Herufi', 'Lettered list'),
      ),
      (
        _ListStyle.roman,
        Icons.looks_one_outlined,
        mt(context, 'Namba za Kirumi', 'Roman numerals'),
      ),
      (
        _ListStyle.check,
        Icons.check_box_outlined,
        mt(context, 'Orodha ya kazi', 'Checklist'),
      ),
      (
        _ListStyle.arrow,
        Icons.arrow_forward_rounded,
        mt(context, 'Mishale', 'Arrows'),
      ),
      (
        _ListStyle.star,
        Icons.star_border_rounded,
        mt(context, 'Nyota', 'Stars'),
      ),
      (
        _ListStyle.none,
        Icons.format_clear_rounded,
        mt(context, 'Ondoa orodha', 'Remove list formatting'),
      ),
    ];
    final picked = await _sheet<String>(
      context,
      title: mt(context, 'Chagua aina ya orodha', 'Choose a list style'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(o.$2, size: o.$1 == _ListStyle.bullet ? 12 : 22),
              title: Text(o.$3, style: mathText(ctx, size: 14)),
              trailing: o.$1 == _ListStyle.none
                  ? null
                  : Text(
                      '${_listMarker(o.$1, 0)}  ${_listMarker(o.$1, 1)}',
                      style: mathText(ctx, size: 13, color: ctx.palette.muted),
                    ),
              onTap: () => Navigator.pop(ctx, o.$1.name),
            ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    _applyList(_ListStyle.values.byName(picked));
  }

  void _applyList(_ListStyle style) {
    final text = _content.text;
    final selection = _content.selection;
    var start = selection.isValid ? selection.start : text.length;
    var end = selection.isValid ? selection.end : text.length;
    if (end > start && end > 0 && text[end - 1] == '\n') end--;
    start = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final nextBreak = text.indexOf('\n', end);
    end = nextBreak < 0 ? text.length : nextBreak;
    final lines = text.substring(start, end).split('\n');
    var index = 0;
    final formatted = <String>[];
    for (final line in lines) {
      final match = _listPrefix.firstMatch(line);
      final indent = match?.group(1) ?? '';
      final body = match == null ? line : line.substring(match.end);
      if (lines.length > 1 && line.trim().isEmpty) {
        formatted.add(line);
        continue;
      }
      var marker = _listMarker(style, index++);
      if (style == _ListStyle.check &&
          match != null &&
          match.group(0)!.trim() == '☑') {
        marker = '☑ ';
      }
      formatted.add('$indent$marker$body');
    }
    final replacement = formatted.join('\n');
    _setContent(
      text.replaceRange(start, end, replacement),
      start + replacement.length,
    );
    _contentFocus.requestFocus();
  }

  List<int> get _checklistLines {
    final lines = _content.text.split('\n');
    return [
      for (var i = 0; i < lines.length; i++)
        if (RegExp(r'^\s*[☐☑]\s').hasMatch(lines[i])) i,
    ];
  }

  void _toggleCheck(int lineIndex) {
    final lines = _content.text.split('\n');
    final line = lines[lineIndex];
    final checked = line.trimLeft().startsWith('☑');
    lines[lineIndex] = checked
        ? line.replaceFirst('☑', '☐')
        : line.replaceFirst('☐', '☑');
    final text = lines.join('\n');
    final cursor = _content.selection.baseOffset;
    _setContent(text, cursor < 0 ? text.length : cursor.clamp(0, text.length));
  }

  Future<String?> _pickEmoji({required bool cover}) {
    FocusScope.of(context).unfocus();
    return _sheet<String>(
      context,
      title: cover
          ? mt(context, 'Emoji ya maelezo', 'Note emoji')
          : mt(context, 'Ongeza emoji', 'Add emoji'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmojiPicker(onPick: (emoji) => Navigator.pop(ctx, emoji)),
          if (cover && _emoji.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: Text(mt(ctx, 'Ondoa emoji', 'Remove emoji')),
            ),
        ],
      ),
    );
  }
  Future<void> _insertEmoji() async {
    final emoji = await _pickEmoji(cover: false);
    if (!mounted || emoji == null) return;
    final text = _content.text;
    final selection = _content.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    _setContent(text.replaceRange(start, end, emoji), start + emoji.length);
  }

  Future<void> _pickAlarm({bool enable = false}) async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final initial = _alarmAt != null && _alarmAt!.isAfter(now)
        ? _alarmAt!
        : now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final chosen = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!chosen.isAfter(DateTime.now())) {
      _error(
        mt(
          context,
          'Chagua muda wa kengele ujao',
          'Choose an alarm time in the future.',
        ),
      );
      return;
    }
    setState(() => _alarmAt = chosen);
  }

  Future<void> _pickTone() async {
    final picked = await _sheet<String>(
      context,
      title: mt(context, 'Sauti ya kengele', 'Alarm sound'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tone in AlarmTone.values)
            _sheetAction(
              ctx,
              value: tone.id,
              icon: Icons.music_note_rounded,
              label: mt(ctx, tone.labelSw, tone.labelEn),
              selected: tone.id == _alarmTone,
            ),
        ],
      ),
    );
    if (mounted && picked != null) setState(() => _alarmTone = picked);
  }

  Widget _priority(bool urgent) {
    final selected = _urgent == urgent;
    final color = urgent ? _urgentRed : AppColors.primary;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _urgent = urgent),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? color : context.palette.chip,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                urgent ? Icons.priority_high_rounded : Icons.notes_rounded,
                size: 17,
                color: selected ? Colors.white : context.palette.text,
              ),
              const SizedBox(width: 6),
              Text(
                urgent
                    ? mt(context, 'Ya dharura', 'Urgent')
                    : mt(context, 'Kawaida', 'Normal'),
                style: mathText(
                  context,
                  size: 13,
                  color: selected ? Colors.white : context.palette.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final words = _content.text.trim().isEmpty
        ? 0
        : _content.text.trim().split(RegExp(r'\s+')).length;
    final checks = _checklistLines;
    final lines = _content.text.split('\n');
    return PopScope(
      canPop: _allowPop || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _leave();
      },
      child: MathPage(
        onBack: () {
          if (_saving) return;
          if (_dirty) {
            _leave();
          } else {
            Navigator.of(context).pop();
          }
        },
        title: widget.note == null
            ? mt(context, 'Maelezo mapya', 'New note')
            : mt(context, 'Hariri maelezo', 'Edit note'),
        actions: [
          IconButton(
            tooltip: _pinned
                ? mt(context, 'Ondoa kubandika', 'Unpin')
                : mt(context, 'Bandika', 'Pin'),
            onPressed: () => setState(() => _pinned = !_pinned),
            icon: Icon(
              _pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: Colors.white,
            ),
          ),
        ],
        children: [
          MathCard(
            children: [
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final emoji = await _pickEmoji(cover: true);
                      if (mounted && emoji != null) {
                        setState(() => _emoji = emoji);
                      }
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.chip,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _emoji.isEmpty
                          ? Icon(
                              Icons.add_reaction_outlined,
                              color: p.muted,
                              size: 23,
                            )
                          : Text(_emoji, style: const TextStyle(fontSize: 25)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('note-title'),
                      controller: _title,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.sentences,
                      style: mathText(
                        context,
                        size: 20,
                        weight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        hintText: mt(context, 'Kichwa', 'Title'),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ],
              ),
              Divider(color: p.border),
              TextField(
                key: const ValueKey('note-content'),
                controller: _content,
                focusNode: _contentFocus,
                onChanged: _onContentChanged,
                minLines: 8,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: mathText(context, size: 14, weight: FontWeight.w500),
                decoration: InputDecoration(
                  hintText: mt(context, 'Anza kuandika…', 'Start writing…'),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: _chooseList,
                    icon: const Icon(
                      Icons.format_list_bulleted_rounded,
                      size: 18,
                    ),
                    label: Text(mt(context, 'Orodha', 'Lists')),
                  ),
                  TextButton.icon(
                    onPressed: _insertEmoji,
                    icon: const Icon(Icons.emoji_emotions_outlined, size: 18),
                    label: const Text('Emoji'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '$words ${mt(context, 'maneno', words == 1 ? 'word' : 'words')}',
                      style: mathText(context, size: 11, color: p.muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (checks.isNotEmpty)
            MathCard(
              title: mt(context, 'Orodha ya kazi', 'Checklist'),
              children: [
                for (final i in checks)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: AppColors.primary,
                    value: lines[i].trimLeft().startsWith('☑'),
                    onChanged: (_) => _toggleCheck(i),
                    title: Text(
                      lines[i].trimLeft().substring(1).trim(),
                      style: mathText(context, size: 13).copyWith(
                        decoration: lines[i].trimLeft().startsWith('☑')
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          MathCard(
            title: mt(context, 'Maelezo ya ziada', 'Details'),
            children: [
              Text(
                mt(context, 'Hali', 'Priority'),
                style: mathText(context, size: 12, color: p.muted),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _priority(false),
                  const SizedBox(width: 8),
                  _priority(true),
                ],
              ),
              const SizedBox(height: 8),
              Divider(color: p.border),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primary,
                secondary: Icon(
                  _alarmAt == null
                      ? Icons.alarm_off_rounded
                      : Icons.alarm_on_rounded,
                  color: _alarmAt == null ? p.muted : mathAccent(context),
                ),
                title: Text(
                  mt(
                    context,
                    'Nikumbushe kwa kengele',
                    'Alert me with an alarm',
                  ),
                  style: mathText(context, size: 14),
                ),
                subtitle: _alarmAt == null
                    ? Text(
                        mt(context, 'Kengele imezimwa', 'Alarm off'),
                        style: mathText(context, size: 12, color: p.muted),
                      )
                    : null,
                value: _alarmAt != null,
                onChanged: (on) {
                  if (on) {
                    _pickAlarm();
                  } else {
                    setState(() {
                      _alarmAt = null;
                      _alarmDaily = false;
                    });
                  }
                },
              ),
              if (_alarmAt != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_rounded),
                  title: Text(
                    _formatDate(_alarmAt!),
                    style: mathText(context, size: 13.5),
                  ),
                  trailing: const Icon(Icons.edit_calendar_outlined, size: 20),
                  onTap: _pickAlarm,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.music_note_rounded),
                  title: Text(
                    mt(
                      context,
                      AlarmTone.fromId(_alarmTone).labelSw,
                      AlarmTone.fromId(_alarmTone).labelEn,
                    ),
                    style: mathText(context, size: 13.5),
                  ),
                  trailing: const Icon(Icons.keyboard_arrow_down_rounded),
                  onTap: _pickTone,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.primary,
                  secondary: const Icon(Icons.repeat_rounded),
                  title: Text(
                    mt(context, 'Rudia kila siku', 'Repeat daily'),
                    style: mathText(context, size: 13.5),
                  ),
                  value: _alarmDaily,
                  onChanged: (v) => setState(() => _alarmDaily = v),
                ),
              ],
            ],
          ),
          MathButton(
            label: _saving
                ? mt(context, 'Inahifadhi…', 'Saving…')
                : mt(context, 'Hifadhi', 'Save note'),
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
