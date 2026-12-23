import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import '../../../core/api/api_exception.dart';

import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../data/parent_api.dart';

class ParentLearningScreen extends StatefulWidget {
  final String kind; // note | past_paper

  const ParentLearningScreen({super.key, required this.kind});

  @override
  State<ParentLearningScreen> createState() => _ParentLearningScreenState();
}

class _ParentLearningScreenState extends State<ParentLearningScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _children = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().learning(kind: widget.kind);
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final list = data['children'];
      if (!mounted) return;
      setState(() {
        _children = list is List
            ? list
                  .whereType<Map>()
                  .map((e) => e.cast<String, dynamic>())
                  .toList()
            : const [];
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

  Future<void> _openChild(Map<String, dynamic> child) async {
    final studentId = int.tryParse('${child['studentID']}');
    if (studentId == null) return;
    try {
      final res = await context.read<ParentApi>().learningSubjects(
        studentId: studentId,
        kind: widget.kind,
      );
      final subjects = (res['subjects'] is List)
          ? (res['subjects'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : ((res['data'] is Map && (res['data'] as Map)['subjects'] is List)
                ? ((res['data'] as Map)['subjects'] as List)
                      .whereType<Map>()
                      .map((e) => e.cast<String, dynamic>())
                      .toList()
                : <Map<String, dynamic>>[]);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _SubjectsPage(
            kind: widget.kind,
            studentId: studentId,
            studentName: '${child['full_name'] ?? ''}',
            subjects: subjects,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final isNote = widget.kind == 'note';
    return AppScreenScaffold(
      title: isNote
          ? locale.t('Maelezo / Notes', 'Notes')
          : locale.t('Past papers', 'Past papers'),
      subtitle: locale.t('Kujifunza', 'Learning'),
      body: _loading
          ? const SkeletonList()
          : _error != null
          ? AppEmptyState(title: _error!, imageHeight: 200)
          : _children.isEmpty
          ? AppEmptyState(
              title: locale.t('Hakuna data', 'No data yet'),
              subtitle: locale.t(
                'Hakuna maudhui yaliyopatikana.',
                'Nothing available right now.',
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: _children.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.68,
              ),
              itemBuilder: (context, i) {
                final c = _children[i];
                final unread =
                    int.tryParse('${c['unread_count'] ?? 0}') ?? 0;
                final color = isNote
                    ? const Color(0xFF00897B)
                    : const Color(0xFF78909C);
                return Material(
                  color: palette.chip,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openChild(c),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Badge(
                            isLabelVisible: unread > 0,
                            label: Text('$unread'),
                            child: Icon(
                              isNote
                                  ? Icons.sticky_note_2_rounded
                                  : Icons.history_edu_rounded,
                              color: color,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${c['full_name'] ?? ''}',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _SubjectsPage extends StatelessWidget {
  final String kind;
  final int studentId;
  final String studentName;
  final List<Map<String, dynamic>> subjects;

  const _SubjectsPage({
    required this.kind,
    required this.studentId,
    required this.studentName,
    required this.subjects,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    return AppScreenScaffold(
      title: studentName,
      subtitle: locale.t('Masomo', 'Subjects'),
      body: subjects.isEmpty
          ? AppEmptyState(
              title: locale.t('Hakuna masomo', 'No subjects'),
              subtitle: locale.t(
                'Masomo yataonekana hapa.',
                'Subjects will appear here.',
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: subjects.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.68,
              ),
              itemBuilder: (context, i) {
                final s = subjects[i];
                final unread =
                    int.tryParse('${s['unread_count'] ?? 0}') ?? 0;
                return Material(
                  color: palette.chip,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      final id = int.tryParse('${s['class_subjectID']}');
                      if (id == null) return;
                      final res = await context.read<ParentApi>().learningFiles(
                        studentId: studentId,
                        classSubjectId: id,
                        kind: kind,
                      );
                      final notes = (res['notes'] is List)
                          ? (res['notes'] as List)
                                .whereType<Map>()
                                .map((e) => e.cast<String, dynamic>())
                                .toList()
                          : <Map<String, dynamic>>[];
                      if (!context.mounted) return;
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => _FilesPage(
                            title: '${s['subject_name'] ?? ''}',
                            notes: notes,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Badge(
                            isLabelVisible: unread > 0,
                            label: Text('$unread'),
                            child: const Icon(
                              Icons.menu_book_rounded,
                              color: Color(0xFF7E57C2),
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${s['subject_name'] ?? ''}',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _FilesPage extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> notes;

  const _FilesPage({required this.title, required this.notes});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: title,
      subtitle: locale.t('Faili', 'Files'),
      body: notes.isEmpty
          ? AppEmptyState(
              title: locale.t('Hakuna faili', 'No files'),
              subtitle: locale.t(
                'Faili zitaonekana hapa zinapopakiwa.',
                'Files show up here when uploaded.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: notes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final n = notes[i];
                return AppListCard(
                  icon: Icons.picture_as_pdf_rounded,
                  iconColor: AppColors.primary,
                  title: '${n['title'] ?? n['original_filename'] ?? 'File'}',
                  category: '${n['file_kind'] ?? n['mime_type'] ?? ''}',
                  meta: '${n['original_filename'] ?? ''}',
                  status: locale.t('Inapatikana', 'Available'),
                  statusColor: AppColors.success,
                  trailing: '${n['file_size'] ?? ''}',
                );
              },
            ),
    );
  }
}
