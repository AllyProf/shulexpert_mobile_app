import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

const _orange = Color(0xFFEF6C00);
const _blue = Color(0xFF1565C0);
const _green = Color(0xFF2E7D32);
const _teal = Color(0xFF00897B);

TextStyle _tBold(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 15,
  fontWeight: FontWeight.w800,
  color: context.palette.text,
);

TextStyle _tBody(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: context.palette.text,
  height: 1.3,
);

TextStyle _tMuted(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: AppColors.textSecondary,
);

BoxDecoration _card(BuildContext context) => BoxDecoration(
  color: context.palette.card,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: context.palette.border, width: 0.8),
);

Widget _sectionLabel(String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    text,
    style: const TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 13,
      fontWeight: FontWeight.w800,
    ),
  ),
);

Color _gradeColor(String g) {
  switch (g.toUpperCase()) {
    case 'A':
      return _green;
    case 'B':
      return _teal;
    case 'C':
      return _blue;
    case 'D':
      return _orange;
    case 'E':
    case 'F':
      return AppColors.error;
    default:
      return AppColors.textSecondary;
  }
}

/// Whole numbers only — strips decimals from API averages / rates.
String _fmtNum(dynamic v) {
  final raw = s(v);
  if (raw.isEmpty) return '';
  final hasPct = raw.contains('%');
  final cleaned = raw.replaceAll('%', '').replaceAll(',', '').trim();
  final n = num.tryParse(cleaned);
  if (n == null) return raw;
  return '${n.round()}${hasPct ? '%' : ''}';
}

/// Academic / class-teacher **result** (marks) approvals.
/// Do **not** confuse with Exams → Approvals (exam **papers**).
class TeacherResultApprovalsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;

  const TeacherResultApprovalsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<TeacherResultApprovalsScreen> createState() =>
      _TeacherResultApprovalsScreenState();
}

