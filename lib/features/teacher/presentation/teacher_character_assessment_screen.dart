import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

const _pink = Color(0xFFD81B60);
const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);

/// Character Assessment — hub, roster, assess, history.
class TeacherCharacterAssessmentScreen extends StatefulWidget {
  const TeacherCharacterAssessmentScreen({super.key});

  @override
  State<TeacherCharacterAssessmentScreen> createState() =>
      _TeacherCharacterAssessmentScreenState();
}

class _TeacherCharacterAssessmentScreenState
    extends State<TeacherCharacterAssessmentScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  Map<String, dynamic>? _assignment;
  int? _classId;
  String? _className;
  int? _subclassId;
  String? _subclassName;

  List<Map<String, dynamic>> _students = const [];
  bool _loadingStudents = false;
  String? _studentsError;

  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHub());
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

  List<Map<String, dynamic>> get _filteredStudents {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _students;
    return _students.where((st) {
      final name = s(st['full_name']).toLowerCase();
      final adm = s(st['admission_number']).toLowerCase();
      final sub = s(st['subclass_name']).toLowerCase();
      return name.contains(q) || adm.contains(q) || sub.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _assignments => asMaps(_data?['assignments']);
  List<Map<String, dynamic>> get _choices => asMaps(_data?['choices']);
  List<Map<String, dynamic>> get _mainClasses => asMaps(_data?['main_classes']);

  List<Map<String, dynamic>> get _classOptions {
    final seen = <int>{};
    final out = <Map<String, dynamic>>[];
    for (final a in _assignments) {
      final id = asInt(a['classID']);
      if (id == null || seen.contains(id)) continue;
      seen.add(id);
      out.add({
        'classID': id,
        'class_name': s(a['class_name']),
      });
    }
    if (out.isEmpty) {
      for (final c in _mainClasses) {
        final id = asInt(c['classID']);
        if (id == null || seen.contains(id)) continue;
        seen.add(id);
        out.add(c);
      }
    }
    return out;
  }

  List<Map<String, dynamic>> _subclassOptions(int classId) {
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final a in _assignments) {
      if (asInt(a['classID']) != classId) continue;
      if (a['is_all_groups'] == true || asInt(a['subclassID']) == null) {
        continue;
      }
      final sid = asInt(a['subclassID'])!;
      final key = '$sid';
      if (seen.contains(key)) continue;
      seen.add(key);
      out.add({
        'subclassID': sid,
        'subclass_name': s(a['subclass_name']),
      });
    }
    if (out.isEmpty) {
      for (final sc in asMaps(_data?['subclasses'])) {
        if (asInt(sc['classID']) != classId) continue;
        final sid = asInt(sc['subclassID']);
        if (sid == null || seen.contains('$sid')) continue;
        seen.add('$sid');
        out.add(sc);
      }
    }
    return out;
  }

  Map<String, dynamic>? _pickAssignment(int classId, int? subclassId) {
    Map<String, dynamic>? allGroups;
    for (final a in _assignments) {
      if (asInt(a['classID']) != classId) continue;
      if (subclassId != null && asInt(a['subclassID']) == subclassId) {
        return a;
      }
      if (a['is_all_groups'] == true || asInt(a['subclassID']) == null) {
        allGroups = a;
      }
    }
    return allGroups;
  }

  Future<void> _loadHub() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page('/character-assessment');
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      setState(() {
        _data = asMap(res['data'] ?? res);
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

  Future<void> _loadStudents() async {
    final assignment = _assignment;
    final classId = _classId;
    final timetableId = asInt(assignment?['timetableID']);
    if (assignment == null || classId == null || timetableId == null) return;
    setState(() {
      _loadingStudents = true;
      _studentsError = null;
    });
    try {
      final res = await context.read<TeacherApi>().page(
        '/character-assessment/students',
        query: {
          'classID': classId,
          'timetableID': timetableId,
          if (_subclassId != null) 'subclassID': _subclassId,
        },
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      setState(() {
        _students = asMaps(res['students'] ?? res['data'] ?? res);
        _loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStudents = false;
        _studentsError = e is FormError ? e.message : friendlyError(e);
        _students = const [];
      });
    }
  }

  Future<void> _pickClass() async {
    final l = context.read<LocaleProvider>();
    final opts = _classOptions;
    if (opts.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna darasa lililowekwa', 'No assigned classes'),
        error: true,
      );
      return;
    }
    final p = await pickFromSheet(
      context: context,
      title: l.t('Darasa', 'Main class'),
      options: [
        for (final c in opts)
          AppPickerOption(
            id: '${asInt(c['classID'])}',
            label: s(c['class_name']),
          ),
      ],
    );
    if (p == null || !mounted) return;
    final id = int.tryParse(p.id);
    setState(() {
      _classId = id;
      _className = p.label;
      _subclassId = null;
      _subclassName = null;
      _assignment = id == null ? null : _pickAssignment(id, null);
      _students = const [];
    });
    final subs = id == null ? const <Map<String, dynamic>>[] : _subclassOptions(id);
    if (subs.length == 1) {
      setState(() {
        _subclassId = asInt(subs.first['subclassID']);
        _subclassName = s(subs.first['subclass_name']);
        _assignment = _pickAssignment(id!, _subclassId);
      });
    }
    if (_assignment != null) await _loadStudents();
  }

  Future<void> _pickSubclass() async {
    final l = context.read<LocaleProvider>();
    final classId = _classId;
    if (classId == null) {
      showAppToast(
        context,
        l.t('Chagua darasa kwanza', 'Pick a class first'),
        error: true,
      );
      return;
    }
    final subs = _subclassOptions(classId);
    final p = await pickFromSheet(
      context: context,
      title: l.t('Kikundi', 'Subclass / group'),
      options: [
        AppPickerOption(
          id: '',
          label: l.t('Makundi yote', 'All groups'),
        ),
        for (final sc in subs)
          AppPickerOption(
            id: '${asInt(sc['subclassID'])}',
            label: s(sc['subclass_name']),
          ),
      ],
    );
    if (p == null || !mounted) return;
    final sid = p.id.isEmpty ? null : int.tryParse(p.id);
    setState(() {
      _subclassId = sid;
      _subclassName = p.id.isEmpty ? null : p.label;
      _assignment = _pickAssignment(classId, sid);
    });
    if (_assignment != null) await _loadStudents();
  }

  Future<void> _openHistory(Map<String, dynamic> student) async {
    final l = context.read<LocaleProvider>();
    final studentId = asInt(student['studentID']);
    final timetableId = asInt(_assignment?['timetableID']);
    if (studentId == null || timetableId == null) return;
    try {
      final res = await context.read<TeacherApi>().page(
        '/character-assessment/history',
        query: {'studentID': studentId, 'timetableID': timetableId},
      );
      if (!mounted) return;
      final history = asMaps(res['history'] ?? res['data'] ?? res);
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: context.palette.sheet,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (ctx) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${l.t('Historia', 'History')} · ${s(student['full_name'])}',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                if (history.isEmpty)
                  Text(
                    l.t('Hakuna historia', 'No history yet'),
                    style: TextStyle(color: context.palette.muted),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: history.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final h = history[i];
                        final value = s(h['category_type']) == 'text'
                            ? s(h['description'])
                            : [
                                s(h['choice_name']),
                                if (h['choice_weight'] != null)
                                  'W:${h['choice_weight']}',
                              ].where((e) => e.isNotEmpty).join(' · ');
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            s(h['category_name']),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            value.isEmpty ? '—' : value,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              color: context.palette.muted,
                            ),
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
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _assessStudent(Map<String, dynamic> student) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    if (student['can_assess'] == false) {
      showAppToast(
        context,
        l.t('Huwezi kutathmini', 'Cannot assess this student'),
        error: true,
      );
      return;
    }
    final categories = asMaps(_assignment?['selected_categories']);
    if (categories.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna kategoria', 'No categories assigned'),
        error: true,
      );
      return;
    }
    final existing = {
      for (final a in asMaps(student['assessments']))
        if (asInt(a['categoryID']) != null) '${asInt(a['categoryID'])}': a,
    };
    final choiceIds = <String, String?>{};
    final choiceNames = <String, String?>{};
    final textCtrls = <String, TextEditingController>{};
    for (final c in categories) {
      final id = '${asInt(c['categoryID'])}';
      final prev = asMap(existing[id]);
      if (s(c['type']) == 'text') {
        textCtrls[id] = TextEditingController(text: s(prev['description']));
      } else {
        final cid = asInt(prev['choiceID'] ?? prev['choice_id']);
        choiceIds[id] = cid?.toString();
        final named = s(prev['choice_name']);
        if (named.isNotEmpty) {
          choiceNames[id] = named;
        } else if (cid != null) {
          for (final ch in _choices) {
            if (asInt(ch['choiceID']) == cid) {
              choiceNames[id] = s(ch['choice_name']);
              break;
            }
          }
        }
      }
    }

    String? msg;
    try {
      msg = await showFormSheet(
        context: context,
        title: s(student['full_name']),
        submitLabel: l.t('Hifadhi', 'Save'),
        fields: (ctx, set) => [
          for (final c in categories) ...[
            if (s(c['type']) == 'text')
              BoardTextField(
                label: '${s(c['name'])} *',
                controller: textCtrls['${asInt(c['categoryID'])}']!,
                maxLines: 3,
                hint: l.t('Andika...', 'Write...'),
              )
            else
              AppSheetField(
                label: '${s(c['name'])} *',
                value: choiceNames['${asInt(c['categoryID'])}'],
                placeholder: l.t('Chagua', 'Choose'),
                onTap: () async {
                  final p = await pickFromSheet(
                    context: ctx,
                    title: s(c['name']),
                    options: [
                      for (final ch in _choices)
                        AppPickerOption(
                          id: '${asInt(ch['choiceID'])}',
                          label: s(ch['choice_name']),
                          subtitle: ch['weight'] == null
                              ? null
                              : 'W:${ch['weight']}',
                        ),
                    ],
                  );
                  if (p == null) return;
                  set(() {
                    final id = '${asInt(c['categoryID'])}';
                    choiceIds[id] = p.id;
                    choiceNames[id] = p.label;
                  });
                },
              ),
          ],
        ],
        onSubmit: () async {
          final missing = <String>[];
          final cats = <Map<String, dynamic>>[];
          for (final c in categories) {
            final id = asInt(c['categoryID']);
            if (id == null) continue;
            final key = '$id';
            final name = s(c['name']);
            if (s(c['type']) == 'text') {
              final text = textCtrls[key]?.text.trim() ?? '';
              if (text.isEmpty) {
                missing.add(name);
                continue;
              }
              cats.add({'categoryID': id, 'description': text});
            } else {
              final choiceId = int.tryParse(choiceIds[key] ?? '');
              if (choiceId == null) {
                missing.add(name);
                continue;
              }
              cats.add({'categoryID': id, 'choiceID': choiceId});
            }
          }
          if (missing.isNotEmpty) {
            throw FormError(
              l.t(
                'Jaza sehemu: ${missing.join(', ')}',
                'Please fill: ${missing.join(', ')}',
              ),
            );
          }
          final studentId = asInt(student['studentID']);
          final timetableId = asInt(
            _assignment?['timetableID'] ??
                asMap(_assignment?['timetable'])['timetableID'],
          );
          if (studentId == null || timetableId == null) {
            throw FormError(
              l.t('Taarifa hazijakamilika', 'Missing student or timetable'),
            );
          }
          final res = await api.send('/character-assessment', {
            'assessments': [
              {
                'studentID': studentId,
                'timetableID': timetableId,
                'categories': cats,
              },
            ],
          });
          if (res['success'] == false) {
            throw FormError(
              s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
            );
          }
          return resultMessage(
            res,
            l.t('Tathmini imehifadhiwa', 'Assessment saved'),
          );
        },
      );
    } finally {
      // Wait for the sheet route/animation to release TextFields first.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      for (final c in textCtrls.values) {
        c.dispose();
      }
    }
    if (msg != null && mounted) {
      showAppToast(context, msg);
      await _loadStudents();
    }
  }

  Future<void> _saveAll() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final categories = asMaps(_assignment?['selected_categories']);
    final timetableId = asInt(_assignment?['timetableID']);
    if (timetableId == null || categories.isEmpty) return;

    final payload = <Map<String, dynamic>>[];
    for (final st in _students) {
      if (st['can_assess'] != true) continue;
      if (st['is_complete'] != true) continue;
      final cats = <Map<String, dynamic>>[];
      for (final a in asMaps(st['assessments'])) {
        final catId = asInt(a['categoryID']);
        if (catId == null) continue;
        final type = () {
          for (final c in categories) {
            if (asInt(c['categoryID']) == catId) return s(c['type']);
          }
          return '';
        }();
        if (type == 'text') {
          cats.add({
            'categoryID': catId,
            'description': s(a['description']),
          });
        } else if (asInt(a['choiceID']) != null) {
          cats.add({
            'categoryID': catId,
            'choiceID': asInt(a['choiceID']),
          });
        }
      }
      if (cats.isEmpty) continue;
      payload.add({
        'studentID': asInt(st['studentID']),
        'timetableID': timetableId,
        'categories': cats,
      });
    }
    if (payload.isEmpty) {
      showAppToast(
        context,
        l.t(
          'Hakuna tathmini kamili za kuhifadhi',
          'No complete assessments to save',
        ),
        error: true,
      );
      return;
    }
    try {
      final res = await api.send('/character-assessment', {
        'assessments': payload,
      });
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Zimehifadhiwa', 'Assessments saved')),
      );
      await _loadStudents();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Widget _statusPill(LocaleProvider l, Map<String, dynamic> st) {
    late final String label;
    late final Color color;
    if (st['can_assess'] != true) {
      label = l.t('Imefungwa', 'Locked');
      color = context.palette.muted;
    } else if (st['is_complete'] == true) {
      label = l.t('Tayari', 'Ready');
      color = _green;
    } else {
      label = l.t('Inasubiri', 'Pending');
      color = _orange;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final title = s(_data?['title']).isEmpty
        ? l.t('Tathmini ya tabia', 'Character Assessment')
        : s(_data?['title']);
    final period = s(_data?['period_status']);

    if (_loading && _data == null) {
      return AppScreenScaffold(title: title, body: const SkeletonList());
    }
    if (_data == null) {
      return AppScreenScaffold(
        title: title,
        body: AppEmptyState(
          title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
          actionLabel: l.t('Jaribu tena', 'Try again'),
          onAction: _loadHub,
        ),
      );
    }
    if (_assignments.isEmpty || period == 'none') {
      return AppScreenScaffold(
        title: title,
        body: AppEmptyState(
          title: l.t(
            'Hujawekewa tathmini ya tabia',
            'You are not assigned for character assessment',
          ),
        ),
      );
    }

    final palette = context.palette;
    final filtered = _filteredStudents;

    return AppScreenScaffold(
      title: title,
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        if (_students.any((s) => s['is_complete'] == true))
          IconButton(
            tooltip: l.t('Hifadhi zote', 'Save all'),
            onPressed: _saveAll,
            icon: const Icon(Icons.save_rounded, color: Colors.white),
          ),
      ],
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: palette.card,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: AppSheetField(
                    label: l.t('Darasa', 'Main class'),
                    value: _className,
                    placeholder: l.t('Chagua', 'Select'),
                    onTap: _pickClass,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppSheetField(
                    label: l.t('Kikundi', 'Group'),
                    value: _subclassName ??
                        (_classId == null ? null : l.t('Yote', 'All')),
                    placeholder: l.t('Chagua', 'Select'),
                    onTap: _pickSubclass,
                  ),
                ),
              ],
            ),
          ),
          if (_searchOpen)
            Container(
              color: palette.card,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: l.t(
                    'Tafuta jina au namba…',
                    'Search name or admission…',
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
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
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          Divider(height: 1, color: palette.border),
          Expanded(
            child: _classId == null
                ? AppEmptyState(
                    title: l.t(
                      'Chagua darasa kuona wanafunzi',
                      'Select a class to load students',
                    ),
                    imageHeight: 180,
                  )
                : _loadingStudents
                ? const SkeletonList()
                : _studentsError != null
                ? AppEmptyState(
                    title: _studentsError!,
                    actionLabel: l.t('Jaribu tena', 'Try again'),
                    onAction: _loadStudents,
                  )
                : RefreshIndicator(
                    onRefresh: _loadStudents,
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              AppEmptyState(
                                title: _students.isEmpty
                                    ? l.t(
                                        'Hakuna wanafunzi',
                                        'No students found',
                                      )
                                    : l.t(
                                        'Hakuna matokeo',
                                        'No matching students',
                                      ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final st = filtered[i];
                              final meta = [
                                s(st['admission_number']),
                                s(st['subclass_name']),
                              ].where((e) => e.isNotEmpty).join(' · ');
                              return Material(
                                color: palette.card,
                                child: InkWell(
                                  onTap: st['can_assess'] == true
                                      ? () => _assessStudent(st)
                                      : null,
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      12,
                                      6,
                                      12,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: palette.border,
                                          width: 0.8,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.person_outline_rounded,
                                          size: 20,
                                          color: _pink,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                s(st['full_name']),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily:
                                                      'Century Gothic',
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: palette.text,
                                                ),
                                              ),
                                              if (meta.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  meta,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Century Gothic',
                                                    fontSize: 11.5,
                                                    color: palette.muted,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        _statusPill(l, st),
                                        IconButton(
                                          tooltip:
                                              l.t('Historia', 'History'),
                                          onPressed: () =>
                                              _openHistory(st),
                                          icon: Icon(
                                            Icons.history_rounded,
                                            size: 20,
                                            color: palette.muted,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: st['is_complete'] == true
                                              ? l.t('Hariri', 'Edit')
                                              : l.t(
                                                  'Tathmini',
                                                  'Assess',
                                                ),
                                          onPressed:
                                              st['can_assess'] == true
                                              ? () => _assessStudent(st)
                                              : null,
                                          icon: Icon(
                                            st['is_complete'] == true
                                                ? Icons.edit_rounded
                                                : Icons
                                                    .rate_review_rounded,
                                            size: 20,
                                            color: st['can_assess'] == true
                                                ? AppColors.primary
                                                : AppColors.textHint,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
