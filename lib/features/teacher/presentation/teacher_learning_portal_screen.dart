import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/services/offline_learning_portal_queue.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';
import 'teacher_learning_portal_quiz_builder.dart';

const _blue = Color(0xFF1565C0);
const _green = Color(0xFF2E7D32);
const _orange = Color(0xFFEF6C00);
const _teal = Color(0xFF00897B);

/// Teacher Learning Portal — notes, files, quizzes, and attempt results.
class TeacherLearningPortalScreen extends StatefulWidget {
  const TeacherLearningPortalScreen({super.key});

  @override
  State<TeacherLearningPortalScreen> createState() =>
      _TeacherLearningPortalScreenState();
}

class _TeacherLearningPortalScreenState
    extends State<TeacherLearningPortalScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  int _pending = 0;

  TeacherApi get _api => context.read<TeacherApi>();

  bool get _canCreate => _data?['can_create'] == true;
  bool get _canUpdate => _data?['can_update'] == true;
  bool get _canDelete => _data?['can_delete'] == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    await _refreshPending();
    await _load();
    unawaited(_tryFlush());
  }

  Future<void> _refreshPending() async {
    final n = await OfflineLearningPortalQueue.instance.pendingCount();
    if (mounted) setState(() => _pending = n);
  }

  Future<bool> _isOffline() async {
    final r = await Connectivity().checkConnectivity();
    return r.every((e) => e == ConnectivityResult.none);
  }

  Future<void> _tryFlush() async {
    if (await _isOffline()) return;
    final n = await OfflineLearningPortalQueue.instance.flush(_api);
    await _refreshPending();
    if (n > 0 && mounted) {
      showAppToast(
        context,
        context.read<LocaleProvider>().t(
          '$n hatua zimesawazishwa',
          '$n queued action(s) synced',
        ),
      );
      await _load(soft: true);
    }
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await _api.learningPortal();
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Map<String, dynamic> get _placement => asMap(_data?['placement']);

  List<Map<String, dynamic>> get _classes => asMaps(_placement['classes']);
  List<Map<String, dynamic>> get _subclasses =>
      asMaps(_placement['subclasses']);
  List<Map<String, dynamic>> get _subjects => asMaps(_placement['subjects']);

  Future<void> _queueOrRun({
    required String action,
    required Future<void> Function() online,
    Map<String, dynamic>? payload,
  }) async {
    final l = context.read<LocaleProvider>();
    if (await _isOffline()) {
      await OfflineLearningPortalQueue.instance.enqueue({
        'action': action,
        ...?payload,
      });
      await _refreshPending();
      if (!mounted) return;
      showAppToast(
        context,
        l.t(
          'Imewekwa foleni — itatumwa ukiwa online',
          'Queued — will sync when online',
        ),
        animate: false,
      );
      return;
    }
    try {
      await online();
      if (!mounted) return;
      showAppToast(context, l.t('Imefanikiwa', 'Done'));
      await _load(soft: true);
    } catch (e) {
      if (!mounted) return;
      // Network blip → queue JSON mutations (not multipart creates).
      if (payload != null &&
          !action.startsWith('create_note') &&
          !action.startsWith('create_book')) {
        await OfflineLearningPortalQueue.instance.enqueue({
          'action': action,
          ...payload,
        });
        await _refreshPending();
        showAppToast(
          context,
          l.t(
            'Hakuna intaneti — imewekwa foleni',
            'Offline — queued for later',
          ),
          animate: false,
        );
        return;
      }
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _export({int? quizId}) async {
    final l = context.read<LocaleProvider>();
    try {
      final res = await _api.exportLearningResults(quizId: quizId);
      if (!mounted) return;
      await openDownloadedBytes(
        context,
        res: res,
        filename: quizId == null
            ? 'learning_results.xlsx'
            : 'quiz_$quizId.xlsx',
      );
      showAppToast(context, l.t('Imepakuliwa', 'Downloaded'));
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  String? _labelOf(
    List<Map<String, dynamic>> items,
    String idKey,
    String labelKey,
    int? id,
  ) {
    if (id == null) return null;
    for (final m in items) {
      if (asInt(m[idKey]) == id) {
        final t = s(m[labelKey]);
        return t.isEmpty ? null : t;
      }
    }
    return null;
  }

  Future<int?> _pickId({
    required BuildContext context,
    required String title,
    required List<Map<String, dynamic>> items,
    required String idKey,
    required String labelKey,
    bool optional = false,
  }) async {
    final options = <AppPickerOption>[
      if (optional) AppPickerOption(id: '', label: '—'),
      for (final m in items)
        AppPickerOption(id: '${asInt(m[idKey]) ?? ''}', label: s(m[labelKey])),
    ];
    final picked = await showAppPickerSheet(
      context: context,
      title: title,
      options: options,
    );
    if (picked == null || picked.id.isEmpty) return null;
    return int.tryParse(picked.id);
  }

  Future<void> _addNote() async {
    if (!_canCreate) return;
    final l = context.read<LocaleProvider>();
    final title = TextEditingController();
    final body = TextEditingController();
    final url = TextEditingController();
    int? classId = asInt(_classes.isEmpty ? null : _classes.first['classID']);
    int? subclassId;
    int? subjectId;
    PlatformFile? picked;

    try {
      final msg = await showFormSheet(
        context: context,
        title: l.t('Ongeza noti', 'Add note'),
        submitLabel: l.t('Hifadhi', 'Save'),
        fields: (ctx, set) => [
          AppSheetField(
            label: l.t('Darasa', 'Class'),
            placeholder: l.t('Chagua darasa', 'Select class'),
            value: _labelOf(_classes, 'classID', 'class_name', classId),
            onTap: () async {
              final v = await _pickId(
                context: ctx,
                title: l.t('Chagua darasa', 'Select class'),
                items: _classes,
                idKey: 'classID',
                labelKey: 'class_name',
              );
              if (v == null) return;
              set(() {
                classId = v;
                subclassId = null;
              });
            },
          ),
          if (_subclasses.any((e) => asInt(e['classID']) == classId))
            AppSheetField(
              label: l.t('Mkondo', 'Stream'),
              placeholder: l.t('Chagua mkondo', 'Select stream'),
              value: _labelOf(
                _subclasses,
                'subclassID',
                'subclass_name',
                subclassId,
              ),
              onTap: () async {
                final v = await _pickId(
                  context: ctx,
                  title: l.t('Chagua mkondo', 'Select stream'),
                  items: _subclasses
                      .where((e) => asInt(e['classID']) == classId)
                      .toList(),
                  idKey: 'subclassID',
                  labelKey: 'subclass_name',
                  optional: true,
                );
                set(() => subclassId = v);
              },
            ),
          AppSheetField(
            label: l.t('Somo', 'Subject'),
            placeholder: l.t('Chagua somo', 'Select subject'),
            value: _labelOf(_subjects, 'subjectID', 'subject_name', subjectId),
            onTap: () async {
              final v = await _pickId(
                context: ctx,
                title: l.t('Chagua somo', 'Select subject'),
                items: _subjects,
                idKey: 'subjectID',
                labelKey: 'subject_name',
                optional: true,
              );
              set(() => subjectId = v);
            },
          ),
          BoardTextField(label: l.t('Kichwa', 'Title'), controller: title),
          BoardTextField(
            label: l.t('Maelezo', 'Body'),
            controller: body,
            maxLines: 4,
          ),
          BoardTextField(
            label: l.t('Kiungo (si lazima)', 'Link (optional)'),
            controller: url,
          ),
          AppSheetField(
            label: l.t('Faili', 'File'),
            placeholder: l.t('Chagua faili', 'Choose file'),
            value: picked?.name,
            icon: Icons.attach_file_rounded,
            onTap: () async {
              final r = await FilePicker.platform.pickFiles(withData: false);
              if (r == null || r.files.isEmpty) return;
              set(() => picked = r.files.first);
            },
          ),
        ],
        onSubmit: () async {
          if (classId == null) {
            throw FormError(l.t('Chagua darasa', 'Pick a class'));
          }
          if (title.text.trim().isEmpty) {
            throw FormError(l.t('Weka kichwa', 'Enter a title'));
          }
          if (body.text.trim().isEmpty &&
              url.text.trim().isEmpty &&
              picked == null) {
            throw FormError(
              l.t('Weka maelezo, faili au kiungo', 'Add body, file or link'),
            );
          }
          final fields = <String, Object?>{
            'classID': classId,
            if (subclassId != null) 'subclassID': subclassId,
            if (subjectId != null) 'subjectID': subjectId,
            'title': title.text.trim(),
            if (body.text.trim().isNotEmpty) 'body': body.text.trim(),
            if (url.text.trim().isNotEmpty) 'external_url': url.text.trim(),
          };
          if (await _isOffline()) {
            if (picked != null) {
              throw FormError(
                l.t('Pakia faili ukiwa online', 'Upload files while online'),
              );
            }
            await OfflineLearningPortalQueue.instance.enqueue({
              'action': 'create_note_fields',
              'fields': fields,
            });
            await _refreshPending();
            return l.t('Imewekwa foleni', 'Queued');
          }
          final files = <http.MultipartFile>[];
          final path = picked?.path;
          if (path != null && path.isNotEmpty) {
            files.add(await http.MultipartFile.fromPath('file', path));
          }
          final res = await _api.createLearningNote(
            fields: fields,
            files: files,
          );
          if (res['success'] == false) {
            throw FormError(
              s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
            );
          }
          return s(res['message']).isEmpty
              ? l.t('Noti imeongezwa', 'Note added')
              : s(res['message']);
        },
      );
      if (msg != null && mounted) {
        _showSaved(msg);
        await _load(soft: true);
      }
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        title.dispose();
        body.dispose();
        url.dispose();
      });
    }
  }

  Future<void> _addBook() async {
    if (!_canCreate) return;
    final l = context.read<LocaleProvider>();
    final title = TextEditingController();
    final author = TextEditingController();
    final desc = TextEditingController();
    final url = TextEditingController();
    int? classId = asInt(_classes.isEmpty ? null : _classes.first['classID']);
    int? subclassId;
    int? subjectId;
    PlatformFile? picked;

    try {
      final msg = await showFormSheet(
        context: context,
        title: l.t('Ongeza faili / kitabu', 'Add file / book'),
        submitLabel: l.t('Hifadhi', 'Save'),
        fields: (ctx, set) => [
          AppSheetField(
            label: l.t('Darasa', 'Class'),
            placeholder: l.t('Chagua darasa', 'Select class'),
            value: _labelOf(_classes, 'classID', 'class_name', classId),
            onTap: () async {
              final v = await _pickId(
                context: ctx,
                title: l.t('Chagua darasa', 'Select class'),
                items: _classes,
                idKey: 'classID',
                labelKey: 'class_name',
              );
              if (v == null) return;
              set(() {
                classId = v;
                subclassId = null;
              });
            },
          ),
          AppSheetField(
            label: l.t('Somo', 'Subject'),
            placeholder: l.t('Chagua somo', 'Select subject'),
            value: _labelOf(_subjects, 'subjectID', 'subject_name', subjectId),
            onTap: () async {
              final v = await _pickId(
                context: ctx,
                title: l.t('Chagua somo', 'Select subject'),
                items: _subjects,
                idKey: 'subjectID',
                labelKey: 'subject_name',
                optional: true,
              );
              set(() => subjectId = v);
            },
          ),
          BoardTextField(label: l.t('Kichwa', 'Title'), controller: title),
          BoardTextField(label: l.t('Mwandishi', 'Author'), controller: author),
          BoardTextField(
            label: l.t('Maelezo', 'Description'),
            controller: desc,
            maxLines: 3,
          ),
          BoardTextField(
            label: l.t('Kiungo (si lazima)', 'Link (optional)'),
            controller: url,
          ),
          AppSheetField(
            label: l.t('Faili', 'File'),
            placeholder: l.t('Chagua faili', 'Choose file'),
            value: picked?.name,
            icon: Icons.attach_file_rounded,
            onTap: () async {
              final r = await FilePicker.platform.pickFiles(withData: false);
              if (r == null || r.files.isEmpty) return;
              set(() => picked = r.files.first);
            },
          ),
        ],
        onSubmit: () async {
          if (classId == null) {
            throw FormError(l.t('Chagua darasa', 'Pick a class'));
          }
          if (title.text.trim().isEmpty) {
            throw FormError(l.t('Weka kichwa', 'Enter a title'));
          }
          if (desc.text.trim().isEmpty &&
              url.text.trim().isEmpty &&
              picked == null) {
            throw FormError(
              l.t(
                'Weka maelezo, faili au kiungo',
                'Add description, file or link',
              ),
            );
          }
          if (await _isOffline() && picked != null) {
            throw FormError(
              l.t('Pakia faili ukiwa online', 'Upload files while online'),
            );
          }
          final fields = <String, Object?>{
            'classID': classId,
            if (subclassId != null) 'subclassID': subclassId,
            if (subjectId != null) 'subjectID': subjectId,
            'title': title.text.trim(),
            if (author.text.trim().isNotEmpty) 'author': author.text.trim(),
            if (desc.text.trim().isNotEmpty) 'description': desc.text.trim(),
            if (url.text.trim().isNotEmpty) 'external_url': url.text.trim(),
          };
          final files = <http.MultipartFile>[];
          final path = picked?.path;
          if (path != null && path.isNotEmpty) {
            files.add(await http.MultipartFile.fromPath('file', path));
          }
          if (await _isOffline()) {
            await OfflineLearningPortalQueue.instance.enqueue({
              'action': 'create_book_fields',
              'fields': fields,
            });
            await _refreshPending();
            return l.t('Imewekwa foleni', 'Queued');
          }
          final res = await _api.createLearningBook(
            fields: fields,
            files: files,
          );
          if (res['success'] == false) {
            throw FormError(
              s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
            );
          }
          return s(res['message']).isEmpty
              ? l.t('Faili limeongezwa', 'File added')
              : s(res['message']);
        },
      );
      if (msg != null && mounted) {
        _showSaved(msg);
        await _load(soft: true);
      }
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        title.dispose();
        author.dispose();
        desc.dispose();
        url.dispose();
      });
    }
  }

  Future<void> _addQuiz({int? quizId}) async {
    if (!_canCreate && quizId == null) return;
    if (quizId != null && !_canUpdate) return;
    Map<String, dynamic>? editing;
    if (quizId != null) {
      try {
        final res = await _api.learningPortal(editQuizId: quizId);
        editing = asMap(asMap(res['data'] ?? res)['editing_quiz']);
        if (editing.isEmpty) editing = null;
      } catch (_) {
        editing = null;
      }
    }
    if (!mounted) return;
    final msg = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => TeacherLearningPortalQuizBuilder(
          classes: _classes,
          subclasses: _subclasses,
          subjects: _subjects,
          editingQuiz: editing,
          quizId: quizId,
        ),
      ),
    );
    if (!mounted) return;
    if (msg != null) {
      _showSaved(msg);
      await _refreshPending();
      await _load(soft: true);
    }
  }

  /// Work kept for later is not a success yet, so it shows as text.
  void _showSaved(String msg) => showAppToast(
    context,
    msg,
    animate: !const {'Queued', 'Imewekwa foleni'}.contains(msg),
  );

  Future<void> _openAttempt(Map<String, dynamic> row) async {
    final quizId = asInt(row['quizID'] ?? row['quiz_id'] ?? row['_quizID']);
    final attemptId = asInt(row['attemptID'] ?? row['attempt_id'] ?? row['id']);
    if (quizId == null || attemptId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AttemptReviewScreen(
          quizId: quizId,
          attemptId: attemptId,
          canUpdate: _canUpdate,
          onChanged: () => _load(soft: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final tabs = asMaps(_data?['tabs']);
    final notes = asMaps(_data?['notes']);
    final books = asMaps(_data?['books']);
    final quizzes = asMaps(_data?['quizzes']);
    final results = _flattenResults(quizzes, asMaps(_data?['results']));

    return AppScreenScaffold(
      title: s(_data?['title']).isEmpty
          ? l.t('Learning Portal', 'Learning Portal')
          : s(_data?['title']),
      subtitle: _pending > 0
          ? l.t('Foleni: $_pending', 'Queue: $_pending')
          : null,
      actions: [
        if (_canCreate)
          IconButton(
            tooltip: l.t('Ongeza', 'Add'),
            onPressed: () async {
              final picked = await showAppPickerSheet(
                context: context,
                title: l.t('Ongeza', 'Add'),
                options: [
                  AppPickerOption(
                    id: 'note',
                    label: l.t('Noti', 'Note'),
                    icon: Icons.sticky_note_2_rounded,
                  ),
                  AppPickerOption(
                    id: 'book',
                    label: l.t('Faili / Kitabu', 'File / Book'),
                    icon: Icons.menu_book_rounded,
                  ),
                  AppPickerOption(
                    id: 'quiz',
                    label: l.t('Jaribio', 'Quiz'),
                    icon: Icons.quiz_rounded,
                  ),
                ],
              );
              if (picked == null || !mounted) return;
              switch (picked.id) {
                case 'note':
                  await _addNote();
                case 'book':
                  await _addBook();
                case 'quiz':
                  await _addQuiz();
              }
            },
            icon: const Icon(Icons.add_rounded, color: Colors.white),
          ),
        IconButton(
          tooltip: l.t('Pakua matokeo', 'Export results'),
          onPressed: () => _export(),
          icon: const Icon(Icons.download_rounded, color: Colors.white),
        ),
      ],
      body: _loading && _data == null
          ? const SkeletonList()
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : DefaultTabController(
              length: 4,
              child: Column(
                children: [
                  if (_loading)
                    const LinearProgressIndicator(
                      color: AppColors.primary,
                      minHeight: 2,
                    ),
                  Material(
                    color: palette.card,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: palette.muted,
                      indicatorColor: AppColors.primary,
                      labelStyle: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                      tabs: [
                        Tab(
                          text: _tabLabel(
                            tabs,
                            'notes',
                            l.t('Noti', 'Notes'),
                            notes.length,
                          ),
                        ),
                        Tab(
                          text: _tabLabel(
                            tabs,
                            'files',
                            l.t('Faili', 'Files'),
                            books.length,
                          ),
                        ),
                        Tab(
                          text: _tabLabel(
                            tabs,
                            'quizzes',
                            l.t('Majaribio', 'Quizzes'),
                            quizzes.length,
                          ),
                        ),
                        Tab(
                          text: _tabLabel(
                            tabs,
                            'results',
                            l.t('Matokeo', 'Results'),
                            results.length,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _MaterialList(
                          items: notes,
                          empty: l.t('Hakuna noti', 'No notes yet'),
                          onRefresh: () => _load(soft: true),
                          canUpdate: _canUpdate,
                          canDelete: _canDelete,
                          onToggle: (id) => _queueOrRun(
                            action: 'toggle_note',
                            payload: {'id': id},
                            online: () async {
                              await _api.toggleLearningNote(id);
                            },
                          ),
                          onDelete: (id) => _queueOrRun(
                            action: 'delete_note',
                            payload: {'id': id},
                            online: () async {
                              await _api.deleteLearningNote(id);
                            },
                          ),
                        ),
                        _MaterialList(
                          items: books,
                          empty: l.t('Hakuna faili', 'No files yet'),
                          icon: Icons.menu_book_rounded,
                          color: _teal,
                          onRefresh: () => _load(soft: true),
                          canUpdate: _canUpdate,
                          canDelete: _canDelete,
                          onToggle: (id) => _queueOrRun(
                            action: 'toggle_book',
                            payload: {'id': id},
                            online: () async {
                              await _api.toggleLearningBook(id);
                            },
                          ),
                          onDelete: (id) => _queueOrRun(
                            action: 'delete_book',
                            payload: {'id': id},
                            online: () async {
                              await _api.deleteLearningBook(id);
                            },
                          ),
                        ),
                        _QuizList(
                          items: quizzes,
                          empty: l.t('Hakuna majaribio', 'No quizzes yet'),
                          onRefresh: () => _load(soft: true),
                          canUpdate: _canUpdate,
                          canDelete: _canDelete,
                          onToggle: (id) => _queueOrRun(
                            action: 'toggle_quiz',
                            payload: {'id': id},
                            online: () async {
                              await _api.toggleLearningQuiz(id);
                            },
                          ),
                          onDelete: (id) => _queueOrRun(
                            action: 'delete_quiz',
                            payload: {'id': id},
                            online: () async {
                              await _api.deleteLearningQuiz(id);
                            },
                          ),
                          onEdit: (id) => _addQuiz(quizId: id),
                          onExport: (id) => _export(quizId: id),
                        ),
                        _ResultsList(
                          items: results,
                          empty: l.t('Hakuna majaribio', 'No attempts yet'),
                          onRefresh: () => _load(soft: true),
                          onOpen: _openAttempt,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  String _tabLabel(
    List<Map<String, dynamic>> tabs,
    String key,
    String fallback,
    int count,
  ) {
    for (final t in tabs) {
      if (s(t['key']) == key) {
        final label = s(t['label']);
        final c = t['count'] ?? count;
        return '${label.isEmpty ? fallback : label} ($c)';
      }
    }
    return '$fallback ($count)';
  }

  List<Map<String, dynamic>> _flattenResults(
    List<Map<String, dynamic>> quizzes,
    List<Map<String, dynamic>> results,
  ) {
    if (results.isNotEmpty) return results;
    final out = <Map<String, dynamic>>[];
    for (final q in quizzes) {
      final qid = asInt(q['quizID'] ?? q['quiz_id'] ?? q['id']);
      for (final a in asMaps(q['attempts'])) {
        out.add({...a, '_quizID': qid, 'quiz_title': s(q['title'])});
      }
    }
    return out;
  }
}

Future<bool> _iosConfirm(
  BuildContext context, {
  required String title,
  String? message,
}) async {
  final l = context.read<LocaleProvider>();
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: (message == null || message.trim().isEmpty)
          ? null
          : Text(message),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l.t('Usiruhusu', "Don't Allow")),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l.t('Sawa', 'OK')),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<String?> _showPortalActions({
  required BuildContext context,
  required String title,
  required List<_PortalAction> actions,
}) {
  final l = context.read<LocaleProvider>();
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final palette = AppPalette.of(ctx);
      final bottom = MediaQuery.of(ctx).padding.bottom;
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
                title.toUpperCase(),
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
            for (final a in actions)
              ListTile(
                leading: Icon(a.icon, color: a.color),
                title: Text(
                  a.label,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w700,
                    color: a.color,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, a.id),
              ),
            ListTile(
              leading: Icon(Icons.close_rounded, color: palette.muted),
              title: Text(
                l.t('Ghairi', 'Cancel'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  color: palette.muted,
                ),
              ),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );
    },
  );
}

class _PortalAction {
  final String id;
  final String label;
  final IconData icon;
  final Color? color;

  const _PortalAction({
    required this.id,
    required this.label,
    required this.icon,
    this.color,
  });
}

bool _isPublished(Map<String, dynamic> m) =>
    m['is_published'] == true ||
    m['published'] == true ||
    s(m['status']).toLowerCase() == 'published';

Widget _publishStatusIcon(bool published) => Icon(
  published ? Icons.check_circle_rounded : Icons.cancel_rounded,
  color: published ? _green : AppColors.error,
  size: 22,
);

/// `true` / `false` / `null` (unknown / manual unmarked).
bool? _answerCorrectness(Map<String, dynamic> q) {
  final raw = q['is_correct'] ?? q['correct'] ?? q['isCorrect'];
  if (raw == true || raw == 1 || raw == '1' || '$raw'.toLowerCase() == 'true') {
    return true;
  }
  if (raw == false ||
      raw == 0 ||
      raw == '0' ||
      '$raw'.toLowerCase() == 'false') {
    return false;
  }
  final score = double.tryParse(
    '${q['score'] ?? q['auto_score'] ?? q['points_awarded'] ?? q['manual_score'] ?? ''}',
  );
  final max = double.tryParse(
    '${q['points'] ?? q['max_points'] ?? q['max_score'] ?? ''}',
  );
  if (score == null) return null;
  if (max != null && max > 0) return score >= max - 0.0001;
  return score > 0;
}

class _MaterialList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final String empty;
  final IconData icon;
  final Color color;
  final Future<void> Function() onRefresh;
  final bool canUpdate;
  final bool canDelete;
  final Future<void> Function(int id) onToggle;
  final Future<void> Function(int id) onDelete;

  const _MaterialList({
    required this.items,
    required this.empty,
    required this.onRefresh,
    required this.canUpdate,
    required this.canDelete,
    required this.onToggle,
    required this.onDelete,
    this.icon = Icons.sticky_note_2_rounded,
    this.color = _blue,
  });

  Future<void> _onCardTap(BuildContext context, Map<String, dynamic> m) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(m['noteID'] ?? m['bookID'] ?? m['id']);
    if (id == null) return;
    final published = _isPublished(m);
    final fileUrl = s(m['file_url']);
    final link = s(m['external_url']);
    final title = s(m['title']).isEmpty
        ? l.t('Kitendo', 'Actions')
        : s(m['title']);

    final action = await _showPortalActions(
      context: context,
      title: title,
      actions: [
        if (fileUrl.isNotEmpty || link.isNotEmpty)
          _PortalAction(
            id: 'open',
            label: l.t('Fungua', 'Open'),
            icon: Icons.open_in_new_rounded,
          ),
        if (canUpdate)
          _PortalAction(
            id: 'toggle',
            label: published
                ? l.t('Ficha', 'Unpublish')
                : l.t('Chapisha', 'Publish'),
            icon: published
                ? Icons.visibility_off_outlined
                : Icons.publish_rounded,
          ),
        if (canDelete)
          _PortalAction(
            id: 'delete',
            label: l.t('Futa', 'Delete'),
            icon: Icons.delete_outline_rounded,
            color: AppColors.error,
          ),
      ],
    );
    if (!context.mounted || action == null) return;

    if (action == 'open') {
      final u = fileUrl.isNotEmpty ? fileUrl : link;
      if (u.isEmpty) return;
      await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
      return;
    }
    if (action == 'toggle') {
      final ok = await _iosConfirm(
        context,
        title: published
            ? l.t(
                '"ShuleXpert" Inataka Kuficha',
                '"ShuleXpert" Would Like to Unpublish',
              )
            : l.t(
                '"ShuleXpert" Inataka Kuchapisha',
                '"ShuleXpert" Would Like to Publish',
              ),
        message: published
            ? l.t(
                'Wanafunzi hawatakiona tena hadi uchapishe tena.',
                'Students will not see this until you publish again.',
              )
            : l.t(
                'Itaonekana kwa wanafunzi wenye ruhusa.',
                'It will become visible to students with access.',
              ),
      );
      if (ok) await onToggle(id);
      return;
    }
    if (action == 'delete') {
      final ok = await _iosConfirm(
        context,
        title: l.t(
          '"ShuleXpert" Inataka Kufuta',
          '"ShuleXpert" Would Like to Delete',
        ),
        message: l.t(
          'Hatua hii haiwezi kutenduliwa.',
          'This action cannot be undone.',
        ),
      );
      if (ok) await onDelete(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [AppEmptyState(title: empty)],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final m = items[i];
          final title = s(m['title']);
          final published = _isPublished(m);
          return Material(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              onTap: () => _onCardTap(context, m),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              leading: CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: 20),
              ),
              title: Text(
                title.isEmpty ? '—' : title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              subtitle: Text(
                [
                  s(m['class_name']),
                  s(m['subject_name']),
                  published ? 'Published' : 'Draft',
                ].where((e) => e.isNotEmpty).join(' · '),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 11.5,
                  color: palette.muted,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _publishStatusIcon(published),
                  const SizedBox(width: 4),
                  Icon(Icons.more_horiz_rounded, color: palette.muted),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _QuizList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final String empty;
  final Future<void> Function() onRefresh;
  final bool canUpdate;
  final bool canDelete;
  final Future<void> Function(int id) onToggle;
  final Future<void> Function(int id) onDelete;
  final Future<void> Function(int id) onEdit;
  final Future<void> Function(int id) onExport;

  const _QuizList({
    required this.items,
    required this.empty,
    required this.onRefresh,
    required this.canUpdate,
    required this.canDelete,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
    required this.onExport,
  });

  Future<void> _onCardTap(BuildContext context, Map<String, dynamic> m) async {
    final l = context.read<LocaleProvider>();
    final id = asInt(m['quizID'] ?? m['quiz_id'] ?? m['id']);
    if (id == null) return;
    final published = _isPublished(m);
    final title = s(m['title']).isEmpty
        ? l.t('Jaribio', 'Quiz')
        : s(m['title']);

    final action = await _showPortalActions(
      context: context,
      title: title,
      actions: [
        if (canUpdate)
          _PortalAction(
            id: 'edit',
            label: l.t('Hariri', 'Edit'),
            icon: Icons.edit_rounded,
          ),
        _PortalAction(
          id: 'export',
          label: l.t('Pakua matokeo', 'Export results'),
          icon: Icons.download_rounded,
        ),
        if (canUpdate)
          _PortalAction(
            id: 'toggle',
            label: published
                ? l.t('Ficha', 'Unpublish')
                : l.t('Chapisha', 'Publish'),
            icon: published
                ? Icons.visibility_off_outlined
                : Icons.publish_rounded,
          ),
        if (canDelete)
          _PortalAction(
            id: 'delete',
            label: l.t('Futa', 'Delete'),
            icon: Icons.delete_outline_rounded,
            color: AppColors.error,
          ),
      ],
    );
    if (!context.mounted || action == null) return;

    switch (action) {
      case 'edit':
        await onEdit(id);
      case 'export':
        await onExport(id);
      case 'toggle':
        final ok = await _iosConfirm(
          context,
          title: published
              ? l.t(
                  '"ShuleXpert" Inataka Kuficha',
                  '"ShuleXpert" Would Like to Unpublish',
                )
              : l.t(
                  '"ShuleXpert" Inataka Kuchapisha',
                  '"ShuleXpert" Would Like to Publish',
                ),
          message: published
              ? l.t(
                  'Wanafunzi hawatakiweza kukifanya tena.',
                  'Students will no longer be able to take it.',
                )
              : l.t(
                  'Wanafunzi watakiweza kukiona na kukifanya.',
                  'Students will be able to see and take it.',
                ),
        );
        if (ok) await onToggle(id);
      case 'delete':
        final okDel = await _iosConfirm(
          context,
          title: l.t(
            '"ShuleXpert" Inataka Kufuta',
            '"ShuleXpert" Would Like to Delete',
          ),
          message: l.t(
            'Hatua hii haiwezi kutenduliwa.',
            'This action cannot be undone.',
          ),
        );
        if (okDel) await onDelete(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [AppEmptyState(title: empty)],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final m = items[i];
          final published = _isPublished(m);
          final attempts = asMaps(m['attempts']).length;
          return Material(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              onTap: () => _onCardTap(context, m),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              leading: CircleAvatar(
                backgroundColor: _orange.withValues(alpha: 0.12),
                child: const Icon(Icons.quiz_rounded, color: _orange, size: 20),
              ),
              title: Text(
                s(m['title']).isEmpty ? '—' : s(m['title']),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              subtitle: Text(
                [
                  s(m['class_name']),
                  s(m['subject_name']),
                  published ? 'Published' : 'Draft',
                  if (attempts > 0) '$attempts attempts',
                ].where((e) => e.isNotEmpty).join(' · '),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 11.5,
                  color: palette.muted,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _publishStatusIcon(published),
                  const SizedBox(width: 4),
                  Icon(Icons.more_horiz_rounded, color: palette.muted),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ResultsList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final String empty;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Map<String, dynamic> row) onOpen;

  const _ResultsList({
    required this.items,
    required this.empty,
    required this.onRefresh,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [AppEmptyState(title: empty)],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final m = items[i];
          final student = s(m['student_name'] ?? m['full_name'] ?? m['name']);
          final quiz = s(m['quiz_title'] ?? m['title']);
          final score = s(m['score_label'] ?? m['score'] ?? m['total_score']);
          return Material(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              onTap: () async {
                final action = await _showPortalActions(
                  context: context,
                  title: student.isEmpty ? quiz : student,
                  actions: [
                    _PortalAction(
                      id: 'review',
                      label: l.t('Pitia majibu', 'Review answers'),
                      icon: Icons.grading_rounded,
                    ),
                  ],
                );
                if (action == 'review') await onOpen(m);
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              leading: const CircleAvatar(
                backgroundColor: Color(0x1A2E7D32),
                child: Icon(Icons.grading_rounded, color: _green, size: 20),
              ),
              title: Text(
                student.isEmpty ? '—' : student,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              subtitle: Text(
                [
                  quiz,
                  if (score.isNotEmpty) score,
                ].where((e) => e.isNotEmpty).join(' · '),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 11.5,
                  color: palette.muted,
                ),
              ),
              trailing: Icon(Icons.more_horiz_rounded, color: palette.muted),
            ),
          );
        },
      ),
    );
  }
}

class _AttemptReviewScreen extends StatefulWidget {
  final int quizId;
  final int attemptId;
  final bool canUpdate;
  final VoidCallback onChanged;

  const _AttemptReviewScreen({
    required this.quizId,
    required this.attemptId,
    required this.canUpdate,
    required this.onChanged,
  });

  @override
  State<_AttemptReviewScreen> createState() => _AttemptReviewScreenState();
}

class _AttemptReviewScreenState extends State<_AttemptReviewScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final Map<String, TextEditingController> _markCtrls = {};
  final Map<String, TextEditingController> _fbCtrls = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in _markCtrls.values) {
      c.dispose();
    }
    for (final c in _fbCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _clearCtrls() {
    for (final c in _markCtrls.values) {
      c.dispose();
    }
    for (final c in _fbCtrls.values) {
      c.dispose();
    }
    _markCtrls.clear();
    _fbCtrls.clear();
  }

  List<Map<String, dynamic>> _extractQuestions(Map<String, dynamic> data) {
    var questions = asMaps(data['questions']);
    if (questions.isEmpty) questions = asMaps(data['items']);
    if (questions.isEmpty) questions = asMaps(data['answers']);
    if (questions.isEmpty) {
      for (final sec in asMaps(data['sections'])) {
        final items = asMaps(sec['items'] ?? sec['questions']);
        for (final it in items) {
          questions.add({
            ...it,
            if (s(it['question_type']).isEmpty)
              'question_type': sec['question_type'],
          });
        }
      }
    }
    return questions;
  }

  bool _isManual(Map<String, dynamic> q) {
    if (q['is_manual'] == true ||
        q['is_manual'] == 1 ||
        q['is_manual'] == '1') {
      return true;
    }
    final type = s(q['question_type'] ?? q['type']).toLowerCase();
    return type == 'short_answer' ||
        type == 'essay' ||
        type == 'short' ||
        type == 'written';
  }

  String _qid(Map<String, dynamic> q, int index) {
    final id = asInt(q['questionID'] ?? q['question_id'] ?? q['id']);
    return '${id ?? 'q$index'}';
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().learningQuizAttempt(
        quizId: widget.quizId,
        attemptId: widget.attemptId,
      );
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final questions = _extractQuestions(data);
      _clearCtrls();
      for (var i = 0; i < questions.length; i++) {
        final q = questions[i];
        final id = _qid(q, i);
        if (!_isManual(q)) continue;
        _markCtrls[id] = TextEditingController(
          text: s(q['manual_score'] ?? q['score'] ?? q['awarded_points']),
        );
        _fbCtrls[id] = TextEditingController(
          text: s(q['teacher_feedback'] ?? q['feedback']),
        );
      }
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _saveMarks() async {
    final l = context.read<LocaleProvider>();
    final marks = <String, dynamic>{};
    final feedback = <String, dynamic>{};
    for (final e in _markCtrls.entries) {
      final v = double.tryParse(e.value.text.trim());
      if (v != null) marks[e.key] = v;
    }
    for (final e in _fbCtrls.entries) {
      final t = e.value.text.trim();
      if (t.isNotEmpty) feedback[e.key] = t;
    }
    if (marks.isEmpty && feedback.isEmpty) {
      showAppToast(
        context,
        l.t('Weka alama au maoni', 'Enter marks or feedback'),
        error: true,
      );
      return;
    }

    if (!await confirmAction(
      context,
      sw: 'Hifadhi alama?',
      en: 'Save these marks?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final offline = (await Connectivity().checkConnectivity()).every(
      (r) => r == ConnectivityResult.none,
    );
    if (offline) {
      await OfflineLearningPortalQueue.instance.enqueue({
        'action': 'mark_attempt',
        'quizId': widget.quizId,
        'attemptId': widget.attemptId,
        'marks': marks,
        'feedback': feedback,
      });
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(context, l.t('Imewekwa foleni', 'Queued for sync'), animate: false);
      return;
    }

    try {
      final res = await context.read<TeacherApi>().markLearningAttempt(
        quizId: widget.quizId,
        attemptId: widget.attemptId,
        marks: marks,
        feedback: feedback.isEmpty ? null : feedback,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Alama zimehifadhiwa', 'Marks saved')
            : s(res['message']),
      );
      widget.onChanged();
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final data = _data ?? const <String, dynamic>{};
    final questions = _extractQuestions(data);
    final student = asMap(data['student']);
    final studentName = s(
      student['full_name'] ??
          student['name'] ??
          data['student_name'] ??
          data['full_name'],
    );
    final quizTitle = s(data['quiz_title'] ?? data['title']);
    final total = s(
      data['score_label'] ??
          data['total_score'] ??
          data['score'] ??
          data['awarded_total'],
    );
    final maxScore = s(data['max_score'] ?? data['total_points']);
    final canSave = widget.canUpdate && _markCtrls.isNotEmpty;

    return AppScreenScaffold(
      title: l.t('Pitia jaribio', 'Review attempt'),
      subtitle: studentName.isEmpty ? quizTitle : studentName,
      body: _loading
          ? const SkeletonList()
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(12, 12, 12, canSave ? 12 : 28),
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (quizTitle.isNotEmpty)
                              Text(
                                quizTitle,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: palette.text,
                                ),
                              ),
                            if (studentName.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                studentName,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 13,
                                  color: palette.muted,
                                ),
                              ),
                            ],
                            if (total.isNotEmpty || maxScore.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                [
                                  if (total.isNotEmpty)
                                    '${l.t('Jumla', 'Score')}: $total',
                                  if (maxScore.isNotEmpty) '/ $maxScore',
                                ].join(' '),
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: _green,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (questions.isEmpty)
                        AppEmptyState(
                          title: l.t(
                            'Hakuna majibu yaliyoonyeshwa',
                            'No answers to show',
                          ),
                          imageHeight: 160,
                        )
                      else
                        for (var i = 0; i < questions.length; i++) ...[
                          _QuestionReviewCard(
                            index: i,
                            question: questions[i],
                            manual: _isManual(questions[i]),
                            canUpdate: widget.canUpdate,
                            markCtrl: _markCtrls[_qid(questions[i], i)],
                            feedbackCtrl: _fbCtrls[_qid(questions[i], i)],
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
                if (canSave)
                  SafeArea(
                    top: false,
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(
                        12,
                        8,
                        12,
                        12 + RoleNavInset.clearOf(context),
                      ),
                      decoration: BoxDecoration(
                        color: palette.card,
                        border: Border(top: BorderSide(color: palette.border)),
                      ),
                      child: FilledButton(
                        onPressed: _saving ? null : _saveMarks,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                l.t('Hifadhi alama', 'Save marks'),
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _QuestionReviewCard extends StatelessWidget {
  final int index;
  final Map<String, dynamic> question;
  final bool manual;
  final bool canUpdate;
  final TextEditingController? markCtrl;
  final TextEditingController? feedbackCtrl;

  const _QuestionReviewCard({
    required this.index,
    required this.question,
    required this.manual,
    required this.canUpdate,
    required this.markCtrl,
    required this.feedbackCtrl,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final prompt = s(
      question['question_text'] ??
          question['prompt'] ??
          question['question'] ??
          question['text'],
    );
    final answer = s(
      question['student_answer'] ??
          question['answer'] ??
          question['response'] ??
          question['given_answer'],
    );
    final type = s(question['question_type'] ?? question['type']);
    final autoScore = s(
      question['score'] ?? question['auto_score'] ?? question['points_awarded'],
    );
    final maxPts = s(question['points'] ?? question['max_points']);
    final correct = s(
      question['correct_answer'] ??
          question['correct_option'] ??
          question['expected_answer'],
    );
    final correctness = _answerCorrectness(question);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: correctness == true
              ? _green.withValues(alpha: 0.45)
              : correctness == false
              ? AppColors.error.withValues(alpha: 0.45)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${l.t('Swali', 'Q')} ${index + 1}',
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: palette.muted,
                ),
              ),
              if (type.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.chip,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    type.replaceAll('_', ' '),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: palette.muted,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (correctness == true)
                const Icon(Icons.check_circle_rounded, color: _green, size: 24)
              else if (correctness == false)
                const Icon(
                  Icons.cancel_rounded,
                  color: AppColors.error,
                  size: 24,
                )
              else if (manual)
                Text(
                  l.t('Andika', 'Manual'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _orange,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            prompt.isEmpty ? '—' : prompt,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l.t('Jibu la mwanafunzi', 'Student answer'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: palette.muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            answer.isEmpty ? '—' : answer,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13.5,
              height: 1.35,
              color: palette.text,
            ),
          ),
          if (!manual && correct.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${l.t('Sahihi', 'Correct')}: $correct',
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12.5,
                color: palette.muted,
              ),
            ),
          ],
          if (!manual && autoScore.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '${l.t('Alama', 'Score')}: $autoScore'
              '${maxPts.isNotEmpty ? ' / $maxPts' : ''}',
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _green,
              ),
            ),
          ],
          if (manual &&
              canUpdate &&
              markCtrl != null &&
              feedbackCtrl != null) ...[
            const SizedBox(height: 12),
            BoardTextField(
              label: maxPts.isEmpty
                  ? l.t('Alama', 'Marks')
                  : '${l.t('Alama', 'Marks')} (max $maxPts)',
              controller: markCtrl!,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 10),
            BoardTextField(
              label: l.t('Maoni', 'Feedback'),
              controller: feedbackCtrl!,
              maxLines: 3,
            ),
          ],
        ],
      ),
    );
  }
}