class _TeacherResultApprovalsScreenState
    extends State<TeacherResultApprovalsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().resultApprovals();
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

  List<Map<String, dynamic>> _list(String key) {
    final d = _data;
    if (d == null) return const [];
    final direct = asMaps(d[key]);
    if (direct.isNotEmpty) return direct;
    return asMaps(asMap(d['approvals'])[key]);
  }

  int? _examId(Map<String, dynamic> m) =>
      asInt(m['examID'] ?? m['exam_id'] ?? m['id']);

  String _title(Map<String, dynamic> m) => s(
    m['exam_name'] ??
        m['examination_name'] ??
        m['title'] ??
        m['name'] ??
        'Exam',
  );

  String _meta(Map<String, dynamic> m) => [
    s(m['term']),
    s(m['year']),
    s(m['role_name'] ?? m['current_role']),
    s(m['status']),
  ].where((e) => e.isNotEmpty).join(' · ');

  Future<void> _open(Map<String, dynamic> row) async {
    final id = _examId(row);
    if (id == null) {
      showAppToast(
        context,
        context.read<LocaleProvider>().t(
          'Mtihani hauna kitambulisho',
          'Exam id missing',
        ),
        error: true,
      );
      return;
    }
    await context.push('/teacher/exams/result-approvals/$id', extra: row);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final pending = _list('pending');
    final special = _list('special');
    final waiting = _list('waiting');

    return AppScreenScaffold(
      title: l.t('Idhini za matokeo', 'Result approvals'),
      subtitle: l.t(
        'Idhinisha alama (si karatasi)',
        'Approve marks (not papers)',
      ),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: _loading && _data == null
          ? const SkeletonList()
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : Column(
              children: [
                Material(
                  color: context.palette.card,
                  child: TabBar(
                    controller: _tabs,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelColor: AppColors.primary,
                    unselectedLabelColor: context.palette.muted,
                    indicatorColor: AppColors.primary,
                    labelStyle: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                    tabs: [
                      Tab(
                        text:
                            '${l.t('Yanasubiri', 'Pending')} (${pending.length})',
                      ),
                      Tab(
                        text:
                            '${l.t('Maalum', 'Special')} (${special.length})',
                      ),
                      Tab(
                        text:
                            '${l.t('Zinasubiri', 'Waiting')} (${waiting.length})',
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _ResultList(
                        items: pending,
                        empty: l.t(
                          'Hakuna matokeo yanayosubiri',
                          'No pending result approvals',
                        ),
                        iconColor: _orange,
                        titleOf: _title,
                        metaOf: _meta,
                        onTap: _open,
                        onRefresh: _load,
                      ),
                      _ResultList(
                        items: special,
                        empty: l.t('Hakuna maalum', 'No special items'),
                        iconColor: _teal,
                        titleOf: _title,
                        metaOf: _meta,
                        onTap: _open,
                        onRefresh: _load,
                      ),
                      _ResultList(
                        items: waiting,
                        empty: l.t('Hakuna zinazosubiri', 'Nothing waiting'),
                        iconColor: _blue,
                        titleOf: _title,
                        metaOf: _meta,
                        onTap: _open,
                        onRefresh: _load,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _ResultList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final String empty;
  final Color iconColor;
  final String Function(Map<String, dynamic>) titleOf;
  final String Function(Map<String, dynamic>) metaOf;
  final Future<void> Function(Map<String, dynamic>) onTap;
  final Future<void> Function() onRefresh;

  const _ResultList({
    required this.items,
    required this.empty,
    required this.iconColor,
    required this.titleOf,
    required this.metaOf,
    required this.onTap,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [AppEmptyState(title: empty, imageHeight: 180)],
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final m = items[i];
          final status = s(m['status']);
          return AppListCard(
            icon: Icons.fact_check_rounded,
            iconColor: iconColor,
            title: titleOf(m),
            category: metaOf(m),
            status: status.isEmpty ? null : status,
            statusColor: status.toLowerCase().contains('pending')
                ? _orange
                : _green,
            onTap: () => onTap(m),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Detail — same mobile language as Sessions / Exams / Attendance
// ---------------------------------------------------------------------------

class TeacherResultApprovalDetailScreen extends StatefulWidget {
  final int examId;
  final Map<String, dynamic>? seed;

  const TeacherResultApprovalDetailScreen({
    super.key,
    required this.examId,
    this.seed,
  });

  @override
  State<TeacherResultApprovalDetailScreen> createState() =>
      _TeacherResultApprovalDetailScreenState();
}

class _TeacherResultApprovalDetailScreenState
    extends State<TeacherResultApprovalDetailScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _mainClassId = 'all';
  String _subclassId = 'all';
  int? _expandedStudentId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final hub = await context.read<TeacherApi>().resultApprovalHub(
        widget.examId,
        query: {
          'main_class_id': _mainClassId,
          'subclass_id': _subclassId,
        },
      );
      if (!mounted) return;
      if (hub['success'] == false) {
        throw FormError(
          s(hub['message']).isEmpty ? s(hub['error']) : s(hub['message']),
        );
      }
      var data = asMap(hub['data'] ?? hub);

      if (asMaps(data['results']).isEmpty && data['show_only_roadmap'] != true) {
        try {
          final f = await context.read<TeacherApi>().resultApprovalFiltered(
            widget.examId,
            query: {
              'main_class_id': _mainClassId,
              'subclass_id': _subclassId,
            },
          );
          final filtered = asMap(f['data'] ?? f);
          data = {
            ...data,
            if (asMaps(filtered['results']).isNotEmpty)
              'results': filtered['results'],
            if (asMap(filtered['results_statistics']).isNotEmpty)
              'results_statistics': filtered['results_statistics'],
            if (asMap(filtered['attendance_stats']).isNotEmpty)
              'attendance_stats': filtered['attendance_stats'],
          };
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
        _expandedStudentId = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  bool get _canApprove =>
      _data?['can_approve'] == true && _data?['show_only_roadmap'] != true;

  bool _sectionVisible(String key) {
    final sections = asMaps(_data?['page_sections']);
    if (sections.isEmpty) return true;
    for (final sec in sections) {
      final id = s(sec['key'] ?? sec['id'] ?? sec['name'] ?? sec['section']);
      if (id.toLowerCase().contains(key.toLowerCase()) ||
          s(sec['type']).toLowerCase().contains(key.toLowerCase())) {
        return sec['visible'] != false;
      }
    }
    return true;
  }

  List<Map<String, dynamic>> get _resultBlocks {
    final raw = asMaps(_data?['results']);
    if (raw.isNotEmpty) return raw;
    final students = asMaps(_data?['students']);
    if (students.isEmpty) return const [];
    return [
      {
        'class_name': s(_data?['class_name']),
        'subclass_name': s(_data?['subclass_name']),
        'students': students,
      },
    ];
  }

  Future<void> _pickClass() async {
    final l = context.read<LocaleProvider>();
    final classes =
        asMaps(_data?['classes'] ?? asMap(_data?['filters'])['classes']);
    final p = await pickFromSheet(
      context: context,
      title: l.t('Darasa', 'Class'),
      options: [
        AppPickerOption(id: 'all', label: l.t('Madarasa yote', 'All classes')),
        for (final c in classes)
          AppPickerOption(
            id: '${asInt(c['classID'] ?? c['id']) ?? s(c['classID'])}',
            label: s(c['class_name'] ?? c['name']),
          ),
      ],
    );
    if (p == null) return;
    setState(() {
      _mainClassId = p.id.isEmpty ? 'all' : p.id;
      _subclassId = 'all';
    });
    await _load();
  }

  Future<void> _pickSubclass() async {
    final l = context.read<LocaleProvider>();
    final subclasses =
        asMaps(_data?['subclasses'] ?? asMap(_data?['filters'])['subclasses']);
    final p = await pickFromSheet(
      context: context,
      title: l.t('Kundi', 'Stream'),
      options: [
        AppPickerOption(id: 'all', label: l.t('Makundi yote', 'All streams')),
        for (final c in subclasses)
          AppPickerOption(
            id: '${asInt(c['subclassID'] ?? c['id']) ?? s(c['subclassID'])}',
            label: s(c['subclass_name'] ?? c['name'] ?? c['subclassID']),
          ),
      ],
    );
    if (p == null) return;
    setState(() => _subclassId = p.id.isEmpty ? 'all' : p.id);
    await _load();
  }

  Future<void> _submit({required bool approve}) async {
    final l = context.read<LocaleProvider>();
    if (!_canApprove) {
      showAppToast(
        context,
        l.t('Huwezi kuidhinisha sasa', 'You cannot approve right now'),
        error: true,
      );
      return;
    }
    final comment = TextEditingController();
    final api = context.read<TeacherApi>();
    try {
      final result = await showFormSheet(
        context: context,
        title: approve
            ? l.t('Idhinisha matokeo', 'Approve results')
            : l.t('Kataa matokeo', 'Reject results'),
        submitLabel: approve
            ? l.t('Idhinisha', 'Approve')
            : l.t('Kataa', 'Reject'),
        fields: (ctx, set) => [
          BoardTextField(
            label: approve
                ? l.t('Maoni (hiari)', 'Comment (optional)')
                : l.t('Sababu *', 'Reason *'),
            controller: comment,
            maxLines: 3,
          ),
        ],
        onSubmit: () async {
          if (!approve && comment.text.trim().length < 3) {
            throw FormError(l.t('Andika sababu', 'Enter a reason'));
          }
          setState(() => _saving = true);
          try {
            final res = await api.submitResultApproval(
              examId: widget.examId,
              action: approve ? 'approve' : 'reject',
              comment: approve ? comment.text.trim() : null,
              rejectionReason: approve ? null : comment.text.trim(),
              subclassId:
                  _subclassId == 'all' ? null : int.tryParse(_subclassId),
              mainClassId:
                  _mainClassId == 'all' ? null : int.tryParse(_mainClassId),
            );
            return s(res['message']).isEmpty
                ? (approve
                      ? l.t('Imeidhinishwa', 'Approved')
                      : l.t('Imekataliwa', 'Rejected'))
                : s(res['message']);
          } finally {
            if (mounted) setState(() => _saving = false);
          }
        },
      );
      if (result != null && mounted) {
        showAppToast(context, result);
        await _load();
      }
    } finally {
      comment.dispose();
    }
  }

  String _labelFor(String id, List<Map<String, dynamic>> items, String allLabel) {
    if (id == 'all') return allLabel;
    for (final c in items) {
      final cid =
          '${asInt(c['classID'] ?? c['subclassID'] ?? c['id']) ?? s(c['classID'] ?? c['subclassID'])}';
      if (cid == id) {
        return s(c['class_name'] ?? c['subclass_name'] ?? c['name'] ?? id);
      }
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final exam = asMap(_data?['examination'] ?? _data?['exam']);
    final current = asMap(_data?['current_approval']);
    final chain = asMaps(_data?['chain']);
    final attendance = asMap(_data?['attendance_stats']);
    final resultStats = asMap(_data?['results_statistics']);
    final overall = asMap(_data?['overall_statistics']);
    final totalCount = asInt(_data?['results_total_count']) ??
        _resultBlocks.fold<int>(
          0,
          (n, b) => n + asMaps(b['students']).length,
        );
    final title = s(exam['exam_name']).isEmpty
        ? l.t('Idhinisha matokeo', 'Approve results')
        : s(exam['exam_name']);
    final classes =
        asMaps(_data?['classes'] ?? asMap(_data?['filters'])['classes']);
    final subclasses =
        asMaps(_data?['subclasses'] ?? asMap(_data?['filters'])['subclasses']);
    final examEnded =
        _data?['exam_has_ended'] == true || attendance.isNotEmpty;
    final bySubject = asMaps(
      attendance['by_subject'] ??
          attendance['subjects'] ??
          attendance['attendance_by_subject'],
    );
    final subjectStats = asMaps(
      resultStats['subject_stats'] ?? resultStats['subjects'],
    );

    final heroSub = [
      s(exam['term']),
      s(exam['year']),
      if (s(current['role_name']).isNotEmpty) s(current['role_name']),
      if (s(current['status']).isNotEmpty) s(current['status']),
    ].where((e) => e.isNotEmpty).join(' · ');

    Widget? bottom;
    if (_canApprove && _data != null && _sectionVisible('approval')) {
      bottom = SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          color: context.palette.card,
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => _submit(approve: false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      l.t('Kataa', 'Reject'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _saving ? null : () => _submit(approve: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      l.t('Idhinisha', 'Approve'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return AppScreenScaffold(
      title: title,
      subtitle: heroSub,
      bottomBar: bottom,
      body: _loading && _data == null
          ? const SkeletonList()
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  // Hero
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.fact_check_rounded,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              if (heroSub.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  heroSub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.8),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Filters first
                  const SizedBox(height: 14),
                  _sectionLabel(l.t('Chuja matokeo', 'Filter results')),
                  Row(
                    children: [
                      Expanded(
                        child: AppSheetField(
                          label: l.t('Darasa', 'Class'),
                          value: _labelFor(
                            _mainClassId,
                            classes,
                            l.t('Yote', 'All'),
                          ),
                          placeholder: l.t('Chagua', 'Choose'),
                          onTap: _pickClass,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppSheetField(
                          label: l.t('Kundi', 'Stream'),
                          value: _labelFor(
                            _subclassId,
                            subclasses,
                            l.t('Yote', 'All'),
                          ),
                          placeholder: l.t('Chagua', 'Choose'),
                          onTap: _pickSubclass,
                        ),
                      ),
                    ],
                  ),

                  // Chain
                  if (chain.isNotEmpty && _sectionVisible('chain')) ...[
                    const SizedBox(height: 14),
                    _sectionLabel(l.t('Mnyororo wa idhini', 'Approval chain')),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: _card(context),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < chain.length; i++) ...[
                              if (i > 0)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 14,
                                    color: Colors.grey.shade400,
                                  ),
                                ),
                              _ChainChip(step: chain[i]),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],

                  // Attendance summary
                  if (examEnded &&
                      attendance.isNotEmpty &&
                      _sectionVisible('attendance')) ...[
                    const SizedBox(height: 14),
                    _sectionLabel(
                      l.t('Takwimu za mahudhurio', 'Examination statistics'),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: _card(context),
                      child: Row(
                        children: [
                          _StatCell(
                            label: l.t('Walitarajiwa', 'Expected'),
                            value: _fmtNum(
                              attendance['expected'] ??
                                  attendance['expected_count'] ??
                                  attendance['total'],
                            ),
                            color: _blue,
                          ),
                          _StatCell(
                            label: l.t('Waliohudhuria', 'Present'),
                            value: _fmtNum(
                              attendance['present'] ??
                                  attendance['present_count'],
                            ),
                            color: _green,
                          ),
                          _StatCell(
                            label: l.t('Hawajahudhuria', 'Absent'),
                            value: _fmtNum(
                              attendance['absent'] ??
                                  attendance['absent_count'],
                            ),
                            color: _orange,
                          ),
                        ],
                      ),
                    ),
                    if (bySubject.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _sectionLabel(
                        l.t('Mahudhurio kwa somo', 'Attendance by subject'),
                      ),
                      for (final sub in bySubject) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                            decoration: _card(context),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _teal.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.menu_book_rounded,
                                    color: _teal,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    s(
                                      sub['subject_name'] ??
                                          sub['name'] ??
                                          sub['subject'],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _tBody(context).copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${_fmtNum(sub['present'] ?? sub['present_count'])}P',
                                  style: _tMuted(context).copyWith(
                                    color: _green,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_fmtNum(sub['absent'] ?? sub['absent_count'])}A',
                                  style: _tMuted(context).copyWith(
                                    color: _orange,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],

                  // Result stats
                  if (_sectionVisible('statistics') ||
                      _sectionVisible('results_statistics') ||
                      resultStats.isNotEmpty ||
                      overall.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _sectionLabel(
                      l.t('Takwimu za matokeo', 'Results statistics'),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: _card(context),
                      child: Row(
                        children: [
                          _StatCell(
                            label: l.t('Wanafunzi', 'Students'),
                            value: _fmtNum(
                              asInt(
                                    overall['total_students'] ??
                                        resultStats['total_students'],
                                  ) ??
                                  totalCount,
                            ),
                            color: _blue,
                          ),
                          _StatCell(
                            label: l.t('Wastani', 'Average'),
                            value: _fmtNum(
                              overall['average'] ??
                                  overall['average_marks'] ??
                                  resultStats['average'] ??
                                  resultStats['average_marks'],
                            ),
                            color: _teal,
                          ),
                          _StatCell(
                            label: l.t('Kupita', 'Pass'),
                            value: _fmtNum(
                              overall['pass_rate'] ??
                                  overall['pass_percentage'] ??
                                  resultStats['pass_rate'],
                            ),
                            color: _green,
                          ),
                        ],
                      ),
                    ),
                    if (subjectStats.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      for (final sub in subjectStats)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                            decoration: _card(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s(
                                    sub['subject_name'] ??
                                        sub['name'] ??
                                        sub['subject'],
                                  ),
                                  style: _tBody(context).copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final g in const [
                                      'A',
                                      'B',
                                      'C',
                                      'D',
                                      'E',
                                      'F',
                                    ])
                                      if ((asInt(
                                                asMap(
                                                      sub['grades'] ??
                                                          sub['grade_stats'],
                                                    )[g] ??
                                                    sub['grade_$g'] ??
                                                    sub[g],
                                              ) ??
                                              0) >
                                          0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _gradeColor(g)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '$g ${asInt(asMap(sub['grades'] ?? sub['grade_stats'])[g] ?? sub['grade_$g'] ?? sub[g])}',
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontWeight: FontWeight.w800,
                                              fontSize: 11,
                                              color: _gradeColor(g),
                                            ),
                                          ),
                                        ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],

                  // Marks — student list cards (native, expandable)
                  if (_sectionVisible('results') ||
                      _resultBlocks.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _sectionLabel(
                      l.t(
                        'Alama ($totalCount)',
                        'Marks ($totalCount)',
                      ),
                    ),
                    if (_resultBlocks.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: _card(context),
                        child: Text(
                          _canApprove
                              ? l.t(
                                  'Hakuna alama kwa kichujio hiki',
                                  'No marks for this filter',
                                )
                              : l.t(
                                  'Orodha ya idhini pekee — hatua ya awali bado',
                                  'Roadmap only — earlier step still pending',
                                ),
                          textAlign: TextAlign.center,
                          style: _tMuted(context),
                        ),
                      )
                    else
                      for (final block in _resultBlocks) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            [
                              s(block['class_name']),
                              s(
                                block['subclass_name'] ?? block['subclassID'],
                              ),
                              '${asMaps(block['students']).length}',
                            ].where((e) => e.isNotEmpty).join(' · '),
                            style: _tMuted(context).copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        for (final st in asMaps(block['students']))
                          _StudentMarkCard(
                            student: st,
                            expanded: asInt(st['studentID'] ?? st['id']) ==
                                _expandedStudentId,
                            onTap: () {
                              final id = asInt(st['studentID'] ?? st['id']);
                              setState(() {
                                _expandedStudentId =
                                    _expandedStudentId == id ? null : id;
                              });
                            },
                          ),
                      ],
                  ],
                ],
              ),
            ),
    );
  }
}

class _ChainChip extends StatelessWidget {
  final Map<String, dynamic> step;
  const _ChainChip({required this.step});

  @override
  Widget build(BuildContext context) {
    final status = s(step['status']).toLowerCase();
    final color = status.contains('approv') ||
            status == 'done' ||
            status == 'completed'
        ? _green
        : status.contains('reject')
            ? AppColors.error
            : status.contains('pending') || status.contains('wait')
                ? _orange
                : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            status.contains('approv')
                ? Icons.check_circle_rounded
                : Icons.circle,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            s(step['role_name'] ?? step['name']),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 11,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCell({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const Expanded(child: SizedBox.shrink());
    return Expanded(
      child: Column(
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
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentMarkCard extends StatelessWidget {
  final Map<String, dynamic> student;
  final bool expanded;
  final VoidCallback onTap;

  const _StudentMarkCard({
    required this.student,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final name = s(
      student['student_name'] ?? student['full_name'] ?? student['name'],
    );
    final adm = s(student['admission_number']);
    final subjects = asMaps(student['subjects']);
    final total = _fmtNum(student['total_marks'] ?? student['total']);
    final avg = _fmtNum(student['average_marks'] ?? student['average']);
    final grade = s(student['grade']);
    final markSummary = subjects.isNotEmpty
        ? subjects
            .map((sub) {
              final m = _fmtNum(sub['marks'] ?? sub['score']);
              final g = s(sub['grade']);
              if (m.isEmpty && g.isEmpty) return '';
              return g.isEmpty ? m : (m.isEmpty ? g : '$m$g');
            })
            .where((e) => e.isNotEmpty)
            .join(' · ')
        : [
            if (total.isNotEmpty) total,
            if (grade.isNotEmpty) grade,
          ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: _card(context).copyWith(
            border: Border.all(
              color: expanded
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : context.palette.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      name.isEmpty ? '?' : name[0].toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: _tBold(context).copyWith(fontSize: 14)),
                        if (adm.isNotEmpty || markSummary.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (adm.isNotEmpty) adm,
                              if (markSummary.isNotEmpty) markSummary,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _tMuted(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 10),
                Divider(height: 1, color: context.palette.border),
                const SizedBox(height: 10),
                if (subjects.isEmpty)
                  Text(
                    [
                      if (total.isNotEmpty)
                        '${l.t('Jumla', 'Total')}: $total',
                      if (avg.isNotEmpty) '${l.t('Wastani', 'Avg')}: $avg',
                      if (grade.isNotEmpty)
                        '${l.t('Daraja', 'Grade')}: $grade',
                    ].where((e) => e.isNotEmpty).join(' · '),
                    style: _tBody(context),
                  )
                else
                  for (final sub in subjects)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s(sub['subject_name'] ?? sub['name']),
                              style: _tBody(context),
                            ),
                          ),
                          Text(
                            _fmtNum(sub['marks'] ?? sub['score']).isEmpty
                                ? '—'
                                : _fmtNum(sub['marks'] ?? sub['score']),
                            style: _tBold(context).copyWith(fontSize: 14),
                          ),
                          if (s(sub['grade']).isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _gradeColor(s(sub['grade']))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                s(sub['grade']),
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: _gradeColor(s(sub['grade'])),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                if (subjects.isNotEmpty &&
                    (total.isNotEmpty || avg.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      [
                        if (total.isNotEmpty)
                          '${l.t('Jumla', 'Total')}: $total',
                        if (avg.isNotEmpty)
                          '${l.t('Wastani', 'Avg')}: $avg',
                      ].join(' · '),
                      style: _tMuted(context).copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
