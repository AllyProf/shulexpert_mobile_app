import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_form_fields.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/country_dial_codes.dart';
import '../../../core/widgets/school_logo_avatar.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart' show openDownloadedBytes;
import 'teacher_my_class_student_screens.dart';

const _green = Color(0xFF2E7D32);
const _blue = Color(0xFF1565C0);
const _orange = Color(0xFFEF6C00);

// ---- shared helpers -------------------------------------------------------

Widget _searchField({
  required BuildContext context,
  required TextEditingController controller,
  required String hint,
  required ValueChanged<String> onChanged,
  VoidCallback? onClear,
}) {
  final palette = context.palette;
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      autofocus: true,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                onPressed: onClear,
                icon: const Icon(Icons.clear_rounded),
              ),
        filled: true,
        fillColor: palette.chip,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    ),
  );
}

class _RowCard extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _RowCard({
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              leading,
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
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: palette.text,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

Widget _initialAvatar(BuildContext context, String name, {String? photo}) {
  final palette = context.palette;
  final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
  final fallback = Text(
    initial,
    style: const TextStyle(
      fontFamily: 'Century Gothic',
      fontWeight: FontWeight.w800,
      color: AppColors.primary,
      fontSize: 18,
    ),
  );
  return SchoolLogoAvatar(
    logoUrl: (photo ?? '').startsWith('http') ? photo : null,
    size: 48,
    background: palette.chip,
    fallback: fallback,
  );
}

// ---- Enroll ---------------------------------------------------------------

class TeacherMyClassEnrollScreen extends StatefulWidget {
  final int subclassId;
  final String classTitle;
  const TeacherMyClassEnrollScreen({
    super.key,
    required this.subclassId,
    required this.classTitle,
  });

  @override
  State<TeacherMyClassEnrollScreen> createState() =>
      _TeacherMyClassEnrollScreenState();
}

class _TeacherMyClassEnrollScreenState extends State<TeacherMyClassEnrollScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _candidates = const [];
  List<Map<String, dynamic>> _enrolled = const [];
  final Set<int> _selected = {};
  bool _notEnrolledOnly = true;
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs.dispose();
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

  List<Map<String, dynamic>> _listFrom(Map<String, dynamic> res) {
    final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    for (final k in ['candidates', 'students', 'enrolled', 'items', 'data']) {
      final v = data[k] ?? res[k];
      if (v is List) {
        return [
          for (final e in v)
            if (e is Map) e.cast<String, dynamic>(),
        ];
      }
    }
    return const [];
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<TeacherApi>();
      final cand = await api.myClassEnrollCandidates(widget.subclassId);
      final enr = await api.myClassEnrolled(widget.subclassId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _candidates = _listFrom(cand);
        _enrolled = _listFrom(enr);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  int? _id(Map<String, dynamic> m) =>
      asInt(m['studentID'] ?? m['student_id'] ?? m['id']);
  String _name(Map<String, dynamic> m) =>
      s(m['full_name'] ?? m['student_name'] ?? m['name']);
  String _adm(Map<String, dynamic> m) =>
      s(m['admission_number'] ?? m['admission_no'] ?? m['admission']);
  String _sex(Map<String, dynamic> m) {
    final g = s(m['gender'] ?? m['sex']).toUpperCase();
    if (g.startsWith('F')) return 'F';
    if (g.startsWith('M')) return 'M';
    return g;
  }

  String _status(Map<String, dynamic> m) =>
      s(m['enrollment_status'] ?? m['status'] ?? m['enroll_status']);

  bool _isNotEnrolled(Map<String, dynamic> m) {
    final st = _status(m).toLowerCase();
    if (st.isEmpty) return true;
    return st.contains('not') ||
        st == 'none' ||
        st == 'inactive' ||
        st == 'closed';
  }

  List<Map<String, dynamic>> get _filteredCandidates {
    var list = _candidates;
    if (_notEnrolledOnly) list = list.where(_isNotEnrolled).toList();
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((m) {
      return '${_name(m)} ${_adm(m)}'.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _assign() async {
    final l = context.read<LocaleProvider>();
    if (_selected.isEmpty) {
      showAppToast(
        context,
        l.t('Chagua wanafunzi', 'Select students'),
        error: true,
      );
      return;
    }
    try {
      await context.read<TeacherApi>().myClassEnroll({
        'subclassID': widget.subclassId,
        'studentIDs': _selected.toList(),
        'student_ids': _selected.toList(),
      });
      if (!mounted) return;
      showAppToast(context, l.t('Wamesajiliwa', 'Assigned'));
      _selected.clear();
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _remove(int id) async {
    final l = context.read<LocaleProvider>();
    try {
      await context.read<TeacherApi>().myClassEnrollRemove({
        'subclassID': widget.subclassId,
        'studentID': id,
        'student_id': id,
      });
      if (!mounted) return;
      showAppToast(context, l.t('Imeondolewa', 'Removed'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final filtered = _filteredCandidates;
    final visibleIds = filtered.map(_id).whereType<int>().toList();
    final allVisible =
        visibleIds.isNotEmpty && visibleIds.every(_selected.contains);

    return AppScreenScaffold(
      title: l.t('Sajili', 'Enroll'),
      subtitle: widget.classTitle.isEmpty ? null : widget.classTitle,
      actions: [
        IconButton(
          onPressed: _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: Column(
        children: [
          Material(
            color: palette.card,
            child: TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor: palette.muted,
              indicatorColor: AppColors.primary,
              labelStyle: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
              ),
              tabs: [
                Tab(text: l.t('Sajili', 'Enroll')),
                Tab(text: l.t('Waliopo', 'Enrolled')),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const SkeletonList()
                : _error != null &&
                      _candidates.isEmpty &&
                      _enrolled.isEmpty
                    ? AppEmptyState(
                        title: _error!,
                        actionLabel: l.t('Jaribu tena', 'Try again'),
                        onAction: _load,
                      )
                    : TabBarView(
                        controller: _tabs,
                        children: [
                          Column(
                            children: [
                              if (_searchOpen)
                                _searchField(
                                  context: context,
                                  controller: _searchCtrl,
                                  hint: l.t(
                                    'Tafuta jina au namba…',
                                    'Search name or admission…',
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _query = v),
                                  onClear: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                              Material(
                                color: palette.card,
                                child: Column(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        10,
                                        12,
                                        8,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              l.t(
                                                'Wasiosajiliwa tu',
                                                'Not enrolled only',
                                              ),
                                              style: TextStyle(
                                                fontFamily: 'Century Gothic',
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                color: palette.text,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${filtered.length}',
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                              color: palette.muted,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Switch.adaptive(
                                            value: _notEnrolledOnly,
                                            activeThumbColor: Colors.white,
                                            activeTrackColor: AppColors.primary,
                                            onChanged: (v) => setState(
                                              () => _notEnrolledOnly = v,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: palette.border,
                                    ),
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: visibleIds.isEmpty
                                            ? null
                                            : () {
                                                setState(() {
                                                  if (allVisible) {
                                                    _selected.removeAll(
                                                      visibleIds,
                                                    );
                                                  } else {
                                                    _selected.addAll(
                                                      visibleIds,
                                                    );
                                                  }
                                                });
                                              },
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            8,
                                            2,
                                            16,
                                            2,
                                          ),
                                          child: Row(
                                            children: [
                                              Checkbox(
                                                value: allVisible,
                                                tristate: false,
                                                activeColor: AppColors.primary,
                                                onChanged: visibleIds.isEmpty
                                                    ? null
                                                    : (v) {
                                                        setState(() {
                                                          if (v == true) {
                                                            _selected.addAll(
                                                              visibleIds,
                                                            );
                                                          } else {
                                                            _selected
                                                                .removeAll(
                                                              visibleIds,
                                                            );
                                                          }
                                                        });
                                                      },
                                              ),
                                              Expanded(
                                                child: Text(
                                                  l.t(
                                                    'Chagua wote',
                                                    'Select all',
                                                  ),
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Century Gothic',
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14,
                                                    color: visibleIds.isEmpty
                                                        ? palette.muted
                                                        : palette.text,
                                                  ),
                                                ),
                                              ),
                                              if (_selected.isNotEmpty)
                                                Text(
                                                  l.t(
                                                    '${_selected.length} wamechaguliwa',
                                                    '${_selected.length} selected',
                                                  ),
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Century Gothic',
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12.5,
                                                    color: AppColors.primary,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: palette.border,
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: filtered.isEmpty
                                    ? AppEmptyState(
                                        title: l.t(
                                          'Hakuna wanafunzi',
                                          'No students',
                                        ),
                                      )
                                    : ListView.separated(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          4,
                                          16,
                                          100,
                                        ),
                                        itemCount: filtered.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(height: 8),
                                        itemBuilder: (_, i) {
                                          final m = filtered[i];
                                          final id = _id(m);
                                          final selected = id != null &&
                                              _selected.contains(id);
                                          final meta = [
                                            if (_adm(m).isNotEmpty) _adm(m),
                                            if (_sex(m).isNotEmpty) _sex(m),
                                            if (_status(m).isNotEmpty)
                                              _status(m),
                                          ].join(' · ');
                                          return _RowCard(
                                            leading: Icon(
                                              selected
                                                  ? Icons.check_circle_rounded
                                                  : Icons.circle_outlined,
                                              color: selected
                                                  ? _green
                                                  : palette.muted,
                                            ),
                                            title: _name(m).isEmpty
                                                ? '#$id'
                                                : _name(m),
                                            subtitle:
                                                meta.isEmpty ? null : meta,
                                            onTap: id == null
                                                ? null
                                                : () => setState(() {
                                                      if (selected) {
                                                        _selected.remove(id);
                                                      } else {
                                                        _selected.add(id);
                                                      }
                                                    }),
                                          );
                                        },
                                      ),
                              ),
                              SafeArea(
                                top: false,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    12,
                                  ),
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 50,
                                    child: ElevatedButton.icon(
                                      onPressed:
                                          _selected.isEmpty ? null : _assign,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white,
                                        disabledBackgroundColor: AppColors
                                            .primary
                                            .withValues(alpha: 0.4),
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.person_add_alt_1_rounded,
                                      ),
                                      label: Text(
                                        l.t(
                                          'Weka darasani',
                                          'Assign to Class',
                                        ),
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          _enrolled.isEmpty
                              ? AppEmptyState(
                                  title: l.t(
                                    'Hakuna waliosajiliwa',
                                    'No enrolled students',
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _enrolled.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final m = _enrolled[i];
                                    final id = _id(m);
                                    final meta = [
                                      if (_adm(m).isNotEmpty) _adm(m),
                                      if (_sex(m).isNotEmpty) _sex(m),
                                    ].join(' · ');
                                    return _RowCard(
                                      leading: _initialAvatar(
                                        context,
                                        _name(m),
                                        photo: s(m['photo']),
                                      ),
                                      title: _name(m).isEmpty
                                          ? '#$id'
                                          : _name(m),
                                      subtitle: meta.isEmpty ? null : meta,
                                      trailing: id == null
                                          ? null
                                          : IconButton(
                                              onPressed: () => _remove(id),
                                              icon: const Icon(
                                                Icons
                                                    .remove_circle_outline_rounded,
                                                color: AppColors.error,
                                              ),
                                            ),
                                    );
                                  },
                                ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

// ---- Students -------------------------------------------------------------

class TeacherMyClassStudentsScreen extends StatefulWidget {
  final int? subclassId;
  final int? classId;
  final bool coordinator;
  const TeacherMyClassStudentsScreen({
    super.key,
    this.subclassId,
    this.classId,
    this.coordinator = false,
  });

  @override
  State<TeacherMyClassStudentsScreen> createState() =>
      _TeacherMyClassStudentsScreenState();
}

class _TeacherMyClassStudentsScreenState
    extends State<TeacherMyClassStudentsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _stats = const {};
  Map<String, dynamic> _counts = const {};
  Map<String, dynamic> _classInfo = const {};
  List<Map<String, dynamic>> _active = const [];
  List<Map<String, dynamic>> _other = const [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs.dispose();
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

  Map<String, dynamic> _asMap(dynamic v) {
    if (v is Map) return v.cast<String, dynamic>();
    return const {};
  }

  List<Map<String, dynamic>> _asList(dynamic v) {
    if (v is! List) return const [];
    return [
      for (final e in v)
        if (e is Map) e.cast<String, dynamic>(),
    ];
  }

  int? _sid(Map<String, dynamic> m) {
    final v = m['studentID'] ?? m['student_id'] ?? m['id'];
    if (v is int) return v;
    return int.tryParse('$v');
  }

  String _name(Map<String, dynamic> m) =>
      s(m['full_name'] ?? m['student_name'] ?? m['name']);

  String _photo(Map<String, dynamic> m) =>
      s(m['photo_url'] ?? m['photo'] ?? m['image_url']);

  String _adm(Map<String, dynamic> m) =>
      s(m['admission_number'] ?? m['admission_no'] ?? m['admission']);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<TeacherApi>();
    try {
      // Hub first (stats + preview), then both tabs.
      Map<String, dynamic> hub = const {};
      try {
        final hubRes = await api.myClassStudentsHub(
          subclassId: widget.subclassId,
          classId: widget.classId,
          coordinator: widget.coordinator,
        );
        hub = _asMap(hubRes['data'] ?? hubRes);
      } catch (_) {}

      final activeRes = await api.myClassStudents(
        subclassId: widget.subclassId,
        classId: widget.classId,
        coordinator: widget.coordinator,
        tab: 'active',
        enrollmentStatus: widget.coordinator ? 'all' : 'all',
      );
      if (!mounted) return;
      final activeData = _asMap(activeRes['data'] ?? activeRes);

      Map<String, dynamic> otherData = const {};
      try {
        final otherRes = await api.myClassStudents(
          subclassId: widget.subclassId,
          classId: widget.classId,
          coordinator: widget.coordinator,
          tab: 'other',
          enrollmentStatus: 'all',
        );
        otherData = _asMap(otherRes['data'] ?? otherRes);
      } catch (_) {}

      final stats = _asMap(
        activeData['statistics'] ??
            hub['statistics'] ??
            activeRes['statistics'],
      );
      final counts = _asMap(
        activeData['counts'] ?? hub['counts'] ?? activeRes['counts'],
      );
      final classInfo = _asMap(
        activeData['class'] ?? hub['class'] ?? activeRes['class'],
      );

      setState(() {
        _loading = false;
        _stats = stats;
        _counts = counts;
        _classInfo = classInfo;
        _active = _asList(activeData['students'] ?? activeRes['students']);
        _other = _asList(otherData['students']);
        if (_other.isEmpty) {
          // Hub may expose other tab list.
          final tabs = _asMap(hub['tabs']);
          _other = _asList(tabs['other'] ?? hub['other_students']);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> src) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return src;
    return src.where((m) {
      final hay =
          '${_name(m)} ${_adm(m)} ${s(m['parent_name'])} ${s(m['gender'])}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _export(String kind) async {
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Inapakua…', 'Downloading…'));
    final api = context.read<TeacherApi>();
    try {
      final res = kind == 'excel'
          ? await api.myClassStudentsExportExcel(
              subclassId: widget.subclassId,
              classId: widget.classId,
              coordinator: widget.coordinator,
            )
          : await api.myClassStudentsExportPdf(
              subclassId: widget.subclassId,
              classId: widget.classId,
              coordinator: widget.coordinator,
            );
      if (!mounted) return;
      await openDownloadedBytes(
        context,
        res: res,
        filename: kind == 'excel' ? 'students.xlsx' : 'students.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _actions(Map<String, dynamic> m) async {
    final l = context.read<LocaleProvider>();
    final id = _sid(m);
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        final palette = ctx.palette;
        return Material(
          color: palette.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + pad),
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
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.visibility_rounded),
                  title: Text(l.t('Angalia zaidi', 'View more')),
                  onTap: () => Navigator.pop(ctx, 'view'),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: Text(l.t('Hariri', 'Edit')),
                  onTap: () => Navigator.pop(ctx, 'edit'),
                ),
                ListTile(
                  leading: const Icon(Icons.fingerprint_rounded),
                  title: Text(l.t('Alama ya kidole', 'Fingerprint')),
                  onTap: () => Navigator.pop(ctx, 'fingerprint'),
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
            ),
          ),
        );
      },
    );
    if (!mounted || action == null || id == null) return;
    switch (action) {
      case 'view':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TeacherMyClassStudentDetailScreen(
              studentId: id,
              preview: m,
            ),
          ),
        );
        break;
      case 'edit':
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => TeacherMyClassStudentEditScreen(studentId: id),
          ),
        );
        if (saved == true && mounted) await _load();
        break;
      case 'fingerprint':
        await _fingerprint(id);
        break;
      case 'delete':
        await _delete(id);
        break;
    }
  }

  Future<void> _fingerprint(int id) async {
    final l = context.read<LocaleProvider>();
    try {
      final res =
          await context.read<TeacherApi>().myClassStudentFingerprint(id);
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Imetumwa kwa fingerprint', 'Sent to fingerprint')
            : s(res['message']),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _delete(int id) async {
    final l = context.read<LocaleProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('Futa mwanafunzi?', 'Delete student?')),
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
      await context.read<TeacherApi>().myClassDeleteStudent(id);
      if (!mounted) return;
      showAppToast(context, l.t('Imefutwa', 'Deleted'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Widget _statChip(String label, String value, Color color) {
    final palette = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: palette.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listBody(List<Map<String, dynamic>> items) {
    final l = context.watch<LocaleProvider>();
    final list = _filter(items);
    if (list.isEmpty) {
      return AppEmptyState(title: l.t('Hakuna wanafunzi', 'No students'));
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final m = list[i];
        final name = _name(m);
        final meta = [
          if (_adm(m).isNotEmpty) _adm(m),
          if (s(m['gender']).isNotEmpty) s(m['gender']),
          if (s(m['parent_name']).isNotEmpty) s(m['parent_name']),
          if (s(m['enrollment_status']).isNotEmpty && _tabs.index == 1)
            s(m['enrollment_status']),
        ].join(' · ');
        return _RowCard(
          leading: _initialAvatar(context, name, photo: _photo(m)),
          title: name.isEmpty ? '—' : name,
          subtitle: meta.isEmpty ? null : meta,
          trailing: IconButton(
            onPressed: () => _actions(m),
            icon: const Icon(Icons.more_vert_rounded),
          ),
          onTap: () => _actions(m),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final subtitle = s(
      _classInfo['display_name'] ??
          _classInfo['subclass_name'] ??
          _classInfo['class_name'],
    );
    final total = s(
      _stats['total_students'] ?? _counts['active'] ?? _active.length,
    );
    final male = s(_stats['male_count'] ?? '0');
    final female = s(_stats['female_count'] ?? '0');
    final health = s(_stats['health_issues_count'] ?? '0');
    final activeCount = '${_counts['active'] ?? _active.length}';
    final otherCount = '${_counts['other'] ?? _other.length}';

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _active.isEmpty && _other.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = Column(
        children: [
          if (_searchOpen)
            _searchField(
              context: context,
              controller: _searchCtrl,
              hint: l.t('Tafuta jina au usajili…', 'Search name or admission…'),
              onChanged: (v) => setState(() => _query = v),
              onClear: () {
                _searchCtrl.clear();
                setState(() => _query = '');
              },
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                _statChip(l.t('Jumla', 'Total'), total, _green),
                const SizedBox(width: 8),
                _statChip(l.t('Wavulana', 'Male'), male, _blue),
                const SizedBox(width: 8),
                _statChip(l.t('Wasichana', 'Female'), female, _orange),
                const SizedBox(width: 8),
                _statChip(l.t('Afya', 'Health'), health, AppColors.error),
              ],
            ),
          ),
          Material(
            color: palette.card,
            child: TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor: palette.muted,
              indicatorColor: AppColors.primary,
              labelStyle: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
              ),
              tabs: [
                Tab(text: '${l.t('Hai', 'Active')} ($activeCount)'),
                Tab(text: '${l.t('Wengine', 'Other')} ($otherCount)'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: _listBody(_active),
                ),
                RefreshIndicator(
                  onRefresh: _load,
                  child: _listBody(_other),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Wanafunzi', 'Students'),
      subtitle: subtitle.isEmpty ? null : subtitle,
      actions: [
        IconButton(
          onPressed: (_active.isEmpty && _other.isEmpty && !_searchOpen)
              ? null
              : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        IconButton(
          tooltip: 'PDF',
          onPressed: () => _export('pdf'),
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
        ),
        IconButton(
          tooltip: 'Excel',
          onPressed: () => _export('excel'),
          icon: const Icon(Icons.table_view_rounded, color: Colors.white),
        ),
      ],
      body: body,
    );
  }
}

// ---- Parents --------------------------------------------------------------

List<Map<String, dynamic>> _mapList(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      if (e is Map) e.cast<String, dynamic>(),
  ];
}

Map<String, dynamic> _mapOf(dynamic raw) {
  if (raw is Map) return raw.cast<String, dynamic>();
  return const {};
}

class TeacherMyClassParentsScreen extends StatefulWidget {
  final int? subclassId;
  final int? classId;
  final bool coordinator;
  const TeacherMyClassParentsScreen({
    super.key,
    this.subclassId,
    this.classId,
    this.coordinator = false,
  });

  @override
  State<TeacherMyClassParentsScreen> createState() =>
      _TeacherMyClassParentsScreenState();
}

class _TeacherMyClassParentsScreenState
    extends State<TeacherMyClassParentsScreen> {
  bool _loading = true;
  String? _error;
  String _title = '';
  String _classLabel = '';
  Map<String, dynamic> _counts = const {};
  List<Map<String, dynamic>> _items = const [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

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
    final api = context.read<TeacherApi>();
    try {
      // Hub is optional metadata; list is authoritative.
      try {
        final hubRes = await api.myClassParentsHub(
          subclassId: widget.subclassId,
          classId: widget.classId,
          coordinator: widget.coordinator,
        );
        if (!mounted) return;
        final hub = _mapOf(hubRes['data'] ?? hubRes);
        final cls = _mapOf(hub['class']);
        _title = s(hub['title']);
        _classLabel = s(
          cls['display_name'] ??
              [
                s(cls['class_name']),
                s(cls['subclass_name']),
              ].where((e) => e.isNotEmpty).join(' '),
        );
      } catch (_) {}

      final res = await api.myClassParents(
        subclassId: widget.subclassId,
        classId: widget.classId,
        coordinator: widget.coordinator,
      );
      if (!mounted) return;
      final data = _mapOf(res['data'] ?? res);
      final cls = _mapOf(data['class']);
      final list = _mapList(data['parents'] ?? res['parents']);
      setState(() {
        _loading = false;
        if (_title.isEmpty) _title = s(data['title']);
        if (_classLabel.isEmpty) {
          _classLabel = s(
            cls['display_name'] ??
                [
                  s(cls['class_name']),
                  s(cls['subclass_name']),
                ].where((e) => e.isNotEmpty).join(' '),
          );
        }
        _counts = _mapOf(data['counts'] ?? res['counts']);
        _items = list;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  int? _pid(Map<String, dynamic> m) =>
      asInt(m['parentID'] ?? m['parent_id'] ?? m['id']);

  String _name(Map<String, dynamic> m) =>
      s(m['full_name'] ?? m['parent_name'] ?? m['name']);
  String _phone(Map<String, dynamic> m) =>
      s(m['phone'] ?? m['phone_number'] ?? m['mobile']);
  String _email(Map<String, dynamic> m) => s(m['email']);
  String _occupation(Map<String, dynamic> m) =>
      s(m['occupation'] ?? m['job'] ?? m['work']);
  String _photo(Map<String, dynamic> m) =>
      s(m['photo_url'] ?? m['photo'] ?? m['avatar']);
  String _parentOf(Map<String, dynamic> m) =>
      s(m['parent_of'] ?? m['students_label'] ?? m['children']);

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((m) {
      final hay =
          '${_name(m)} ${_phone(m)} ${_email(m)} ${_occupation(m)} ${_parentOf(m)}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _pdf() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    showAppToast(context, l.t('Inapakua…', 'Downloading…'));
    try {
      final res = await api.myClassParentsPdf(
        subclassId: widget.subclassId,
        classId: widget.classId,
        coordinator: widget.coordinator,
      );
      if (!mounted) return;
      final bytes = res.bodyBytes;
      final isPdf = bytes.length >= 4 &&
          bytes[0] == 0x25 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x44 &&
          bytes[3] == 0x46;
      if (isPdf) {
        await openDownloadedBytes(context, res: res, filename: 'parents.pdf');
        return;
      }
      final data = await api.myClassParentsExportPdf(
        subclassId: widget.subclassId,
        classId: widget.classId,
        coordinator: widget.coordinator,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TeacherMyClassParentsReportScreen(
            payload: _mapOf(data['data'] ?? data),
            classTitle: _classLabel,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      try {
        final data = await api.myClassParentsExportPdf(
          subclassId: widget.subclassId,
          classId: widget.classId,
          coordinator: widget.coordinator,
        );
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TeacherMyClassParentsReportScreen(
              payload: _mapOf(data['data'] ?? data),
              classTitle: _classLabel,
            ),
          ),
        );
      } catch (_) {
        if (!mounted) return;
        showAppToast(context, friendlyError(e), error: true);
      }
    }
  }

  Future<void> _actions(Map<String, dynamic> m) async {
    final l = context.read<LocaleProvider>();
    final id = _pid(m);
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        final palette = ctx.palette;
        return Material(
          color: palette.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + pad),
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
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.visibility_rounded),
                  title: Text(l.t('Angalia zaidi', 'View more')),
                  onTap: () => Navigator.pop(ctx, 'view'),
                ),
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
            ),
          ),
        );
      },
    );
    if (!mounted || action == null || id == null) return;
    if (action == 'view') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TeacherMyClassParentDetailScreen(
            parentId: id,
            preview: m,
          ),
        ),
      );
    } else if (action == 'edit') {
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => TeacherMyClassParentEditScreen(
            parentId: id,
            preview: m,
          ),
        ),
      );
      if (saved == true && mounted) await _load();
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.t('Futa mzazi?', 'Delete parent?')),
          content: Text(
            l.t(
              'Huwezi kufuta mzazi aliyepewa wanafunzi.',
              'You cannot delete a parent who still has students.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.t('Ghairi', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: Text(l.t('Futa', 'Delete')),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      try {
        await context.read<TeacherApi>().myClassDeleteParent(id);
        if (!mounted) return;
        showAppToast(context, l.t('Imefutwa', 'Deleted'));
        await _load();
      } catch (e) {
        if (!mounted) return;
        showAppToast(context, friendlyError(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final list = _filtered;
    final title = _title.isEmpty
        ? l.t('Wazazi / Walezi', 'Parents / Guardians')
        : _title;
    final total = s(_counts['total']);
    final summary = [
      if (total.isNotEmpty) '${l.t('Jumla', 'Total')} $total',
      if (s(_counts['with_account']).isNotEmpty)
        '${l.t('Akaunti', 'Account')} ${_counts['with_account']}',
    ].join(' · ');

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _items.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (list.isEmpty) {
      body = AppEmptyState(title: l.t('Hakuna wazazi', 'No parents'));
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_searchOpen)
            _searchField(
              context: context,
              controller: _searchCtrl,
              hint: l.t('Tafuta…', 'Search…'),
              onChanged: (v) => setState(() => _query = v),
              onClear: () {
                _searchCtrl.clear();
                setState(() => _query = '');
              },
            ),
          if (summary.isNotEmpty && !_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                summary,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: palette.muted,
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final m = list[i];
                  final parentOf = _parentOf(m);
                  final meta = [
                    if (_phone(m).isNotEmpty) _phone(m),
                    if (parentOf.isNotEmpty) parentOf,
                    if (_occupation(m).isNotEmpty) _occupation(m),
                  ].join(' · ');
                  return _RowCard(
                    leading: _initialAvatar(
                      context,
                      _name(m),
                      photo: _photo(m),
                    ),
                    title: _name(m).isEmpty ? '—' : _name(m),
                    subtitle: meta.isEmpty ? null : meta,
                    trailing: IconButton(
                      onPressed: () => _actions(m),
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
                    onTap: () => _actions(m),
                  );
                },
              ),
            ),
          ),
        ],
      );
    }
    return AppScreenScaffold(
      title: title,
      subtitle: _classLabel.isEmpty ? null : _classLabel,
      actions: [
        IconButton(
          onPressed: _items.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        IconButton(
          tooltip: 'PDF',
          onPressed: _pdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
        ),
      ],
      body: body,
    );
  }
}

// ---- Parent detail --------------------------------------------------------

class TeacherMyClassParentDetailScreen extends StatefulWidget {
  final int parentId;
  final Map<String, dynamic> preview;

  const TeacherMyClassParentDetailScreen({
    super.key,
    required this.parentId,
    this.preview = const {},
  });

  @override
  State<TeacherMyClassParentDetailScreen> createState() =>
      _TeacherMyClassParentDetailScreenState();
}

class _TeacherMyClassParentDetailScreenState
    extends State<TeacherMyClassParentDetailScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _parent = const {};
  List<Map<String, dynamic>> _students = const [];

  @override
  void initState() {
    super.initState();
    _parent = widget.preview;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await context.read<TeacherApi>().myClassParentDetail(widget.parentId);
      if (!mounted) return;
      final data = _mapOf(res['data'] ?? res);
      final parent = _mapOf(data['parent']);
      setState(() {
        _loading = false;
        _parent = parent.isEmpty ? data : parent;
        _students = _mapList(data['students'] ?? _parent['students']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  String get _name => s(
        _parent['full_name'] ??
            [
              s(_parent['first_name']),
              s(_parent['middle_name']),
              s(_parent['last_name']),
            ].where((e) => e.isNotEmpty).join(' '),
      );

  Widget _kv(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: palette.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: palette.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading && _parent.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && _parent.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      final rows = <(String, String)>[
        (l.t('Jina', 'Name'), _name),
        (
          l.t('Simu', 'Phone'),
          s(_parent['phone'] ?? _parent['phone_number']),
        ),
        (l.t('Barua pepe', 'Email'), s(_parent['email'])),
        (l.t('Jinsia', 'Gender'), s(_parent['gender'])),
        (l.t('Kazi', 'Occupation'), s(_parent['occupation'])),
        (l.t('Kitambulisho', 'National ID'), s(_parent['national_id'])),
        (l.t('Anwani', 'Address'), s(_parent['address'])),
        (
          l.t('Akaunti', 'Account'),
          _parent['has_account'] == true
              ? l.t('Ndiyo', 'Yes')
              : l.t('Hapana', 'No'),
        ),
      ];
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Material(
              color: palette.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    _initialAvatar(
                      context,
                      _name,
                      photo: s(_parent['photo_url'] ?? _parent['photo']),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _name.isEmpty ? '—' : _name,
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              l.t('Maelezo', 'Particulars').toUpperCase(),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 12,
                letterSpacing: 0.4,
                color: palette.muted,
              ),
            ),
            const SizedBox(height: 8),
            Material(
              color: palette.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, indent: 14, color: palette.border),
                    _kv(rows[i].$1, rows[i].$2),
                  ],
                ],
              ),
            ),
            if (_students.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                l.t('Wanafunzi', 'Students').toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.4,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 8),
              for (final st in _students) ...[
                _RowCard(
                  leading: _initialAvatar(
                    context,
                    s(st['full_name'] ?? st['student_name'] ?? st['name']),
                    photo: s(st['photo_url'] ?? st['photo']),
                  ),
                  title: s(
                    st['full_name'] ?? st['student_name'] ?? st['name'],
                  ),
                  subtitle: [
                    if (s(st['admission_number']).isNotEmpty)
                      s(st['admission_number']),
                    if (s(
                      st['class_label'] ??
                          st['subclass_display'] ??
                          st['class_name'],
                    ).isNotEmpty)
                      s(
                        st['class_label'] ??
                            st['subclass_display'] ??
                            st['class_name'],
                      ),
                  ].join(' · '),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Mzazi / Mlezi', 'Parent / Guardian'),
      subtitle: _name.isEmpty ? null : _name,
      body: body,
    );
  }
}

// ---- Parent edit ----------------------------------------------------------

class TeacherMyClassParentEditScreen extends StatefulWidget {
  final int parentId;
  final Map<String, dynamic> preview;

  const TeacherMyClassParentEditScreen({
    super.key,
    required this.parentId,
    this.preview = const {},
  });

  @override
  State<TeacherMyClassParentEditScreen> createState() =>
      _TeacherMyClassParentEditScreenState();
}

class _TeacherMyClassParentEditScreenState
    extends State<TeacherMyClassParentEditScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic> _parent = const {};
  String? _photoPath;
  String _photoUrl = '';
  String _gender = '';

  late final TextEditingController _first = TextEditingController();
  late final TextEditingController _middle = TextEditingController();
  late final TextEditingController _last = TextEditingController();
  late final TextEditingController _email = TextEditingController();
  late final TextEditingController _occupation = TextEditingController();
  late final TextEditingController _nationalId = TextEditingController();
  late final TextEditingController _address = TextEditingController();
  late final TextEditingController _phoneLocal = TextEditingController();
  DialCountry _phoneCountry = kDefaultDialCountry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _first.dispose();
    _middle.dispose();
    _last.dispose();
    _email.dispose();
    _occupation.dispose();
    _nationalId.dispose();
    _address.dispose();
    _phoneLocal.dispose();
    super.dispose();
  }

  void _setPhone(String raw) {
    var digits = raw.trim().replaceAll(RegExp(r'\D'), '');
    DialCountry country = kDefaultDialCountry;
    for (final c in kDialCountries) {
      if (digits.startsWith(c.dialCode) && digits.length > c.dialCode.length) {
        country = c;
        digits = digits.substring(c.dialCode.length);
        break;
      }
    }
    if (digits.startsWith('0') && digits.length > 1) {
      digits = digits.substring(1);
    }
    _phoneCountry = country;
    _phoneLocal.text = digits;
  }

  String _phoneValue() {
    final local = _phoneLocal.text.replaceAll(RegExp(r'\D'), '');
    if (local.isEmpty) return '';
    return '${_phoneCountry.dialCode}$local';
  }

  void _fill(Map<String, dynamic> p) {
    _first.text = s(p['first_name']);
    _middle.text = s(p['middle_name']);
    _last.text = s(p['last_name']);
    if (_first.text.isEmpty && _last.text.isEmpty) {
      final full = s(p['full_name'] ?? p['name']).split(RegExp(r'\s+'));
      if (full.isNotEmpty) _first.text = full.first;
      if (full.length > 1) _last.text = full.last;
      if (full.length > 2) {
        _middle.text = full.sublist(1, full.length - 1).join(' ');
      }
    }
    _email.text = s(p['email']);
    _occupation.text = s(p['occupation']);
    _nationalId.text = s(p['national_id']);
    _address.text = s(p['address']);
    _gender = s(p['gender']);
    _photoUrl = s(p['photo_url'] ?? p['photo']);
    _setPhone(s(p['phone'] ?? p['phone_number']));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await context.read<TeacherApi>().myClassParentEdit(widget.parentId);
      if (!mounted) return;
      final data = _mapOf(res['data'] ?? res);
      final parent = _mapOf(data['parent'] ?? data);
      _fill(parent.isEmpty ? widget.preview : parent);
      setState(() {
        _loading = false;
        _parent = parent.isEmpty ? widget.preview : parent;
      });
    } catch (e) {
      if (!mounted) return;
      _fill(widget.preview);
      setState(() {
        _loading = false;
        _parent = widget.preview;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _pickPhoto() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    final path = r?.files.single.path;
    if (path != null) setState(() => _photoPath = path);
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    final first = _first.text.trim();
    final last = _last.text.trim();
    final phone = _phoneValue();
    if (first.isEmpty || last.isEmpty || phone.isEmpty) {
      showAppToast(
        context,
        l.t(
          'Jina la kwanza, jina la mwisho na simu zinahitajika',
          'First name, last name and phone are required',
        ),
        error: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final fields = <String, Object?>{
        'parentID': widget.parentId,
        'first_name': first,
        'middle_name': _middle.text.trim(),
        'last_name': last,
        'phone': phone,
        'email': _email.text.trim(),
        'occupation': _occupation.text.trim(),
        'national_id': _nationalId.text.trim(),
        'address': _address.text.trim(),
        'gender': _gender,
      };
      final api = context.read<TeacherApi>();
      final files = <http.MultipartFile>[];
      if (_photoPath != null) {
        files.add(await http.MultipartFile.fromPath('photo', _photoPath!));
      }
      if (!mounted) return;
      final res = await api.myClassUpdateParent(fields, files: files);
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Imehifadhiwa', 'Saved')
            : s(res['message']),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final name = [
      _first.text.trim(),
      _middle.text.trim(),
      _last.text.trim(),
    ].where((e) => e.isNotEmpty).join(' ');

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Material(
            color: palette.chip,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _pickPhoto,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        if (_photoPath != null)
                          ClipOval(
                            child: Image.file(
                              File(_photoPath!),
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                            ),
                          )
                        else
                          _initialAvatar(
                            context,
                            name.isEmpty ? s(_parent['full_name']) : name,
                            photo: _photoUrl,
                          ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Material(
                            color: AppColors.primary,
                            shape: const CircleBorder(),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(
                                Icons.photo_camera_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _photoPath == null
                            ? l.t(
                                'Gusa kubadilisha picha',
                                'Tap to change photo',
                              )
                            : l.t(
                                'Picha mpya imechaguliwa',
                                'New photo selected',
                              ),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w700,
                          color: _photoPath == null ? palette.muted : _green,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          BoardTextField(
            label: l.t('Jina la kwanza', 'First name'),
            controller: _first,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Jina la kati', 'Middle name'),
            controller: _middle,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Jina la mwisho', 'Last name'),
            controller: _last,
          ),
          const SizedBox(height: 10),
          Text(
            l.t('Namba ya simu', 'Phone number'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: palette.muted,
            ),
          ),
          const SizedBox(height: 6),
          AppPhoneField(
            controller: _phoneLocal,
            country: _phoneCountry,
            onCountryChanged: (c) => setState(() => _phoneCountry = c),
          ),
          const SizedBox(height: 10),
          AppSheetField(
            label: l.t('Jinsia', 'Gender'),
            value: _gender.isEmpty ? null : _gender,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () async {
              final p = await pickFromSheet(
                context: context,
                title: l.t('Jinsia', 'Gender'),
                options: [
                  AppPickerOption(id: 'Male', label: l.t('Me', 'Male')),
                  AppPickerOption(id: 'Female', label: l.t('Ke', 'Female')),
                ],
              );
              if (p != null) setState(() => _gender = p.id);
            },
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Barua pepe', 'Email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Kazi', 'Occupation'),
            controller: _occupation,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Kitambulisho', 'National ID'),
            controller: _nationalId,
          ),
          const SizedBox(height: 10),
          BoardTextField(
            label: l.t('Anwani', 'Address'),
            controller: _address,
            maxLines: 3,
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Hariri mzazi', 'Edit parent'),
      body: ColoredBox(color: palette.card, child: body),
      bottomBar: _loading
          ? null
          : Material(
              color: palette.card,
              elevation: 8,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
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
                              l.t('Hifadhi', 'Save'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

// ---- Parents PDF / report preview ----------------------------------------

class TeacherMyClassParentsReportScreen extends StatelessWidget {
  final Map<String, dynamic> payload;
  final String classTitle;

  const TeacherMyClassParentsReportScreen({
    super.key,
    required this.payload,
    this.classTitle = '',
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final school = _mapOf(payload['school']);
    final subclassName = s(
      payload['subclassName'] ??
          payload['subclass_name'] ??
          classTitle,
    );
    final parents = _mapList(payload['parents']);
    final schoolName = s(
      school['school_name'] ?? school['name'] ?? payload['school_name'],
    );

    return AppScreenScaffold(
      title: l.t('Ripoti ya wazazi', 'Parents report'),
      subtitle: subclassName.isEmpty ? null : subclassName,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (schoolName.isNotEmpty)
            Text(
              schoolName,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          if (subclassName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subclassName,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                color: palette.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (parents.isEmpty)
            AppEmptyState(title: l.t('Hakuna data', 'No data'))
          else
            for (var i = 0; i < parents.length; i++) ...[
              _RowCard(
                leading: CircleAvatar(
                  backgroundColor: palette.chip,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                title: s(
                  parents[i]['full_name'] ??
                      parents[i]['parent_name'] ??
                      parents[i]['name'],
                ),
                subtitle: [
                  if (s(parents[i]['phone']).isNotEmpty) s(parents[i]['phone']),
                  if (s(parents[i]['parent_of']).isNotEmpty)
                    s(parents[i]['parent_of']),
                  if (s(parents[i]['occupation']).isNotEmpty)
                    s(parents[i]['occupation']),
                ].join(' · '),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

// ---- Subjects -------------------------------------------------------------

class TeacherMyClassSubjectsScreen extends StatefulWidget {
  final int subclassId;
  const TeacherMyClassSubjectsScreen({super.key, required this.subclassId});

  @override
  State<TeacherMyClassSubjectsScreen> createState() =>
      _TeacherMyClassSubjectsScreenState();
}

class _TeacherMyClassSubjectsScreenState
    extends State<TeacherMyClassSubjectsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await context.read<TeacherApi>().myClassSubjects(widget.subclassId);
      if (!mounted) return;
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final raw = data['subjects'] ?? res['subjects'] ?? data['data'];
      final list = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final e in raw) {
          if (e is Map) list.add(e.cast<String, dynamic>());
        }
      }
      setState(() {
        _loading = false;
        _items = list;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((m) {
      final hay =
          '${s(m['subject_name'] ?? m['name'])} ${s(m['subject_code'])}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final list = _filtered;
    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _items.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (list.isEmpty) {
      body = AppEmptyState(title: l.t('Hakuna masomo', 'No subjects'));
    } else {
      body = Column(
        children: [
          if (_searchOpen)
            _searchField(
              context: context,
              controller: _searchCtrl,
              hint: l.t('Tafuta somo…', 'Search subject…'),
              onChanged: (v) => setState(() => _query = v),
              onClear: () {
                _searchCtrl.clear();
                setState(() => _query = '');
              },
            ),
          Expanded(
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final m = list[i];
                final name = s(m['subject_name'] ?? m['name'] ?? m['subject']);
                final code = s(m['subject_code'] ?? m['code']);
                return _RowCard(
                  leading: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.menu_book_rounded, color: _orange),
                  ),
                  title: name.isEmpty ? '—' : name,
                  subtitle: code.isEmpty ? null : code,
                );
              },
            ),
          ),
        ],
      );
    }
    return AppScreenScaffold(
      title: l.t('Masomo', 'Subjects'),
      actions: [
        IconButton(
          onPressed: () => setState(() {
            _searchOpen = !_searchOpen;
            if (!_searchOpen) {
              _query = '';
              _searchCtrl.clear();
            }
          }),
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}

// ---- Results --------------------------------------------------------------

class TeacherMyClassResultsScreen extends StatefulWidget {
  final int? subclassId;
  final int? classId;
  final bool coordinator;
  final String classTitle;

  const TeacherMyClassResultsScreen({
    super.key,
    this.subclassId,
    this.classId,
    this.coordinator = false,
    this.classTitle = '',
  });

  @override
  State<TeacherMyClassResultsScreen> createState() =>
      _TeacherMyClassResultsScreenState();
}

class _TeacherMyClassResultsScreenState
    extends State<TeacherMyClassResultsScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _filtersMeta = const {};
  List<Map<String, dynamic>> _exams = const [];
  List<Map<String, dynamic>> _subjects = const [];
  List<Map<String, dynamic>> _students = const [];
  Map<String, dynamic> _resultsByStudent = const {};
  Map<String, dynamic> _hub = const {};

  String _term = '';
  String _year = '';
  String _type = 'exam';
  String _status = 'Active';
  int? _examId;
  String _examLabel = '';
  String _subjectId = '';
  String _subjectLabel = '';
  String _resultFormat = 'both';
  final String _rankBy = 'average';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String _payload() {
    final parts = <String>[
      if (_term.isNotEmpty) 'term=$_term',
      if (_year.isNotEmpty) 'year=$_year',
      'type=$_type',
      'status=$_status',
      if (widget.classId != null) 'class=${widget.classId}',
      if (widget.subclassId != null) 'subclass=${widget.subclassId}',
      if (widget.subclassId != null) 'subclassID=${widget.subclassId}',
      if (_examId != null) 'examID=$_examId',
      if (_subjectId.isNotEmpty) 'subjectID=$_subjectId',
      'week=all',
      'rank_by=$_rankBy',
      'result_format=$_resultFormat',
      if (widget.coordinator) 'coordinator=true',
    ];
    return base64Encode(utf8.encode(parts.join('&')));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().myClassResults(
            payload: _payload(),
            subclassId: widget.subclassId,
            classId: widget.classId,
            examId: _examId,
            coordinator: widget.coordinator,
            extra: {
              if (_term.isNotEmpty) 'term': _term,
              if (_year.isNotEmpty) 'year': _year,
              'type': _type,
              'status': _status,
              if (_subjectId.isNotEmpty) 'subjectID': _subjectId,
              'rank_by': _rankBy,
              'result_format': _resultFormat,
              'week': 'all',
            },
          );
      if (!mounted) return;
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final filters =
          (data['filters'] as Map?)?.cast<String, dynamic>() ??
          (res['filters'] as Map?)?.cast<String, dynamic>() ??
          {};
      List<Map<String, dynamic>> asMaps(dynamic raw) {
        if (raw is! List) return const [];
        return [
          for (final e in raw)
            if (e is Map) e.cast<String, dynamic>(),
        ];
      }

      final exams = asMaps(data['available_exams'] ?? res['available_exams']);
      final subjects = asMaps(
        data['available_subjects'] ??
            filters['subjects'] ??
            data['subjects_list'],
      );
      final students = asMaps(data['students'] ?? res['students']);
      final resultsRaw = data['results'] ?? res['results'];
      final results = <String, dynamic>{};
      if (resultsRaw is Map) results.addAll(resultsRaw.cast<String, dynamic>());

      // Prefill year from filters / hub when empty.
      final yearGuess = s(
        filters['year'] ?? data['year'] ?? filters['academic_year'],
      );

      setState(() {
        _loading = false;
        _hub = data;
        _filtersMeta = filters;
        _exams = exams;
        _subjects = subjects;
        _students = students;
        _resultsByStudent = results;
        if (_year.isEmpty && yearGuess.isNotEmpty) _year = yearGuess;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  List<String> _optionList(dynamic raw) {
    if (raw is List) {
      return [
        for (final e in raw)
          if (e is String)
            e
          else if (e is Map)
            s(e['label'] ?? e['name'] ?? e['value'] ?? e['id'])
          else
            '$e',
      ].where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  Future<void> _pickSimple({
    required String title,
    required List<String> options,
    required String current,
    required ValueChanged<String> onPick,
  }) async {
    if (options.isEmpty) return;
    final p = await pickFromSheet(
      context: context,
      title: title,
      options: [
        for (final o in options)
          AppPickerOption(id: o, label: o, icon: Icons.tune_rounded),
      ],
    );
    if (p == null) return;
    onPick(p.id);
    await _load();
  }

  Future<void> _pickExam() async {
    final l = context.read<LocaleProvider>();
    if (_exams.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna mitihani', 'No exams'),
        error: true,
      );
      return;
    }
    final p = await pickFromSheet(
      context: context,
      title: l.t('Mtihani', 'Exam'),
      options: [
        for (final e in _exams)
          AppPickerOption(
            id: '${asInt(e['examID'] ?? e['id']) ?? ''}',
            label: s(e['exam_name'] ?? e['name'] ?? e['title']).isEmpty
                ? 'Exam'
                : s(e['exam_name'] ?? e['name'] ?? e['title']),
            subtitle: [
              s(e['term']),
              s(e['year']),
            ].where((x) => x.isNotEmpty).join(' · '),
            icon: Icons.quiz_rounded,
          ),
      ],
    );
    if (p == null || p.id.isEmpty) return;
    setState(() {
      _examId = int.tryParse(p.id);
      _examLabel = p.label;
    });
    await _load();
  }

  Future<void> _pickSubject() async {
    final l = context.read<LocaleProvider>();
    final options = _subjects.isNotEmpty
        ? _subjects
        : [
            for (final o in _optionList(_filtersMeta['subjects']))
              {'id': o, 'name': o},
          ];
    if (options.isEmpty) return;
    final p = await pickFromSheet(
      context: context,
      title: l.t('Somo', 'Subject'),
      options: [
        AppPickerOption(
          id: '',
          label: l.t('Yote', 'All'),
          icon: Icons.clear_all_rounded,
        ),
        for (final e in options)
          AppPickerOption(
            id: '${asInt(e['subjectID'] ?? e['id']) ?? s(e['id'] ?? e['name'])}',
            label: s(e['subject_name'] ?? e['name'] ?? e['label']),
            icon: Icons.menu_book_rounded,
          ),
      ],
    );
    if (p == null) return;
    setState(() {
      _subjectId = p.id;
      _subjectLabel = p.label;
    });
    await _load();
  }

  Map<String, dynamic>? _mapAt(List<String> keys) {
    for (final k in keys) {
      final v = _hub[k] ?? _filtersMeta[k];
      if (v is Map) return v.cast<String, dynamic>();
    }
    return null;
  }

  List<Map<String, dynamic>> _listAt(List<String> keys) {
    for (final k in keys) {
      final v = _hub[k];
      if (v is List) {
        return [
          for (final e in v)
            if (e is Map) e.cast<String, dynamic>(),
        ];
      }
    }
    return const [];
  }

  String _studentLine(Map<String, dynamic> st) {
    final id = '${asInt(st['studentID'] ?? st['id']) ?? ''}';
    final row = _resultsByStudent[id];
    if (row is! Map) return '';
    final m = row.cast<String, dynamic>();
    return [
      if (s(m['average'] ?? m['avg']).isNotEmpty) s(m['average'] ?? m['avg']),
      if (s(m['grade'] ?? m['division']).isNotEmpty)
        s(m['grade'] ?? m['division']),
      if (s(m['position'] ?? m['rank']).isNotEmpty)
        '#${s(m['position'] ?? m['rank'])}',
    ].join(' · ');
  }

  Widget _section(String title, Widget child) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _kvGrid(Map<String, dynamic> map) {
    final palette = context.palette;
    final entries = map.entries
        .where((e) => e.value is! Map && e.value is! List)
        .take(12)
        .toList();
    if (entries.isEmpty) {
      return Text(
        '—',
        style: TextStyle(color: palette.muted, fontFamily: 'Century Gothic'),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in entries)
          Container(
            width: (MediaQuery.sizeOf(context).width - 48) / 2,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.key.replaceAll('_', ' '),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${e.value}',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _pdf() async {
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Inapakua…', 'Downloading…'));
    try {
      final res = await context.read<TeacherApi>().myClassResultsPdf(
            payload: _payload(),
            query: {
              if (widget.subclassId != null) 'subclassID': widget.subclassId,
              if (_examId != null) 'examID': _examId,
            },
          );
      if (!mounted) return;
      await openDownloadedBytes(context, res: res, filename: 'results.pdf');
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    final terms = _optionList(
      _filtersMeta['terms'] ?? _filtersMeta['term_options'] ?? ['1', '2', '3'],
    );
    final years = _optionList(
      _filtersMeta['years'] ??
          _filtersMeta['academic_years'] ??
          (_year.isEmpty ? <String>[] : [_year]),
    );
    final types = _optionList(
      _filtersMeta['types'] ?? ['exam', 'test', 'assignment'],
    );
    final statuses = _optionList(
      _filtersMeta['statuses'] ?? ['Active', 'Inactive'],
    );
    final formats = _optionList(
      _filtersMeta['result_formats'] ?? ['both', 'marks', 'grades'],
    );

    final overview = _mapAt([
      'overview_statistics',
      'overview',
      'statistics',
      'stats',
    ]);
    final divisions = _mapAt([
      'division_distribution',
      'divisions',
      'division_stats',
    ]);
    final genderDiv = _mapAt([
      'male_female_per_division',
      'gender_division',
      'gender_per_division',
    ]);
    final classOverview = _mapAt(['class_overview', 'class_stats']);
    final comment = s(
      _hub['performance_comment'] ??
          _hub['comment'] ??
          _hub['class_comment'],
    );
    final top5 = _listAt(['top_5_students', 'top_5', 'top_students']);
    final subjectPerf = _listAt([
      'subject_performance_statistics',
      'subject_performance',
      'subject_stats',
    ]);

    Widget body;
    if (_loading && _hub.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && _hub.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(
            l.t('Vichujio', 'Filters'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Muhula', 'Term'),
            value: _term.isEmpty ? null : _term,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () => _pickSimple(
              title: l.t('Muhula', 'Term'),
              options: terms.isEmpty ? ['1', '2', '3'] : terms,
              current: _term,
              onPick: (v) => setState(() => _term = v),
            ),
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Mwaka', 'Academic Year'),
            value: _year.isEmpty ? null : _year,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () => _pickSimple(
              title: l.t('Mwaka', 'Academic Year'),
              options: years.isEmpty
                  ? [DateTime.now().year.toString()]
                  : years,
              current: _year,
              onPick: (v) => setState(() => _year = v),
            ),
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Aina', 'Type'),
            value: _type,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () => _pickSimple(
              title: l.t('Aina', 'Type'),
              options: types,
              current: _type,
              onPick: (v) => setState(() => _type = v),
            ),
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Hali ya mwanafunzi', 'Student Status'),
            value: _status,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () => _pickSimple(
              title: l.t('Hali', 'Status'),
              options: statuses,
              current: _status,
              onPick: (v) => setState(() => _status = v),
            ),
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Mtihani', 'Exam'),
            value: _examLabel.isEmpty ? null : _examLabel,
            placeholder: l.t('Chagua mtihani', 'Select exam'),
            onTap: _pickExam,
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Somo', 'Subject'),
            value: _subjectId.isEmpty ? l.t('Yote', 'All') : _subjectLabel,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: _pickSubject,
          ),
          const SizedBox(height: 8),
          AppSheetField(
            label: l.t('Muundo wa matokeo', 'Result format'),
            value: _resultFormat,
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () => _pickSimple(
              title: l.t('Muundo', 'Format'),
              options: formats,
              current: _resultFormat,
              onPick: (v) => setState(() => _resultFormat = v),
            ),
          ),
          if (_examId != null) ...[
            const SizedBox(height: 18),
            if (overview != null)
              _section(
                l.t('Takwimu kwa ujumla', 'Overview Statistics'),
                _kvGrid(overview),
              ),
            if (divisions != null)
              _section(
                l.t('Mgawanyo wa digrii', 'Division Distribution'),
                _kvGrid(divisions),
              ),
            if (genderDiv != null)
              _section(
                l.t('Wavulana/Wasichana kwa digrii', 'Male/Female per Division'),
                _kvGrid(genderDiv),
              ),
            if (classOverview != null)
              _section(
                l.t('Muhtasari wa darasa', 'Class Overview'),
                _kvGrid(classOverview),
              ),
            if (comment.isNotEmpty)
              _section(
                l.t('Maoni ya utendaji', 'Performance Comment'),
                Text(
                  comment,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    color: palette.text,
                    height: 1.35,
                  ),
                ),
              ),
            if (top5.isNotEmpty)
              _section(
                l.t('Wanafunzi 5 bora', 'Top 5 Students'),
                Column(
                  children: [
                    for (final t in top5.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _RowCard(
                          leading: const Icon(
                            Icons.emoji_events_rounded,
                            color: _orange,
                          ),
                          title: s(
                            t['full_name'] ?? t['student_name'] ?? t['name'],
                          ),
                          subtitle: [
                            if (s(t['average'] ?? t['avg']).isNotEmpty)
                              s(t['average'] ?? t['avg']),
                            if (s(t['position'] ?? t['rank']).isNotEmpty)
                              '#${s(t['position'] ?? t['rank'])}',
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            if (subjectPerf.isNotEmpty)
              _section(
                l.t('Takwimu za masomo', 'Subject Performance Statistics'),
                Column(
                  children: [
                    for (final sp in subjectPerf)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _RowCard(
                          leading: const Icon(
                            Icons.menu_book_rounded,
                            color: _blue,
                          ),
                          title: s(
                            sp['subject_name'] ?? sp['name'] ?? sp['subject'],
                          ),
                          subtitle: [
                            if (s(sp['average'] ?? sp['avg']).isNotEmpty)
                              s(sp['average'] ?? sp['avg']),
                            if (s(sp['pass_rate']).isNotEmpty)
                              s(sp['pass_rate']),
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            _section(
              l.t('Wanafunzi', 'Students'),
              _students.isEmpty
                  ? Text(
                      l.t('Hakuna data', 'No data'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        color: palette.muted,
                      ),
                    )
                  : Column(
                      children: [
                        for (final st in _students)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _RowCard(
                              leading: _initialAvatar(
                                context,
                                s(
                                  st['full_name'] ??
                                      st['student_name'] ??
                                      st['name'],
                                ),
                                photo: s(st['photo']),
                              ),
                              title: s(
                                st['full_name'] ??
                                    st['student_name'] ??
                                    st['name'],
                              ),
                              subtitle: () {
                                final line = _studentLine(st);
                                return line.isEmpty ? null : line;
                              }(),
                            ),
                          ),
                      ],
                    ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: AppEmptyState(
                title: l.t('Chagua mtihani', 'Select an exam'),
                actionLabel: l.t('Chagua', 'Choose'),
                onAction: _pickExam,
              ),
            ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Matokeo', 'Results'),
      subtitle: widget.classTitle.isEmpty ? null : widget.classTitle,
      actions: [
        IconButton(
          tooltip: 'PDF',
          onPressed: _examId == null ? null : _pdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
        ),
      ],
      body: ColoredBox(
        color: palette.page,
        child: RefreshIndicator(onRefresh: _load, child: body),
      ),
    );
  }
}

// ---- Send Attendance SMS --------------------------------------------------

class TeacherMyClassAttendanceSmsScreen extends StatefulWidget {
  final int? subclassId;
  final int? classId;
  final bool coordinator;
  final String classTitle;

  const TeacherMyClassAttendanceSmsScreen({
    super.key,
    this.subclassId,
    this.classId,
    this.coordinator = false,
    this.classTitle = '',
  });

  @override
  State<TeacherMyClassAttendanceSmsScreen> createState() =>
      _TeacherMyClassAttendanceSmsScreenState();
}

class _TeacherMyClassAttendanceSmsScreenState
    extends State<TeacherMyClassAttendanceSmsScreen> {
  bool _loading = true;
  bool _disabled = false;
  String? _error;
  String? _hint;
  String _title = '';
  String _scheduleLabel = '';
  String _periodLabel = '';
  String? _referenceDate;
  Map<String, dynamic> _counts = const {};
  List<Map<String, dynamic>> _recipients = const [];
  final Set<int> _sending = {};

  Map<String, Object?> get _scopeQuery => {
        if (widget.subclassId != null) 'subclassID': widget.subclassId,
        if (widget.classId != null) 'classID': widget.classId,
        if (widget.coordinator) 'coordinator': true,
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _disabled = false;
      _hint = null;
    });
    final api = context.read<TeacherApi>();
    try {
      final hubRes = await api.myClassAttendanceSmsHub(_scopeQuery);
      if (!mounted) return;
      final hub =
          (hubRes['data'] as Map?)?.cast<String, dynamic>() ?? hubRes;
      final enabled = hub['enabled'] != false && hub['available'] != false;
      if (!enabled) {
        setState(() {
          _loading = false;
          _disabled = true;
          _error = s(hub['error']).isEmpty
              ? friendlyError(
                  const ApiException(
                    'This feature is not allowed in your school.',
                    statusCode: 403,
                    code: 'attendance_sms_disabled',
                  ),
                )
              : s(hub['error']);
          _hint = s(hub['hint']);
        });
        return;
      }

      final ref = s(hub['reference_date']);
      final recipientsRes = await api.myClassAttendanceSmsRecipients({
        ..._scopeQuery,
        if (ref.isNotEmpty) 'reference_date': ref,
      });
      if (!mounted) return;
      final data = (recipientsRes['data'] as Map?)?.cast<String, dynamic>() ??
          recipientsRes;
      final raw = data['recipients'] ?? recipientsRes['recipients'];
      final list = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final e in raw) {
          if (e is Map) list.add(e.cast<String, dynamic>());
        }
      }
      final counts =
          (data['counts'] as Map?)?.cast<String, dynamic>() ??
          (recipientsRes['counts'] as Map?)?.cast<String, dynamic>() ??
          const {};

      setState(() {
        _loading = false;
        _title = s(hub['title']);
        _scheduleLabel = s(hub['schedule_label'] ?? hub['schedule']);
        _periodLabel = s(hub['period_label']);
        _referenceDate = ref.isEmpty ? null : ref;
        _counts = counts;
        _recipients = list;
      });
    } catch (e) {
      if (!mounted) return;
      final disabled = e is ApiException &&
          (e.code == 'attendance_sms_disabled' || e.statusCode == 403);
      setState(() {
        _loading = false;
        _disabled = disabled;
        _error = friendlyError(e);
        if (e is ApiException && e.errors != null) {
          _hint = s(e.errors!['hint']);
        }
      });
    }
  }

  int? _studentId(Map<String, dynamic> m) =>
      asInt(m['studentID'] ?? m['student_id'] ?? m['id']);

  bool _canSend(Map<String, dynamic> m) =>
      m['can_send'] == true ||
      (m['can_send'] != false &&
          m['already_sent'] != true &&
          s(m['parentPhone'] ?? m['parent_phone']).isNotEmpty);

  Future<void> _send(Map<String, dynamic> m) async {
    final l = context.read<LocaleProvider>();
    final id = _studentId(m);
    if (id == null || _sending.contains(id)) return;
    setState(() => _sending.add(id));
    try {
      await context.read<TeacherApi>().myClassAttendanceSmsSend({
        'studentID': id,
        if (widget.subclassId != null)
          'subclassID': widget.subclassId
        else if (asInt(m['subclassID'] ?? m['subclass_id']) != null)
          'subclassID': asInt(m['subclassID'] ?? m['subclass_id']),
        if (_referenceDate != null) 'reference_date': _referenceDate,
        if (widget.coordinator) 'coordinator': true,
        if (widget.classId != null) 'classID': widget.classId,
      });
      if (!mounted) return;
      showAppToast(context, l.t('SMS imetumwa', 'SMS sent'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
      if (e is ApiException && e.code == 'already_sent') {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _sending.remove(id));
    }
  }

  String _name(Map<String, dynamic> m) => s(
        m['studentName'] ??
            m['student_name'] ??
            m['full_name'] ??
            m['name'],
      );

  String _phone(Map<String, dynamic> m) =>
      s(m['parentPhone'] ?? m['parent_phone']);

  String _meta(Map<String, dynamic> m, LocaleProvider l) {
    final phone = _phone(m);
    final classLabel = s(m['classLabel'] ?? m['class_label']);
    final already = m['already_sent'] == true;
    final can = _canSend(m);
    final status = already
        ? l.t('Imetumwa', 'Sent')
        : phone.isEmpty
            ? l.t('Hakuna simu', 'No phone')
            : can
                ? null
                : l.t('Haiwezi', 'Unavailable');
    return [
      if (phone.isNotEmpty) phone,
      if (classLabel.isNotEmpty) classLabel,
      ?status,
    ].join(' · ');
  }

  Future<void> _preview(Map<String, dynamic> m) async {
    final l = context.read<LocaleProvider>();
    final preview = s(m['preview']);
    if (preview.isEmpty) return;
    final palette = context.palette;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        return Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + pad),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  l.t('Ujumbe', 'Message'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  preview,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    height: 1.4,
                    color: palette.text,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sendTrailing(Map<String, dynamic> m, LocaleProvider l) {
    final palette = context.palette;
    final id = _studentId(m);
    final already = m['already_sent'] == true;
    final can = _canSend(m);
    final busy = id != null && _sending.contains(id);
    if (busy) {
      return const SizedBox(
        width: 28,
        height: 28,
        child: Padding(
          padding: EdgeInsets.all(4),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (already) {
      return Icon(Icons.check_circle_rounded, color: _green, size: 22);
    }
    if (!can) {
      return Icon(Icons.phone_disabled_rounded, color: palette.muted, size: 20);
    }
    return TextButton(
      onPressed: () => _send(m),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(48, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        l.t('Tuma', 'Send'),
        style: const TextStyle(
          fontFamily: 'Century Gothic',
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = _title.isEmpty
        ? l.t('Tuma SMS ya mahudhurio', 'Send Attendance SMS')
        : _title;
    final subtitleParts = [
      if (widget.classTitle.isNotEmpty) widget.classTitle,
      if (_scheduleLabel.isNotEmpty) _scheduleLabel,
      if (_periodLabel.isNotEmpty) _periodLabel,
    ];
    final total = s(_counts['total']);
    final sendable = s(_counts['sendable']);
    final summary = [
      if (total.isNotEmpty) '${l.t('Jumla', 'Total')} $total',
      if (sendable.isNotEmpty) '${l.t('Tayari', 'Ready')} $sendable',
    ].join(' · ');

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_disabled || (_error != null && _recipients.isEmpty)) {
      body = AppEmptyState(
        title: _error ??
            l.t(
              'Kipengele hakiruhusiwi shuleni kwako.',
              'This feature is not allowed in your school.',
            ),
        subtitle: (_hint == null || _hint!.isEmpty) ? null : _hint,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_recipients.isEmpty) {
      body = AppEmptyState(
        title: l.t('Hakuna wapokeaji', 'No recipients'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                summary,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: palette.muted,
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _recipients.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final m = _recipients[i];
                  final name = _name(m);
                  final meta = _meta(m, l);
                  final hasPreview = s(m['preview']).isNotEmpty;
                  return _RowCard(
                    leading: _initialAvatar(context, name),
                    title: name.isEmpty ? '—' : name,
                    subtitle: meta.isEmpty ? null : meta,
                    trailing: _sendTrailing(m, l),
                    onTap: hasPreview ? () => _preview(m) : null,
                  );
                },
              ),
            ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: title,
      subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' · '),
      body: body,
    );
  }
}
