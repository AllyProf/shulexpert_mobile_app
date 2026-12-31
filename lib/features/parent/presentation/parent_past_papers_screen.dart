import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../data/parent_api.dart';
import '../data/parent_provider.dart';
import 'parent_home_packages_screen.dart';

class ParentPastPapersScreen extends StatefulWidget {
  final bool notes;

  const ParentPastPapersScreen({super.key, this.notes = false});

  @override
  State<ParentPastPapersScreen> createState() => _ParentPastPapersScreenState();
}

class _ParentPastPapersScreenState extends State<ParentPastPapersScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _children = const [];

  String _childName(Map<String, dynamic> c) {
    final full = '${c['full_name'] ?? c['student_name'] ?? c['name'] ?? ''}'
        .trim();
    if (full.isNotEmpty) return full;
    return ['${c['first_name'] ?? ''}'.trim(), '${c['last_name'] ?? ''}'.trim()]
        .where((e) => e.isNotEmpty)
        .join(' ');
  }

  String _childClass(Map<String, dynamic> c) {
    return '${c['class_label'] ?? c['subclass_name'] ?? c['subclass'] ?? c['class_name'] ?? c['class'] ?? ''}'
        .trim()
        .replaceAll(' - ', ' ');
  }

  String _childCountBadge(Map<String, dynamic> c) {
    final label = widget.notes
        ? '${c['notes_label'] ?? c['count_label'] ?? c['label'] ?? ''}'.trim()
        : '${c['past_papers_label'] ?? c['count_label'] ?? c['label'] ?? ''}'
              .trim();
    if (label.isNotEmpty) return label.toUpperCase();
    final raw = widget.notes
        ? (c['notes_count'] ??
              c['note_count'] ??
              c['files_count'] ??
              c['total_count'] ??
              c['count'] ??
              c['unread_count'])
        : (c['past_papers_count'] ??
              c['past_paper_count'] ??
              c['papers_count'] ??
              c['notes_count'] ??
              c['files_count'] ??
              c['total_count'] ??
              c['count'] ??
              c['unread_count']);
    if (raw == null) {
      return widget.notes ? 'VIEW NOTES' : 'VIEW PAST PAPERS';
    }
    final n = int.tryParse('$raw') ?? 0;
    if (widget.notes) return n == 1 ? '1 NOTE' : '$n NOTES';
    return n == 1 ? '1 PAST PAPER' : '$n PAST PAPERS';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final parent = context.read<ParentProvider>();
      if (widget.notes) {
        parent.markNotesRead();
      } else {
        parent.markPastPapersRead();
      }
      _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<ParentApi>();
      Map<String, dynamic> res;
      try {
        res = await api.learning(kind: widget.notes ? 'note' : 'past_paper');
      } catch (_) {
        res = widget.notes ? await api.notes() : await api.pastPapers();
      }
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final rawChildren =
          data['children'] ??
          res['children'] ??
          data['students'] ??
          res['students'];
      final children = rawChildren is List
          ? rawChildren
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : context.read<AuthProvider>().children;
      if (!mounted) return;
      setState(() {
        _children = children;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_children.isEmpty) {
      body = AppEmptyState(
        title: locale.t('Hakuna watoto', 'No children found'),
        subtitle: widget.notes
            ? locale.t(
                'Maelezo ya masomo yataonekana hapa yakipakiwa.',
                'Subject notes will appear here once uploaded.',
              )
            : locale.t(
                'Mitihani ya zamani itaonekana hapa ikipakiwa.',
                'Past papers will appear here once uploaded.',
              ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: _children.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final c = _children[i];
            final studentId = int.tryParse('${c['studentID'] ?? ''}');
            final name = _childName(c);
            final cls = _childClass(c);
            final badge = _childCountBadge(c);
            return _ChildResourceCard(
              name: name,
              classLabel: cls,
              badgeText: badge,
              onTap: studentId == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _ChildSubjectsPage(
                          notes: widget.notes,
                          studentId: studentId,
                          studentName: name,
                          classLabel: cls,
                          allChildren: _children,
                        ),
                      ),
                    ),
            );
          },
        ),
      );
    }

    return AppScreenScaffold(
      title: widget.notes
          ? locale.t('Maelezo / Notes', 'Notes')
          : locale.t('Past Papers', 'Past Papers'),
      subtitle: locale.t('Chagua mtoto kuona masomo', 'Select a child'),
      body: ColoredBox(color: palette.page, child: body),
    );
  }
}

