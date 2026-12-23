import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import '../data/teacher_provider.dart';

const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _blue = Color(0xFF1565C0);
const _teal = Color(0xFF00897B);
const _purple = Color(0xFF7E57C2);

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

String _subjectName(Map<String, dynamic> sub) {
  final name = s(sub['subject_name']).isNotEmpty
      ? s(sub['subject_name'])
      : s(sub['subject']);
  return name.isEmpty ? s(sub['subject_code']) : name;
}

String _classLabel(Map<String, dynamic> sub) {
  var cls = s(sub['class_label']);
  if (cls.isEmpty) {
    cls = [
      s(sub['class_name'] ?? sub['class']),
      s(sub['subclass_name'] ?? sub['subclass']),
    ].where((e) => e.isNotEmpty).join(' ');
  }
  return _cleanClassLabel(cls);
}

String _initialOf(String name) {
  final t = name.trim();
  if (t.isEmpty) return '?';
  return t[0].toUpperCase();
}

/// My Subjects — lists every class-subject the teacher teaches.
class TeacherMySubjectsScreen extends StatefulWidget {
  const TeacherMySubjectsScreen({super.key});

  @override
  State<TeacherMySubjectsScreen> createState() =>
      _TeacherMySubjectsScreenState();
}

class _TeacherMySubjectsScreenState extends State<TeacherMySubjectsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _subjects = const [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _subjects;
    return _subjects.where((sub) {
      final hay =
          '${_subjectName(sub)} ${_classLabel(sub)} ${s(sub['subject_code'])}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().subjects();
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final list = asMaps(data['subjects']).isNotEmpty
          ? asMaps(data['subjects'])
          : asMaps(data['class_subjects']).isNotEmpty
              ? asMaps(data['class_subjects'])
              : asMaps(res['subjects']);
      setState(() {
        _subjects = list;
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

  Future<void> _openSubject(Map<String, dynamic> sub) async {
    final l = context.read<LocaleProvider>();
    final teacher = context.read<TeacherProvider>();
    final canAdd = teacher.can('can_add_results');
    final palette = context.palette;
    final classLabel = _classLabel(sub);

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).padding.bottom;
        final actions = <({IconData icon, Color color, String title, String route})>[
          (
            icon: Icons.visibility_rounded,
            color: _blue,
            title: l.t('Angalia matokeo', 'View Results'),
            route: '/teacher/m/view-subject-results',
          ),
          if (canAdd) ...[
            (
              icon: Icons.playlist_add_check_rounded,
              color: _green,
              title: l.t('Ongeza matokeo', 'Add Results'),
              route: '/teacher/m/subject-results',
            ),
            (
              icon: Icons.edit_note_rounded,
              color: _orange,
              title: l.t('Hariri matokeo', 'Edit Results'),
              route: '/teacher/m/edit-subject-results',
            ),
          ],
          (
            icon: Icons.groups_rounded,
            color: _teal,
            title: l.t('Wanafunzi', 'Students'),
            route: '/teacher/m/subject-students',
          ),
          (
            icon: Icons.description_rounded,
            color: _purple,
            title: l.t('Notes', 'Notes'),
            route: '/teacher/m/subject-notes',
          ),
          (
            icon: Icons.history_edu_rounded,
            color: _blue,
            title: l.t('Past Papers', 'Past Papers'),
            route: '/teacher/m/past-papers',
          ),
        ];

        return Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Column(
                    children: [
                      Text(
                        _subjectName(sub),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                      if (classLabel.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          classLabel,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, indent: 56, color: palette.border),
                  ListTile(
                    leading: Icon(actions[i].icon, color: actions[i].color),
                    title: Text(
                      actions[i].title,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.push(actions[i].route);
                    },
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    minVerticalPadding: 14,
                  ),
                ],
                const SizedBox(height: 4),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final filtered = _filtered;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _subjects.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_subjects.isEmpty) {
      body = AppEmptyState(
        title: l.t('Huna masomo bado', 'No subjects yet'),
      );
    } else {
      body = Column(
        children: [
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.t('Tafuta somo\u2026', 'Search subject\u2026'),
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
          Expanded(
            child: filtered.isEmpty
                ? AppEmptyState(
                    title: l.t('Hakuna matokeo', 'No matches'),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    color: AppColors.primary,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
                      itemCount: filtered.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        if (i == 0) {
                          return Text(
                            l.t(
                              'Masomo \u00B7 ${filtered.length}',
                              'Subjects \u00B7 ${filtered.length}',
                            ),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: palette.muted,
                            ),
                          );
                        }
                        final sub = filtered[i - 1];
                        return _SubjectCard(
                          subject: sub,
                          onTap: () => _openSubject(sub),
                        );
                      },
                    ),
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Masomo yangu', 'My Subjects'),
      subtitle: l.t('Masomo ninayofundisha', 'Subjects I teach'),
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _subjects.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: body,
    );
  }
}

class _SubjectCard extends StatelessWidget {
  final Map<String, dynamic> subject;
  final VoidCallback onTap;

  const _SubjectCard({required this.subject, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final name = _subjectName(subject);
    final cls = _classLabel(subject);
    final code = s(subject['subject_code']);
    final students = asInt(
      subject['total_students'] ??
          subject['students_count'] ??
          subject['student_count'],
    );
    final duo = subject['is_duo_subject'] == true || subject['is_duo'] == true;

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border, width: 0.8),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _initialOf(name),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _orange,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (cls.isNotEmpty) cls,
                        if (code.isNotEmpty) code,
                        if (duo) 'DUO',
                        if (students != null)
                          '$students ${l.t('wanafunzi', 'students')}',
                      ].join(' \u00B7 '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}
