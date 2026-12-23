import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _blue = Color(0xFF1565C0);
const _maxBytes = 50 * 1024 * 1024; // 50 MB

String _cleanClassLabel(String raw) {
  final cls = raw.trim();
  if (cls.isEmpty) return cls;
  final parts = cls.split(RegExp(r'\s*[-–]\s*'));
  if (parts.length == 2) {
    final a = parts[0].trim();
    final b = parts[1].trim();
    if (b.toLowerCase().startsWith(a.toLowerCase()) ||
        b.toLowerCase().contains(a.toLowerCase())) {
      return b;
    }
  }
  return cls;
}

String _subjectTitle(Map<String, dynamic> sub) {
  final name = s(sub['subject_name']).isNotEmpty
      ? s(sub['subject_name'])
      : s(sub['subject']);
  var cls = s(sub['class_label']);
  if (cls.isEmpty) {
    cls = [
      s(sub['class_name']),
      s(sub['subclass_name']),
    ].where((e) => e.isNotEmpty).join(' ');
  }
  cls = _cleanClassLabel(cls);
  if (name.isNotEmpty && cls.toLowerCase().startsWith(name.toLowerCase())) {
    final rest =
        cls.substring(name.length).replaceFirst(RegExp(r'^[\s·\-–]+'), '');
    if (rest.isEmpty) return name;
    return '$name · $rest';
  }
  if (name.isEmpty) return cls;
  if (cls.isEmpty) return name;
  return '$name · $cls';
}

int? _classSubjectId(Map<String, dynamic>? m) =>
    asInt(m?['class_subjectID'] ?? m?['class_subject_id']);

int? _noteId(Map<String, dynamic> note) =>
    asInt(note['noteID'] ?? note['note_id'] ?? note['id']);

String _noteTitle(Map<String, dynamic> note) {
  final t = s(note['title']);
  final file = s(note['original_filename']);
  if (t.isNotEmpty && t != file) return t;
  if (t.isNotEmpty) return t;
  final subject = s(note['_subject_label']);
  if (subject.isNotEmpty) return subject;
  return 'Note';
}

String _noteSubtitle(Map<String, dynamic> note) {
  final subject = s(note['_subject_label']);
  final kind = s(note['file_kind']);
  return [
    if (subject.isNotEmpty) subject,
    if (kind.isNotEmpty) kind,
  ].join(' · ');
}

/// Teacher Notes or Past Papers — same UX as Home Package.
class TeacherSubjectNotesScreen extends StatefulWidget {
  final String kind; // `note` | `past_paper`

  const TeacherSubjectNotesScreen({super.key, this.kind = 'note'});

  const TeacherSubjectNotesScreen.pastPapers({super.key})
      : kind = 'past_paper';

  bool get isPastPaper => kind == 'past_paper';

  @override
  State<TeacherSubjectNotesScreen> createState() =>
      _TeacherSubjectNotesScreenState();
}

