import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _mutedStatus = Color(0xFF757575);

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

String _studentName(Map<String, dynamic> st) {
  final full = s(st['full_name']);
  if (full.isNotEmpty) return full;
  return [
    s(st['first_name']),
    s(st['middle_name']),
    s(st['last_name']),
  ].where((e) => e.isNotEmpty).join(' ');
}

String _studentMeta(Map<String, dynamic> st) {
  return [
    if (s(st['examination_number']).isNotEmpty) s(st['examination_number']),
    if (s(st['date_of_birth']).isNotEmpty) s(st['date_of_birth']),
  ].join(' · ');
}

String _initialOf(String name) {
  final t = name.trim();
  if (t.isEmpty) return '?';
  return t[0].toUpperCase();
}

/// Subject Students — pick subject, then Past Papers–style student list.
class TeacherSubjectStudentsScreen extends StatefulWidget {
  const TeacherSubjectStudentsScreen({super.key});

  @override
  State<TeacherSubjectStudentsScreen> createState() =>
      _TeacherSubjectStudentsScreenState();
}

class _TeacherSubjectStudentsScreenState
    extends State<TeacherSubjectStudentsScreen> {
  bool _loadingSubjects = true;
  bool _loadingStudents = false;
  String? _error;
  List<Map<String, dynamic>> _subjects = const [];
  List<Map<String, dynamic>> _students = const [];
  Map<String, dynamic>? _subject;
  int _activeCount = 0;
  int _totalCount = 0;
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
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
    if (q.isEmpty) return _students;
    return _students.where((st) {
      final hay = [
        _studentName(st),
        _studentMeta(st),
        s(st['examination_number']),
        s(st['gender']),
        s(st['date_of_birth']),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _bootstrap() async {
    await _loadSubjects();
    if (!mounted || _subjects.isEmpty) return;
    Map<String, dynamic>? initial;
    for (final sub in _subjects) {
      if ((asInt(sub['students_count']) ?? 0) > 0) {
        initial = sub;
        break;
      }
    }
    initial ??= _subjects.first;
    await _selectSubject(initial);
  }

  Future<void> _loadSubjects() async {
    setState(() {
      _loadingSubjects = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().subjectStudentSubjects();
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final list = asMaps(data['subjects']).isNotEmpty
          ? asMaps(data['subjects'])
          : asMaps(res['subjects']);
      setState(() {
        _subjects = list;
        _loadingSubjects = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loadingSubjects = false;
      });
    }
  }

  Future<void> _selectSubject(Map<String, dynamic> sub) async {
    setState(() {
      _subject = sub;
      _loadingStudents = true;
      _error = null;
      _students = const [];
      _activeCount = 0;
      _totalCount = 0;
    });
    final id = _classSubjectId(sub);
    if (id == null) {
      setState(() => _loadingStudents = false);
      return;
    }
    try {
      final res = await context.read<TeacherApi>().subjectStudents(id);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final list = asMaps(data['students']).isNotEmpty
          ? asMaps(data['students'])
          : asMaps(res['students']);
      setState(() {
        _students = list;
        _activeCount = asInt(data['active_enrollment_count'] ??
                res['active_enrollment_count']) ??
            list.where((e) => e['can_enter_result'] == true).length;
        _totalCount = asInt(data['total_students'] ?? res['total_students']) ??
            list.length;
        _loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _students = const [];
        _loadingStudents = false;
      });
    }
  }

  Future<void> _pickSubject() async {
    final l = context.read<LocaleProvider>();
    if (_subjects.isEmpty) return;
    final p = await pickFromSheet(
      context: context,
      title: l.t('Chagua somo', 'Select subject'),
      options: [
        for (final sub in _subjects)
          AppPickerOption(
            id: '${_classSubjectId(sub) ?? ''}',
            label: _subjectTitle(sub),
            subtitle: (asInt(sub['students_count']) ?? 0) > 0
                ? l.t(
                    '${asInt(sub['students_count'])} wanafunzi',
                    '${asInt(sub['students_count'])} students',
                  )
                : null,
            icon: Icons.menu_book_rounded,
            iconColor: _orange,
          ),
      ],
    );
    if (!mounted || p == null || p.id.isEmpty) return;
    final id = int.tryParse(p.id);
    for (final sub in _subjects) {
      if (_classSubjectId(sub) == id) {
        await _selectSubject(sub);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final filtered = _filtered;

    String? subtitle;
    if (_subject != null) {
      final bits = <String>[_subjectTitle(_subject!)];
      if (_totalCount > 0) {
        bits.add(
          l.t(
            'Active: $_activeCount / $_totalCount',
            'Active: $_activeCount / $_totalCount',
          ),
        );
      }
      subtitle = bits.join(' · ');
    } else {
      subtitle = l.t('Wanafunzi wa somo', 'Subject students');
    }

    Widget listBody;
    if (_loadingSubjects) {
      listBody = const SkeletonList();
    } else if (_error != null && _subjects.isEmpty) {
      listBody = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _bootstrap,
      );
    } else if (_subjects.isEmpty) {
      listBody = AppEmptyState(
        title: l.t('Hakuna masomo', 'No teaching subjects'),
        subtitle: l.t(
          'Huna masomo ya kufundisha yanayoonekana hapa.',
          'No active teaching subjects to show.',
        ),
      );
    } else {
      listBody = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: AppSheetField(
              label: l.t('Somo', 'Subject'),
              value: _subject == null ? null : _subjectTitle(_subject!),
              placeholder: l.t('Chagua somo', 'Select subject'),
              onTap: _pickSubject,
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                _error!,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  color: AppColors.error,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.t(
                    'Tafuta jina au namba…',
                    'Search name or number…',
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
          Expanded(
            child: _loadingStudents
                ? const SkeletonList()
                : RefreshIndicator(
                    onRefresh: () async {
                      if (_subject != null) await _selectSubject(_subject!);
                    },
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.sizeOf(context).height * 0.12,
                              ),
                              AppEmptyState(
                                title: _students.isEmpty
                                    ? l.t(
                                        'Hakuna wanafunzi',
                                        'No students',
                                      )
                                    : l.t(
                                        'Hakuna matokeo',
                                        'No matches',
                                      ),
                                subtitle: _students.isEmpty
                                    ? l.t(
                                        'Hakuna walioandikishwa kwa somo hili.',
                                        'No enrollments for this subject.',
                                      )
                                    : l.t(
                                        'Jaribu neno lingine la kutafuta.',
                                        'Try a different search term.',
                                      ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: filtered.length,
                            itemBuilder: (context, i) {
                              final st = filtered[i];
                              final active = st['can_enter_result'] == true;
                              final status = s(st['enrollment_status']);
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom:
                                      i == filtered.length - 1 ? 0 : 10,
                                ),
                                child: _StudentCard(
                                  name: _studentName(st),
                                  gender: s(st['gender']),
                                  details: _studentMeta(st),
                                  photoUrl: s(st['photo']),
                                  status: status.isEmpty
                                      ? (active
                                          ? l.t('Active', 'Active')
                                          : l.t('Inactive', 'Inactive'))
                                      : status,
                                  statusOk: active,
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Students', 'Students'),
      subtitle: subtitle,
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _students.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: listBody,
    );
  }
}

/// Clean row: photo, name + gender, index · DOB, Active/Inactive.
class _StudentCard extends StatelessWidget {
  final String name;
  final String gender;
  final String details;
  final String photoUrl;
  final String status;
  final bool statusOk;

  const _StudentCard({
    required this.name,
    required this.gender,
    required this.details,
    required this.photoUrl,
    required this.status,
    required this.statusOk,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final statusColor = statusOk ? _green : _mutedStatus;

    return Opacity(
      opacity: statusOk ? 1.0 : 0.78,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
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
            _Avatar(name: name, photoUrl: photoUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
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
                      ),
                      if (gender.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          gender,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: palette.muted,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                        height: 1.25,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        statusOk
                            ? Icons.check_circle_rounded
                            : Icons.remove_circle_outline_rounded,
                        size: 14,
                        color: statusColor,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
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

class _Avatar extends StatelessWidget {
  final String name;
  final String photoUrl;

  const _Avatar({required this.name, required this.photoUrl});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPhoto = photoUrl.startsWith('http');
    final fallback = Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.chip,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _initialOf(name),
        style: const TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColors.primary,
        ),
      ),
    );
    if (!hasPhoto) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        photoUrl,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