class _ChildResourceCard extends StatelessWidget {
  final String name;
  final String classLabel;
  final String badgeText;
  final VoidCallback? onTap;

  const _ChildResourceCard({
    required this.name,
    required this.classLabel,
    required this.badgeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final blushBg = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.14)
        : const Color(0xFFFFF5F5);
    final blushBorder = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.3)
        : const Color(0xFFF2D0D0);

    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: blushBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: blushBorder, width: 0.9),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 26,
                  color: ink,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? '—' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    if (classLabel.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        classLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                          color: ink.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                    if (badgeText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: blushBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: blushBorder, width: 0.9),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.muted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChildSubjectsPage extends StatefulWidget {
  final bool notes;
  final int studentId;
  final String studentName;
  final String classLabel;
  final List<Map<String, dynamic>> allChildren;

  const _ChildSubjectsPage({
    required this.notes,
    required this.studentId,
    required this.studentName,
    required this.classLabel,
    required this.allChildren,
  });

  @override
  State<_ChildSubjectsPage> createState() => _ChildSubjectsPageState();
}

class _ChildSubjectsPageState extends State<_ChildSubjectsPage> {
  late int _studentId;
  late String _studentName;
  late String _classLabel;

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _subjects = const [];

  int? _expandedSubjectId;
  final Map<int, List<Map<String, dynamic>>> _subjectFiles = {};
  final Set<int> _loadingSubjects = {};
  final Map<int, String> _subjectErrors = {};
  final Set<String> _busyFileKeys = {};

  int? _subjectIdOf(Map<String, dynamic> sub) => int.tryParse(
    '${sub['class_subjectID'] ?? sub['class_subject_id'] ?? sub['id'] ?? ''}',
  );

  int _countOf(Map<String, dynamic> sub) {
    final raw = widget.notes
        ? (sub['notes_count'] ?? sub['note_count'] ?? sub['count'] ?? 0)
        : (sub['past_paper_count'] ??
              sub['papers_count'] ??
              sub['notes_count'] ??
              sub['count'] ??
              0);
    return int.tryParse('$raw') ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _studentId = widget.studentId;
    _studentName = widget.studentName;
    _classLabel = widget.classLabel;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSubjects());
  }

  Future<void> _loadSubjects() async {
    setState(() {
      _loading = true;
      _error = null;
      _expandedSubjectId = null;
      _subjectFiles.clear();
      _subjectErrors.clear();
    });
    try {
      final api = context.read<ParentApi>();
      Map<String, dynamic> res;
      try {
        res = await api.learningSubjects(
          studentId: _studentId,
          kind: widget.notes ? 'note' : 'past_paper',
        );
      } catch (_) {
        res = widget.notes
            ? await api.noteSubjects(_studentId)
            : await api.pastPaperSubjects(_studentId);
      }
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final rawSubs = res['subjects'] ?? data['subjects'];
      final subjects = rawSubs is List
          ? rawSubs
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _subjects = subjects;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _loadFilesForSubject(int classSubjectId) async {
    setState(() {
      _loadingSubjects.add(classSubjectId);
      _subjectErrors.remove(classSubjectId);
    });
    try {
      final api = context.read<ParentApi>();
      Map<String, dynamic> res;
      try {
        res = await api.learningFiles(
          studentId: _studentId,
          classSubjectId: classSubjectId,
          kind: widget.notes ? 'note' : 'past_paper',
        );
      } catch (_) {
        res = widget.notes
            ? await api.noteFiles(
                studentId: _studentId,
                classSubjectId: classSubjectId,
              )
            : await api.pastPaperFiles(
                studentId: _studentId,
                classSubjectId: classSubjectId,
              );
      }
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final rawList = widget.notes
          ? (res['notes'] ?? data['notes'] ?? res['files'] ?? data['files'])
          : (res['past_papers'] ??
                data['past_papers'] ??
                res['notes'] ??
                data['notes'] ??
                res['papers'] ??
                data['papers'] ??
                res['files'] ??
                data['files']);
      final files = rawList is List
          ? rawList
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _subjectFiles[classSubjectId] = files;
        _loadingSubjects.remove(classSubjectId);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSubjects.remove(classSubjectId);
        _subjectErrors[classSubjectId] = friendlyError(e);
      });
    }
  }

  Future<void> _toggleSubject(Map<String, dynamic> sub) async {
    final csId = _subjectIdOf(sub);
    if (csId == null) return;
    if (_expandedSubjectId == csId) {
      setState(() => _expandedSubjectId = null);
      return;
    }
    setState(() => _expandedSubjectId = csId);
    if (_subjectFiles.containsKey(csId)) return;
    await _loadFilesForSubject(csId);
  }

  Future<void> _switchChild(LocaleProvider locale) async {
    if (widget.allChildren.length < 2) return;
    final picked = await showAppPickerSheet(
      context: context,
      title: locale.t('Chagua mtoto', 'Choose child'),
      searchHint: locale.t('Tafuta…', 'Search'),
      options: [
        for (final c in widget.allChildren)
          AppPickerOption(
            id: '${c['studentID']}',
            label:
                '${c['full_name'] ?? c['student_name'] ?? c['name'] ?? ''}'
                    .trim(),
            subtitle:
                '${c['class_label'] ?? c['subclass_name'] ?? c['class_name'] ?? ''}'
                    .trim(),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    final next = widget.allChildren.firstWhere(
      (c) => '${c['studentID']}' == picked.id,
      orElse: () => widget.allChildren.first,
    );
    final nextId = int.tryParse('${next['studentID'] ?? ''}');
    if (nextId == null) return;
    setState(() {
      _studentId = nextId;
      _studentName =
          '${next['full_name'] ?? next['student_name'] ?? next['name'] ?? ''}'
              .trim();
      _classLabel =
          '${next['class_label'] ?? next['subclass_name'] ?? next['class_name'] ?? ''}'
              .trim()
              .replaceAll(' - ', ' ');
    });
    await _loadSubjects();
  }

  Future<void> _openOrDownload(
    Map<String, dynamic> item,
    Map<String, dynamic> sub, {
    required bool inline,
    required LocaleProvider locale,
  }) async {
    final noteId = int.tryParse(
      '${item['noteID'] ?? item['note_id'] ?? item['id'] ?? ''}',
    );
    if (noteId == null) return;
    final busyKey = '${inline ? 'view' : 'dl'}_$noteId';
    if (_busyFileKeys.contains(busyKey)) return;

    setState(() => _busyFileKeys.add(busyKey));
    showAppToast(
      context,
      inline
          ? locale.t('Inafungua faili…', 'Opening file…')
          : locale.t('Inapakua faili…', 'Downloading file…'),
      animate: false,
    );

    try {
      final actions = item['actions'] is Map
          ? (item['actions'] as Map).cast<String, dynamic>()
          : const <String, dynamic>{};
      final directUrl = inline
          ? '${item['view_url'] ?? actions['view'] ?? ''}'
          : '${item['download_url'] ?? actions['download'] ?? ''}';
      final api = context.read<ParentApi>();
      final res = widget.notes
          ? await api.noteFile(noteId, inline: inline, directUrl: directUrl)
          : await api.pastPaperFile(
              noteId,
              inline: inline,
              directUrl: directUrl,
            );
      if (!mounted) return;
      await handleParentFileResponse(
        context,
        res: res,
        inline: inline,
        fallbackTitle: cleanDocumentTitle(
          '${item['title'] ?? sub['subject_name'] ?? (widget.notes ? 'Note' : 'Past Paper')}',
        ),
        fallbackFilename: '${item['original_filename'] ?? ''}',
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busyFileKeys.remove(busyKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _loadSubjects,
      );
    } else if (_subjects.isEmpty) {
      body = AppEmptyState(
        title: locale.t('Hakuna masomo', 'No subjects found'),
        subtitle: locale.t(
          'Masomo ya mwanafunzi yataonekana hapa.',
          'Subjects for this student will appear here.',
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadSubjects,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            for (final sub in _subjects)
              Builder(
                builder: (context) {
                  final csId = _subjectIdOf(sub) ?? -1;
                  final isOpen = _expandedSubjectId == csId;
                  final count = _countOf(sub);
                  final files = _subjectFiles[csId] ?? const [];
                  final loadingSub = _loadingSubjects.contains(csId);
                  final subErr = _subjectErrors[csId];

                  return ParentSubjectAccordionCard(
                    initials: '${sub['subject_initials'] ?? ''}'.trim(),
                    subjectName: '${sub['subject_name'] ?? sub['name'] ?? ''}'
                        .trim(),
                    subjectCode: '${sub['subject_code'] ?? ''}'.trim(),
                    teacherName: '${sub['teacher_name'] ?? ''}'.trim(),
                    count: count,
                    expanded: isOpen,
                    loading: loadingSub,
                    error: subErr,
                    onRetry: csId > 0 ? () => _loadFilesForSubject(csId) : null,
                    emptyText: widget.notes
                        ? locale.t(
                            'Hakuna maelezo kwa somo hili bado.',
                            'No notes uploaded for this subject yet.',
                          )
                        : locale.t(
                            'Hakuna past paper kwa somo hili bado.',
                            'No past papers uploaded for this subject yet.',
                          ),
                    onTap: () => _toggleSubject(sub),
                    children: [
                      for (final item in files)
                        ParentResourceCard(
                          initials:
                              '${item['subject_initials'] ?? sub['subject_initials'] ?? ''}'
                                  .trim(),
                          subject:
                              '${item['subject_name'] ?? sub['subject_name'] ?? ''}'
                                  .trim(),
                          title: cleanDocumentTitle(
                            '${item['title'] ?? sub['subject_name'] ?? ''}',
                          ),
                          classLabel: '${item['class_label'] ?? _classLabel}'
                              .trim(),
                          teacher:
                              '${item['teacher_name'] ?? item['teacher'] ?? sub['teacher_name'] ?? ''}'
                                  .trim(),
                          extraMeta:
                              '${item['year'] ?? item['created_at'] ?? ''}'
                                  .trim(),
                          extraMetaIcon: widget.notes
                              ? Icons.sticky_note_2_outlined
                              : Icons.history_edu_rounded,
                          viewing: _busyFileKeys.contains(
                            'view_${item['noteID'] ?? item['note_id'] ?? item['id']}',
                          ),
                          downloading: _busyFileKeys.contains(
                            'dl_${item['noteID'] ?? item['note_id'] ?? item['id']}',
                          ),
                          onView: () => _openOrDownload(
                            item,
                            sub,
                            inline: true,
                            locale: locale,
                          ),
                          onDownload: () => _openOrDownload(
                            item,
                            sub,
                            inline: false,
                            locale: locale,
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: _studentName.isEmpty
          ? locale.t('Masomo', 'Subjects')
          : _studentName,
      subtitle: _classLabel.isEmpty
          ? (widget.notes
                ? locale.t('Chagua somo kuona notes', 'Select a subject')
                : locale.t('Chagua somo kuona past papers', 'Select a subject'))
          : _classLabel,
      actions: [
        if (widget.allChildren.length > 1)
          IconButton(
            tooltip: locale.t('Badili mtoto', 'Switch child'),
            onPressed: () => _switchChild(locale),
            icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
          ),
      ],
      body: ColoredBox(color: palette.page, child: body),
    );
  }
}