class _TeacherSubjectNotesScreenState extends State<TeacherSubjectNotesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _subjects = const [];
  List<Map<String, dynamic>> _notes = const [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _query = '';
        _searchCtrl.clear();
      }
    });
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _notes;
    return _notes.where((n) {
      final hay = [
        _noteTitle(n),
        _noteSubtitle(n),
        s(n['_subject_label']),
        s(n['title']),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<TeacherApi>();
      final res = await api.subjectNoteSubjects(kind: widget.kind);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final subjects = asMaps(data['subjects']).isNotEmpty
          ? asMaps(data['subjects'])
          : asMaps(res['subjects']);

      final rows = await Future.wait(
        subjects.map((sub) async {
          final id = _classSubjectId(sub);
          if (id == null) return <Map<String, dynamic>>[];
          try {
            final nr = await api.subjectNotes(id, kind: widget.kind);
            if (nr['success'] == false) return <Map<String, dynamic>>[];
            final ndata = asMap(nr['data'] ?? nr);
            final raw = asMaps(ndata['notes']).isNotEmpty
                ? asMaps(ndata['notes'])
                : asMaps(nr['notes']);
            // Keep Notes and Past Papers lists separate.
            final list = raw.where((n) {
              final k = s(n['kind']);
              if (widget.kind == 'past_paper') {
                return k.isEmpty || k == 'past_paper';
              }
              return k.isEmpty || k == 'note';
            }).toList();
            final apply = ndata['apply_to_all_available'] == true ||
                nr['apply_to_all_available'] == true;
            final streamsLabel = s(
              ndata['streams_label'] ?? nr['streams_label'],
            );
            return [
              for (final n in list)
                {
                  ...n,
                  '_subject': {
                    ...sub,
                    '_apply_to_all_available': apply,
                    '_streams_label': streamsLabel,
                  },
                  '_subject_label': _subjectTitle(sub),
                  '_apply_to_all_available': apply,
                  '_streams_label': streamsLabel,
                },
            ];
          } catch (_) {
            return <Map<String, dynamic>>[];
          }
        }),
      );

      final flat = <Map<String, dynamic>>[
        for (final chunk in rows) ...chunk,
      ];
      flat.sort((a, b) {
        final aa = s(a['created_at']);
        final bb = s(b['created_at']);
        return bb.compareTo(aa);
      });

      // Enrich subjects with apply_to_all from first successful notes fetch.
      final enriched = <Map<String, dynamic>>[];
      for (final sub in subjects) {
        final id = _classSubjectId(sub);
        Map<String, dynamic> extra = sub;
        for (final n in flat) {
          if (_classSubjectId(asMap(n['_subject'])) == id) {
            extra = {
              ...sub,
              '_apply_to_all_available': n['_apply_to_all_available'] == true,
              '_streams_label': s(n['_streams_label']),
            };
            break;
          }
        }
        enriched.add(extra);
      }

      if (!mounted) return;
      setState(() {
        _subjects = enriched;
        _notes = flat;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _openUpload({Map<String, dynamic>? existing}) async {
    final l = context.read<LocaleProvider>();
    if (_subjects.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna masomo.', 'No subjects available.'),
        error: true,
      );
      return;
    }
    final msg = await showSubjectNoteUploadSheet(
      context: context,
      subjects: _subjects,
      kind: widget.kind,
      existing: existing,
    );
    if (!mounted) return;
    if (msg != null && msg.isNotEmpty) {
      showAppToast(context, msg);
      await _reload();
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> note) async {
    final l = context.read<LocaleProvider>();
    final id = _noteId(note);
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          widget.isPastPaper
              ? l.t('Futa past paper?', 'Delete past paper?')
              : l.t('Futa note?', 'Delete note?'),
        ),
        content: Text(
          _noteTitle(note).isEmpty
              ? l.t('Hatua hii haiwezi kutenduliwa.', 'This cannot be undone.')
              : _noteTitle(note),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('Ghairi', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('Futa', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await context.read<TeacherApi>().deleteSubjectNote(
            id,
            kind: widget.kind,
          );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imefutwa', 'Deleted')));
      await _reload();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  String get _fileBase =>
      widget.isPastPaper ? '/past-papers' : '/subject-notes';

  Future<void> _noteActions(Map<String, dynamic> note) async {
    final l = context.read<LocaleProvider>();
    final id = _noteId(note);
    if (id == null) return;
    final canManage = note['can_manage'] != false;
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).padding.bottom;
        final palette = context.palette;
        return Container(
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Text(
                  _noteTitle(note).toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: palette.muted,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: const Icon(Icons.visibility_rounded),
                title: Text(l.t('Angalia', 'View')),
                onTap: () => Navigator.pop(ctx, 'view'),
              ),
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: Text(l.t('Pakua', 'Download')),
                onTap: () => Navigator.pop(ctx, 'download'),
              ),
              if (canManage) ...[
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: Text(l.t('Hariri', 'Edit')),
                  onTap: () => Navigator.pop(ctx, 'edit'),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.error,
                  ),
                  title: Text(
                    l.t('Futa', 'Delete'),
                    style: const TextStyle(color: AppColors.error),
                  ),
                  onTap: () => Navigator.pop(ctx, 'delete'),
                ),
              ],
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'view':
        viewFileInApp(
          context,
          '$_fileBase/$id/view',
          title: _noteTitle(note),
          filename: s(note['original_filename']).isEmpty
              ? (widget.isPastPaper ? 'past-paper' : 'note')
              : s(note['original_filename']),
        );
      case 'download':
        downloadAndOpen(
          context,
          '$_fileBase/$id/download',
          filename: s(note['original_filename']).isEmpty
              ? (widget.isPastPaper ? 'past-paper' : 'note')
              : s(note['original_filename']),
        );
      case 'edit':
        await _openUpload(existing: note);
      case 'delete':
        await _confirmDelete(note);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final filtered = _filtered;
    final accent = widget.isPastPaper ? _blue : _orange;
    final screenTitle = widget.isPastPaper
        ? l.t('Past Papers', 'Past Papers')
        : l.t('Notes', 'Notes');
    final screenSubtitle = widget.isPastPaper
        ? l.t('Karatasi zilizopakiwa', 'Uploaded past papers')
        : l.t('Maelezo yaliyopakiwa', 'Uploaded notes');

    Widget listBody;
    if (_loading) {
      listBody = const SkeletonList();
    } else if (_error != null && _notes.isEmpty) {
      listBody = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _reload,
      );
    } else if (_notes.isEmpty) {
      listBody = AppEmptyState(
        title: widget.isPastPaper
            ? l.t('Hakuna past papers', 'No past papers yet')
            : l.t('Hakuna notes', 'No notes yet'),
        subtitle: widget.isPastPaper
            ? l.t(
                'Pakia past paper kwa somo lako.',
                'Upload a past paper for your subject.',
              )
            : l.t(
                'Pakia note kwa somo lako.',
                'Upload a note for your subject.',
              ),
        actionLabel: l.t('Pakia', 'Upload'),
        onAction: () => _openUpload(),
      );
    } else if (filtered.isEmpty) {
      listBody = AppEmptyState(
        title: l.t('Hakuna matokeo', 'No matches'),
        subtitle: l.t(
          'Jaribu neno lingine la kutafuta.',
          'Try a different search term.',
        ),
      );
    } else {
      listBody = RefreshIndicator(
        onRefresh: _reload,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          itemCount: filtered.length,
          itemBuilder: (context, i) {
            final n = filtered[i];
            return Padding(
              padding:
                  EdgeInsets.only(bottom: i == filtered.length - 1 ? 0 : 10),
              child: _NoteCard(
                title: _noteTitle(n),
                subtitle: _noteSubtitle(n),
                status: l.t('Inapatikana', 'Available'),
                accent: accent,
                onMenu: () => _noteActions(n),
              ),
            );
          },
        ),
      );
    }

    final body = Column(
      children: [
        if (_searchOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l.t(
                  'Tafuta kichwa au somo…',
                  'Search title or subject…',
                ),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.clear_rounded),
                      ),
                filled: true,
                fillColor: palette.chip,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        Expanded(child: listBody),
      ],
    );

    return AppScreenScaffold(
      title: screenTitle,
      subtitle: screenSubtitle,
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _notes.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : () => _openUpload(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.upload_file_rounded, color: Colors.white),
        label: Text(
          l.t('Pakia', 'Upload'),
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      body: body,
    );
  }
}

class _NoteCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String status;
  final Color accent;
  final VoidCallback onMenu;

  const _NoteCard({
    required this.title,
    required this.subtitle,
    required this.status,
    required this.accent,
    required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      onTap: onMenu,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border, width: 0.8),
          boxShadow: palette.isDark
              ? const []
              : const [
                  BoxShadow(
                    color: Color(0x0A101828),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.description_rounded, color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                      height: 1.2,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                        height: 1.2,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 14,
                        color: _green,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _green,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onMenu,
              icon: const Icon(Icons.more_vert_rounded),
              color: palette.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadRow {
  final TextEditingController title;
  PlatformFile? file;
  String? fileError;
  final String? existingFilename;

  _UploadRow({String? initialTitle, this.existingFilename})
      : title = TextEditingController(text: initialTitle ?? '');

  void dispose() => title.dispose();
}

String? _validatePickedFile(PlatformFile picked, LocaleProvider l) {
  if (picked.size <= 0) {
    return l.t('Faili si sahihi.', 'Invalid file.');
  }
  if (picked.size > _maxBytes) {
    final mb = (picked.size / (1024 * 1024)).toStringAsFixed(1);
    return l.t(
      'Faili ni kubwa ($mb MB). Max ni 50 MB.',
      'File is too large ($mb MB). Max is 50 MB.',
    );
  }
  final ext = (picked.extension ?? '').toLowerCase();
  if (!const {'pdf', 'doc', 'docx'}.contains(ext)) {
    return l.t(
      'Ruhusiwa: PDF, DOC, DOCX tu.',
      'Only PDF, DOC, DOCX allowed.',
    );
  }
  return null;
}

/// Upload sheet — Subject → title/file rows (+ add more) + apply to all.
Future<String?> showSubjectNoteUploadSheet({
  required BuildContext context,
  required List<Map<String, dynamic>> subjects,
  required String kind,
  Map<String, dynamic>? existing,
}) async {
  final l = context.read<LocaleProvider>();
  final api = context.read<TeacherApi>();
  final editing = existing != null;
  final isPastPaper = kind == 'past_paper';
  final accent = isPastPaper ? _blue : _orange;

  final rows = <_UploadRow>[
    _UploadRow(
      initialTitle: editing ? s(existing['title']) : '',
      existingFilename: editing ? s(existing['original_filename']) : null,
    ),
  ];

  Map<String, dynamic>? subject;
  if (editing) {
    final attached = existing['_subject'];
    if (attached is Map) {
      subject = Map<String, dynamic>.from(attached);
    } else {
      final want = asInt(
        existing['class_subjectID'] ?? existing['class_subject_id'],
      );
      for (final sub in subjects) {
        if (_classSubjectId(sub) == want) {
          subject = sub;
          break;
        }
      }
    }
  }

  var applyToAll = false;
  var applyAvailable = subject?['_apply_to_all_available'] == true;
  var streamsLabel = s(subject?['_streams_label']);
  var loadingMeta = false;

  Future<void> refreshSubjectMeta(
    StateSetter set,
    Map<String, dynamic> sub,
  ) async {
    final id = _classSubjectId(sub);
    if (id == null) return;
    set(() => loadingMeta = true);
    try {
      final res = await api.subjectNotes(id, kind: kind);
      final data = asMap(res['data'] ?? res);
      final available = data['apply_to_all_available'] == true ||
          res['apply_to_all_available'] == true;
      final label = s(data['streams_label'] ?? res['streams_label']);
      set(() {
        applyAvailable = available;
        streamsLabel = label;
        if (!available) applyToAll = false;
        loadingMeta = false;
      });
    } catch (_) {
      set(() {
        applyAvailable = false;
        applyToAll = false;
        loadingMeta = false;
      });
    }
  }

  if (editing && subject != null && !applyAvailable) {
    final id = _classSubjectId(subject);
    if (id != null) {
      try {
        final res = await api.subjectNotes(id, kind: kind);
        final data = asMap(res['data'] ?? res);
        applyAvailable = data['apply_to_all_available'] == true ||
            res['apply_to_all_available'] == true;
        streamsLabel = s(data['streams_label'] ?? res['streams_label']);
      } catch (_) {}
    }
  }

  if (!context.mounted) {
    for (final r in rows) {
      r.dispose();
    }
    return null;
  }

  Future<void> pickForRow(StateSetter set, int index) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'doc', 'docx'],
      withData: false,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    final err = _validatePickedFile(picked, l);
    set(() {
      rows[index].file = err == null ? picked : null;
      rows[index].fileError = err;
    });
  }

  final result = await showFormSheet(
    context: context,
    title: editing
        ? (isPastPaper
            ? l.t('Hariri past paper', 'Edit past paper')
            : l.t('Hariri note', 'Edit note'))
        : (isPastPaper
            ? l.t('Pakia past paper', 'Upload past paper')
            : l.t('Pakia note', 'Upload note')),
    submitLabel: l.t('Hifadhi', 'Save'),
    fields: (ctx, set) {
      final widgets = <Widget>[
        AppSheetField(
          label: l.t('Somo', 'Subject'),
          value: () {
            final sub = subject;
            return sub == null ? null : _subjectTitle(sub);
          }(),
          placeholder: l.t('Chagua somo', 'Select subject'),
          enabled: !editing,
          onTap: () async {
            final p = await pickFromSheet(
              context: ctx,
              title: l.t('Chagua somo', 'Select subject'),
              options: [
                for (final sub in subjects)
                  AppPickerOption(
                    id: '${_classSubjectId(sub) ?? ''}',
                    label: _subjectTitle(sub),
                    subtitle: (asInt(sub['notes_count']) ?? 0) > 0
                        ? (isPastPaper
                            ? l.t(
                                '${asInt(sub['notes_count'])} past papers',
                                '${asInt(sub['notes_count'])} past papers',
                              )
                            : l.t(
                                '${asInt(sub['notes_count'])} notes',
                                '${asInt(sub['notes_count'])} notes',
                              ))
                        : null,
                    icon: Icons.menu_book_rounded,
                    iconColor: accent,
                  ),
              ],
            );
            if (p == null || p.id.isEmpty) return;
            final id = int.tryParse(p.id);
            for (final sub in subjects) {
              if (_classSubjectId(sub) == id) {
                set(() {
                  subject = sub;
                  applyToAll = false;
                  applyAvailable = sub['_apply_to_all_available'] == true;
                  streamsLabel = s(sub['_streams_label']);
                });
                await refreshSubjectMeta(set, sub);
                return;
              }
            }
          },
        ),
      ];

      if (subject == null) return widgets;

      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final n = i + 1;
        widgets.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!editing && rows.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Text(
                        l.t('Faili $n', 'File $n'),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: ctx.palette.muted,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: l.t('Ondoa', 'Remove'),
                        onPressed: () {
                          set(() {
                            rows.removeAt(i).dispose();
                          });
                        },
                        icon: const Icon(
                          Icons.remove_circle_outline_rounded,
                          color: AppColors.error,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              BoardTextField(
                label: l.t('Kichwa', 'Title'),
                controller: row.title,
              ),
              const SizedBox(height: 10),
              AppSheetField(
                label: editing
                    ? l.t('Faili (si lazima)', 'File (optional)')
                    : l.t('Faili', 'File'),
                value: row.file?.name ??
                    (row.existingFilename != null &&
                            row.existingFilename!.isNotEmpty
                        ? row.existingFilename
                        : null),
                placeholder: l.t(
                  'PDF / DOC / DOCX · max 50 MB',
                  'PDF / DOC / DOCX · max 50 MB',
                ),
                icon: Icons.attach_file_rounded,
                onTap: () => pickForRow(set, i),
              ),
              if (row.fileError != null) ...[
                const SizedBox(height: 6),
                Text(
                  row.fileError!,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    color: AppColors.error,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ],
              if (row.file != null && row.fileError == null) ...[
                const SizedBox(height: 6),
                Text(
                  l.t(
                    'Ukubwa: ${(row.file!.size / (1024 * 1024)).toStringAsFixed(2)} MB',
                    'Size: ${(row.file!.size / (1024 * 1024)).toStringAsFixed(2)} MB',
                  ),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    color: ctx.palette.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        );
      }

      if (!editing) {
        widgets.add(
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                set(() => rows.add(_UploadRow()));
              },
              icon: Icon(Icons.add_circle_rounded, color: accent),
              label: Text(
                l.t('Ongeza nyingine', 'Add another'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
          ),
        );
      }

      if (!editing && loadingMeta) {
        widgets.add(
          Text(
            l.t('Inapakia…', 'Loading…'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              color: ctx.palette.muted,
              fontSize: 12,
            ),
          ),
        );
      } else if (!editing && applyAvailable) {
        widgets.add(
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l.t('Tumia kwa streams zote', 'Apply to all streams'),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            subtitle: streamsLabel.isEmpty
                ? null
                : Text(
                    streamsLabel,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      color: ctx.palette.muted,
                      fontSize: 12,
                    ),
                  ),
            value: applyToAll,
            activeThumbColor: AppColors.primary,
            onChanged: (v) => set(() => applyToAll = v),
          ),
        );
      }

      return widgets;
    },
    onSubmit: () async {
      final classSubjectId = _classSubjectId(subject);
      if (classSubjectId == null) {
        throw FormError(l.t('Chagua somo.', 'Select a subject.'));
      }

      for (final row in rows) {
        if (row.title.text.trim().isEmpty) {
          throw FormError(l.t('Andika kichwa.', 'Enter a title.'));
        }
        if (row.fileError != null) throw FormError(row.fileError!);
        if (!editing &&
            (row.file?.path == null || row.file!.path!.isEmpty)) {
          throw FormError(l.t('Chagua faili.', 'Pick a file.'));
        }
      }

      final Map<String, dynamic> res;
      if (editing) {
        final id = _noteId(existing);
        if (id == null) throw const FormError('Invalid note');
        final row = rows.first;
        http.MultipartFile? mp;
        if (row.file?.path != null && row.file!.path!.isNotEmpty) {
          mp = await http.MultipartFile.fromPath(
            'file',
            row.file!.path!,
            filename: row.file!.name,
          );
        }
        res = await api.updateSubjectNote(
          noteId: id,
          title: row.title.text.trim(),
          file: mp,
          kind: kind,
        );
      } else if (rows.length == 1) {
        final row = rows.first;
        final mp = await http.MultipartFile.fromPath(
          'file',
          row.file!.path!,
          filename: row.file!.name,
        );
        res = await api.uploadSubjectNote(
          classSubjectId: classSubjectId,
          title: row.title.text.trim(),
          file: mp,
          kind: kind,
          applyToAll: applyToAll,
        );
      } else {
        res = await api.uploadSubjectNotesMulti(
          classSubjectId: classSubjectId,
          titles: [for (final r in rows) r.title.text.trim()],
          files: [
            for (final r in rows)
              (path: r.file!.path!, filename: r.file!.name),
          ],
          kind: kind,
          applyToAll: applyToAll,
        );
      }

      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      return resultMessage(
        res,
        editing ? l.t('Imeboreshwa', 'Updated') : l.t('Imehifadhiwa', 'Saved'),
      );
    },
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final r in rows) {
      r.dispose();
    }
  });
  return result;
}
