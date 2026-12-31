import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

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
  height: 1.35,
);

TextStyle _tMuted(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: AppColors.textSecondary,
);

Future<Map<String, dynamic>> _load(TeacherApi api, String path) async {
  final res = await api.page(path);
  if (res['success'] == false) throw FormError(s(res['message']));
  return asMap(res['data'] ?? res);
}

BoxDecoration _card(BuildContext context) => BoxDecoration(
  color: context.palette.card,
  borderRadius: BorderRadius.circular(16),
  border: Border.all(color: context.palette.border, width: 0.8),
);

Widget _sectionTitle(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
  child: Text(text, style: _tBold(context)),
);

/// Compact red summary card under the screen header.
Widget _schemeHeroCard({
  required String title,
  required String subtitle,
  IconData icon = Icons.menu_book_rounded,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Colors.white.withValues(alpha: 0.9)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.isEmpty ? '—' : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
  );
}

// ===========================================================================
// View
// ===========================================================================

class TeacherSchemeViewScreen extends StatefulWidget {
  final int schemeId;
  const TeacherSchemeViewScreen({super.key, required this.schemeId});

  @override
  State<TeacherSchemeViewScreen> createState() =>
      _TeacherSchemeViewScreenState();
}

class _TeacherSchemeViewScreenState extends State<TeacherSchemeViewScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final api = context.read<TeacherApi>();
      var data = await _load(api, '/scheme-of-work/${widget.schemeId}');
      // View payload sometimes omits the full table — fall back to manage.
      if (asMaps(data['table']).isEmpty &&
          asMaps(asMap(data['scheme'])['table']).isEmpty &&
          asMaps(data['items']).isEmpty) {
        try {
          final manage = await _load(
            api,
            '/scheme-of-work/${widget.schemeId}/manage',
          );
          data = {...data, ...manage};
        } catch (_) {}
      }
      if (!mounted) return;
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

  List<String> _objectives(Map<String, dynamic> d) {
    final raw = d['learning_objectives'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if ((e is Map ? s(e['text'] ?? e['objective_text']) : s(e)).isNotEmpty)
          e is Map ? s(e['text'] ?? e['objective_text']) : s(e),
    ];
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> d) {
    final table = asMaps(
      d['table'] ??
          asMap(d['scheme'])['table'] ??
          d['items'] ??
          asMap(d['scheme'])['items'],
    );
    final items = <Map<String, dynamic>>[];
    for (final r in table) {
      final type = s(r['type']);
      if (type == 'holiday') continue;
      // Keep item + filled empty_month rows (API often keeps type=empty_month
      // after the teacher enters competence / activities).
      final hasContent =
          s(r['main_competence']).isNotEmpty ||
          s(r['specific_competences']).isNotEmpty ||
          s(r['learning_activities']).isNotEmpty ||
          s(r['specific_activities']).isNotEmpty ||
          s(r['week']).isNotEmpty ||
          s(r['teaching_methods']).isNotEmpty ||
          s(r['assessment_tools']).isNotEmpty ||
          type.isEmpty ||
          type == 'item';
      if (!hasContent) continue;
      items.add(r);
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final d = _data ?? const <String, dynamic>{};
    final objectives = _objectives(d);
    final rows = _rows(d);
    final subject = s(d['subject'] ?? asMap(d['scheme'])['subject_name']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            _schemeHeroCard(
              icon: Icons.menu_book_rounded,
              title: subject,
              subtitle: [
                s(d['school_name']),
                s(d['teacher_name']),
                s(d['class'] ?? asMap(d['scheme'])['class_name']),
                '${d['year'] ?? asMap(d['scheme'])['year'] ?? ''}',
                if (rows.isNotEmpty) '${rows.length} ${l.t('safu', 'rows')}',
              ].where((e) => e.isNotEmpty).join(' · '),
            ),
            const SizedBox(height: 18),
            _sectionTitle(
              context,
              s(d['learning_objectives_title']).isEmpty
                  ? l.t('Malengo ya kujifunza', 'Learning objectives')
                  : s(d['learning_objectives_title']),
            ),
            if (objectives.isEmpty)
              Text(
                l.t('Hakuna malengo', 'No objectives yet'),
                style: _tMuted(context),
              )
            else
              Container(
                decoration: _card(context),
                child: Column(
                  children: [
                    for (var i = 0; i < objectives.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${i + 1}.',
                              style: _tBold(context).copyWith(
                                fontSize: 13,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                objectives[i],
                                style: _tBody(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 14),
            _sectionTitle(
              context,
              l.t('Jedwali la Scheme', 'Scheme of Work Table'),
            ),
            if (rows.isEmpty)
              Text(l.t('Hakuna safu', 'No rows yet'), style: _tMuted(context))
            else
              _SchemeTable(rows: rows, l: l),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Scheme of work', 'Scheme of work'),
      subtitle: subject.isEmpty ? null : subject,
      actions: [
        IconButton(
          tooltip: l.t('Simamia', 'Manage'),
          icon: const Icon(Icons.edit_rounded, color: Colors.white),
          onPressed: () async {
            await context.push(
              '/teacher/scheme/manage',
              extra: {'schemeId': widget.schemeId},
            );
            if (mounted) _fetch();
          },
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
          onSelected: (v) {
            final id = widget.schemeId;
            downloadAndOpen(
              context,
              v == 'pdf'
                  ? '/scheme-of-work/$id/pdf'
                  : '/scheme-of-work/$id/excel',
              filename: 'Scheme_of_Work_$id',
            );
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'pdf', child: Text('PDF')),
            PopupMenuItem(value: 'excel', child: Text('Excel')),
          ],
        ),
      ],
      body: body,
    );
  }
}

class _SchemeTable extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  final LocaleProvider l;
  const _SchemeTable({required this.rows, required this.l});

  List<MapEntry<String, String>> _fields(Map<String, dynamic> row) => [
    MapEntry(l.t('Uwezo mkuu', 'Main Competence'), s(row['main_competence'])),
    MapEntry(
      l.t('Uwezo maalum', 'Specific Competences'),
      s(row['specific_competences']),
    ),
    MapEntry(
      l.t('Shughuli za kujifunza', 'Learning Activities'),
      s(row['learning_activities']),
    ),
    MapEntry(
      l.t('Shughuli maalum', 'Specific Activities'),
      s(row['specific_activities']),
    ),
    MapEntry(l.t('Mwezi', 'Month'), s(row['month'])),
    MapEntry(l.t('Wiki', 'Week'), s(row['week'])),
    MapEntry(
      l.t('Idadi ya vipindi', 'Number of Periods'),
      s(row['number_of_periods']),
    ),
    MapEntry(
      l.t('Mbinu za kufundisha', 'Teaching and Learning Methods'),
      s(row['teaching_methods']),
    ),
    MapEntry(
      l.t('Rasilimali', 'Teaching and Learning Resources'),
      s(row['teaching_resources']),
    ),
    MapEntry(
      l.t('Zana za tathmini', 'Assessment Tools'),
      s(row['assessment_tools']),
    ),
    MapEntry(l.t('Marejeo', 'References'), s(row['references'])),
    MapEntry(l.t('Maelezo', 'Remarks'), s(row['remarks'])),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++)
          _SchemeRowBlock(
            index: i,
            row: rows[i],
            fields: _fields(rows[i]),
            l: l,
          ),
      ],
    );
  }
}

class _SchemeRowBlock extends StatelessWidget {
  final int index;
  final Map<String, dynamic> row;
  final List<MapEntry<String, String>> fields;
  final LocaleProvider l;
  const _SchemeRowBlock({
    required this.index,
    required this.row,
    required this.fields,
    required this.l,
  });

  @override
  Widget build(BuildContext context) {
    final done =
        row['is_done'] == true || s(row['remarks']).toLowerCase() == 'done';
    final no = row['row_number'] ?? index + 1;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: _card(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            color: context.palette.chip,
            child: Row(
              children: [
                Text(
                  '#$no',
                  style: _tBold(context)
                      .copyWith(fontSize: 13, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    [
                      s(row['month']),
                      s(row['week']).isEmpty
                          ? ''
                          : '${l.t('Wiki', 'Week')} ${s(row['week'])}',
                      s(row['number_of_periods']).isEmpty
                          ? ''
                          : '${s(row['number_of_periods'])} ${l.t('vipindi', 'periods')}',
                    ].where((e) => e.isNotEmpty).join(' · '),
                    style: _tMuted(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  done ? Icons.check_rounded : Icons.radio_button_unchecked,
                  size: 20,
                  color: done ? AppColors.success : AppColors.textHint,
                ),
              ],
            ),
          ),
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(
                      fields[i].key,
                      style: _tMuted(context).copyWith(fontSize: 11),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      fields[i].value.trim().isEmpty ? '—' : fields[i].value,
                      style: _tBody(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ===========================================================================
// Create
// ===========================================================================

class TeacherSchemeCreateScreen extends StatefulWidget {
  final int classSubjectId;
  final int? year;
  const TeacherSchemeCreateScreen({
    super.key,
    required this.classSubjectId,
    this.year,
  });

  @override
  State<TeacherSchemeCreateScreen> createState() =>
      _TeacherSchemeCreateScreenState();
}

class _TeacherSchemeCreateScreenState extends State<TeacherSchemeCreateScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final List<TextEditingController> _objectives = [];
  final List<Map<String, TextEditingController>> _rows = [];
  final List<Map<String, dynamic>> _meta = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  @override
  void dispose() {
    _disposeEditors();
    super.dispose();
  }

  void _disposeEditors() {
    for (final c in _objectives) {
      c.dispose();
    }
    for (final r in _rows) {
      for (final c in r.values) {
        c.dispose();
      }
    }
    _objectives.clear();
    _rows.clear();
    _meta.clear();
  }

  TextEditingController _c(String v) => TextEditingController(text: v);

  Map<String, TextEditingController> _newRowEditors([
    Map<String, dynamic> row = const {},
  ]) => {
    'main_competence': _c(s(row['main_competence'])),
    'specific_competences': _c(s(row['specific_competences'])),
    'learning_activities': _c(s(row['learning_activities'])),
    'specific_activities': _c(s(row['specific_activities'])),
    'week': _c(s(row['week'])),
    'number_of_periods': _c(s(row['number_of_periods'])),
    'teaching_methods': _c(s(row['teaching_methods'])),
    'teaching_resources': _c(s(row['teaching_resources'])),
    'assessment_tools': _c(s(row['assessment_tools'])),
    'references': _c(s(row['references'])),
  };

  bool _rowHasContent(Map<String, TextEditingController> eds) =>
      eds.values.any((c) => c.text.trim().isNotEmpty);

  void _addRowAfter(int index) {
    final month = s(_meta[index]['month']);
    if (month.isEmpty) return;
    setState(() {
      _meta.insert(index + 1, {'type': 'empty_month', 'month': month});
      _rows.insert(index + 1, _newRowEditors());
    });
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Safu imeongezwa', 'Row added'));
  }

  void _removeRowAt(int index) {
    setState(() {
      final removed = _rows.removeAt(index);
      for (final c in removed.values) {
        c.dispose();
      }
      _meta.removeAt(index);
    });
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Safu imeondolewa', 'Row removed'));
  }

  void _apply(Map<String, dynamic> data) {
    _disposeEditors();
    _objectives.add(_c(''));

    final table = asMaps(data['table']);
    if (table.isNotEmpty) {
      for (final row in table) {
        final type = s(row['type']).isEmpty ? 'empty_month' : s(row['type']);
        if (type == 'holiday') {
          _meta.add({
            'type': 'holiday',
            'label': s(row['label'] ?? row['name']),
          });
          _rows.add({});
          continue;
        }
        _meta.add({'type': type, 'month': s(row['month'])});
        _rows.add(_newRowEditors(row));
      }
    } else {
      const months = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
      for (final m in months) {
        _meta.add({'type': 'empty_month', 'month': m});
        _rows.add(_newRowEditors());
      }
    }
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/scheme-of-work/create/${widget.classSubjectId}',
      );
      if (!mounted) return;
      if (res['success'] == false) {
        final existingId = asInt(
          res['scheme_of_workID'] ?? asMap(res['data'])['scheme_of_workID'],
        );
        if (s(res['error_code']) == 'scheme_exists' && existingId != null) {
          showAppToast(
            context,
            s(res['message']).isEmpty
                ? context.read<LocaleProvider>().t(
                    'Scheme tayari ipo',
                    'Scheme already exists',
                  )
                : s(res['message']),
            animate: false,
          );
          context.pushReplacement(
            '/teacher/scheme/manage',
            extra: {'schemeId': existingId},
          );
          return;
        }
        throw FormError(s(res['message']));
      }
      final data = asMap(res['data'] ?? res);
      setState(() {
        _apply(data);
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

  Future<void> _submit() async {
    final l = context.read<LocaleProvider>();
    if (!await confirmAction(
      context,
      sw: 'Wasilisha mpango wa kazi?',
      en: 'Submit this scheme of work?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final items = <Map<String, dynamic>>[];
      final orderPerMonth = <String, int>{};
      for (var i = 0; i < _meta.length; i++) {
        final meta = _meta[i];
        if (s(meta['type']) == 'holiday') continue;
        final eds = _rows[i];
        if (!_rowHasContent(eds)) continue;
        final month = s(meta['month']);
        if (month.isEmpty) continue;
        final order = (orderPerMonth[month] ?? 0) + 1;
        orderPerMonth[month] = order;
        final periodsText = eds['number_of_periods']!.text.trim();
        items.add({
          'month': month,
          'row_order': order,
          'main_competence': eds['main_competence']!.text.trim(),
          'specific_competences': eds['specific_competences']!.text.trim(),
          'learning_activities': eds['learning_activities']!.text.trim(),
          'specific_activities': eds['specific_activities']!.text.trim(),
          'week': eds['week']!.text.trim(),
          'number_of_periods': int.tryParse(periodsText) ?? periodsText,
          'teaching_methods': eds['teaching_methods']!.text.trim(),
          'teaching_resources': eds['teaching_resources']!.text.trim(),
          'assessment_tools': eds['assessment_tools']!.text.trim(),
          'references': eds['references']!.text.trim(),
        });
      }
      final year = asInt(_data?['year']) ?? widget.year ?? DateTime.now().year;
      final res = await context.read<TeacherApi>().send('/scheme-of-work', {
        'class_subjectID': widget.classSubjectId,
        'year': year,
        'learning_objectives': [
          for (final c in _objectives)
            if (c.text.trim().isNotEmpty) c.text.trim(),
        ],
        'items': items,
      });
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Scheme imeundwa', 'Scheme created')),
      );
      final sid = asInt(
        pickId(asMap(res['data'] ?? res), [
          'scheme_of_workID',
          'scheme_id',
          'schemeOfWorkID',
          'scheme_of_work_id',
          'id',
        ]),
      );
      if (sid != null) {
        context.pushReplacement(
          '/teacher/scheme/manage',
          extra: {'schemeId': sid},
        );
      } else {
        context.pop(true);
      }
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
    final d = _data ?? const <String, dynamic>{};
    final subject = s(d['subject']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          _schemeHeroCard(
            icon: Icons.add_box_rounded,
            title: subject.isEmpty
                ? (s(d['title']).isEmpty
                      ? l.t('Unda scheme', 'Create scheme')
                      : s(d['title']))
                : subject,
            subtitle: [
              s(d['class']),
              '${d['year'] ?? widget.year ?? ''}',
            ].where((e) => e.isNotEmpty).join(' · '),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s(d['learning_objectives_title']).isEmpty
                        ? l.t('Malengo ya kujifunza', 'Learning Objectives')
                        : s(d['learning_objectives_title']),
                    style: _tBold(context),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _objectives.add(_c('')));
                    showAppToast(
                      context,
                      l.t('Lengo limeongezwa', 'Objective added'),
                    );
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l.t('Ongeza lengo', 'Add objective')),
                ),
              ],
            ),
          ),
          for (var i = 0; i < _objectives.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l.t('Lengo', 'Objective')} ${i + 1}',
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _objectives[i],
                          minLines: 2,
                          maxLines: 4,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          cursorColor: AppColors.primary,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: context.palette.card,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFE0E0E5),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFE0E0E5),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.primary,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_objectives.length > 1)
                        IconButton(
                          onPressed: () {
                            setState(() {
                              _objectives.removeAt(i).dispose();
                            });
                            showAppToast(
                              context,
                              l.t('Lengo limeondolewa', 'Objective removed'),
                            );
                          },
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          _sectionTitle(context, l.t('Safu za scheme', 'Scheme rows')),
          for (var i = 0; i < _meta.length; i++)
            if (s(_meta[i]['type']) == 'holiday')
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF7EE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFB7E4C7)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_rounded,
                      size: 18,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s(_meta[i]['label']), style: _tBody(context)),
                    ),
                  ],
                ),
              )
            else
              _ManageRowCard(
                month: s(_meta[i]['month']),
                done: false,
                canDone: false,
                editors: _rows[i],
                onAddRow: () => _addRowAfter(i),
                onRemoveRow:
                    _meta.where((m) => s(m['type']) != 'holiday').length > 1
                    ? () => _removeRowAt(i)
                    : null,
                l: l,
              ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Unda scheme', 'Create scheme'),
      subtitle: subject.isEmpty ? null : subject,
      body: body,
      bottomBar: _data == null
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: context.palette.card,
                  border: Border(
                    top: BorderSide(color: context.palette.border),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.palette.text,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => context.pop(),
                        child: Text(l.t('Rudi', 'Back')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _saving ? null : _submit,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(l.t('Unda', 'Create')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

// ===========================================================================
// Manage
// ===========================================================================

class TeacherSchemeManageScreen extends StatefulWidget {
  final int schemeId;
  const TeacherSchemeManageScreen({super.key, required this.schemeId});

  @override
  State<TeacherSchemeManageScreen> createState() =>
      _TeacherSchemeManageScreenState();
}

class _TeacherSchemeManageScreenState extends State<TeacherSchemeManageScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final List<TextEditingController> _objectives = [];
  final List<Map<String, TextEditingController>> _rows = [];
  final List<Map<String, dynamic>> _meta = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  @override
  void dispose() {
    _disposeEditors();
    super.dispose();
  }

  void _disposeEditors() {
    for (final c in _objectives) {
      c.dispose();
    }
    for (final r in _rows) {
      for (final c in r.values) {
        c.dispose();
      }
    }
    _objectives.clear();
    _rows.clear();
    _meta.clear();
  }

  TextEditingController _c(String v) => TextEditingController(text: v);

  Map<String, TextEditingController> _newRowEditors([
    Map<String, dynamic> row = const {},
  ]) => {
    'main_competence': _c(s(row['main_competence'])),
    'specific_competences': _c(s(row['specific_competences'])),
    'learning_activities': _c(s(row['learning_activities'])),
    'specific_activities': _c(s(row['specific_activities'])),
    'week': _c(s(row['week'])),
    'number_of_periods': _c(s(row['number_of_periods'])),
    'teaching_methods': _c(s(row['teaching_methods'])),
    'teaching_resources': _c(s(row['teaching_resources'])),
    'assessment_tools': _c(s(row['assessment_tools'])),
    'references': _c(s(row['references'])),
  };

  bool _rowHasContent(Map<String, TextEditingController> eds) =>
      eds.values.any((c) => c.text.trim().isNotEmpty);

  void _addRowAfter(int index) {
    final month = s(_meta[index]['month']);
    if (month.isEmpty) return;
    setState(() {
      _meta.insert(index + 1, {
        'type': 'empty_month',
        'itemID': null,
        'month': month,
        'is_done': false,
      });
      _rows.insert(index + 1, _newRowEditors());
    });
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Safu imeongezwa', 'Row added'));
  }

  void _removeRowAt(int index) {
    setState(() {
      final removed = _rows.removeAt(index);
      for (final c in removed.values) {
        c.dispose();
      }
      _meta.removeAt(index);
    });
    final l = context.read<LocaleProvider>();
    showAppToast(context, l.t('Safu imeondolewa', 'Row removed'));
  }

  void _apply(Map<String, dynamic> data) {
    _disposeEditors();
    final objs = data['learning_objectives'];
    if (objs is List) {
      for (final o in objs) {
        _objectives.add(
          _c(o is Map ? s(o['text'] ?? o['objective_text']) : s(o)),
        );
      }
    }
    if (_objectives.isEmpty) _objectives.add(_c(''));

    for (final row in asMaps(data['table'])) {
      final type = s(row['type']).isEmpty ? 'item' : s(row['type']);
      if (type == 'holiday') {
        _meta.add({'type': 'holiday', 'label': s(row['label'] ?? row['name'])});
        _rows.add({});
        continue;
      }
      _meta.add({
        'type': type,
        'itemID': asInt(row['itemID']),
        'month': s(row['month']),
        'is_done': row['is_done'] == true,
      });
      _rows.add(_newRowEditors(row));
    }
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final data = await _load(
        context.read<TeacherApi>(),
        '/scheme-of-work/${widget.schemeId}/manage',
      );
      if (!mounted) return;
      setState(() {
        _apply(data);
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

  Future<void> _toggleDone(int index) async {
    final meta = _meta[index];
    final id = asInt(meta['itemID']);
    if (id == null || s(meta['type']) != 'item') return;
    final next = meta['is_done'] != true;
    try {
      final res = await context.read<TeacherApi>().send(
        '/scheme-of-work/${widget.schemeId}/remark',
        {'item_id': id, 'remark': next ? 'done' : ''},
      );
      if (!mounted) return;
      setState(() => meta['is_done'] = next);
      showAppToast(
        context,
        resultMessage(
          res,
          context.read<LocaleProvider>().t('Imehifadhiwa', 'Saved'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    if (!await confirmAction(
      context,
      sw: 'Hifadhi mpango wa kazi?',
      en: 'Save this scheme of work?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final items = <Map<String, dynamic>>[];
      for (var i = 0; i < _meta.length; i++) {
        final meta = _meta[i];
        final type = s(meta['type']);
        if (type == 'holiday') continue;
        final eds = _rows[i];
        final main = eds['main_competence']!.text.trim();
        final month = s(meta['month']);
        if (type == 'empty_month' && !_rowHasContent(eds)) continue;
        if (month.isEmpty) continue;
        final body = <String, dynamic>{
          'month': month,
          'main_competence': main,
          'specific_competences': eds['specific_competences']!.text.trim(),
          'learning_activities': eds['learning_activities']!.text.trim(),
          'specific_activities': eds['specific_activities']!.text.trim(),
          'week': eds['week']!.text.trim(),
          'number_of_periods':
              int.tryParse(eds['number_of_periods']!.text.trim()) ??
              eds['number_of_periods']!.text.trim(),
          'teaching_methods': eds['teaching_methods']!.text.trim(),
          'teaching_resources': eds['teaching_resources']!.text.trim(),
          'assessment_tools': eds['assessment_tools']!.text.trim(),
          'references': eds['references']!.text.trim(),
        };
        final id = asInt(meta['itemID']);
        if (id != null) body['itemID'] = id;
        items.add(body);
      }
      final res = await context.read<TeacherApi>().send(
        '/scheme-of-work/${widget.schemeId}/update',
        {
          'learning_objectives': [
            for (final c in _objectives)
              if (c.text.trim().isNotEmpty) c.text.trim(),
          ],
          'items': items,
        },
      );
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Scheme imesasishwa', 'Scheme updated')),
      );
      await _fetch();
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

  Future<void> _delete() async {
    if (!await confirmAction(
      context,
      sw: 'Futa mpango huu wa kazi?',
      en: 'Delete this scheme of work?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final ok = await confirmDialog(
      context,
      l.t('Futa scheme hii?', 'Delete this scheme?'),
    );
    if (!ok || !mounted) return;
    try {
      final res = await context.read<TeacherApi>().remove(
        '/scheme-of-work/${widget.schemeId}',
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imefutwa', 'Deleted')));
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final d = _data ?? const <String, dynamic>{};
    final subject = s(d['subject']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          _schemeHeroCard(
            icon: Icons.edit_calendar_rounded,
            title: subject.isEmpty
                ? (s(d['title']).isEmpty
                      ? l.t('Simamia scheme', 'Manage scheme')
                      : s(d['title']))
                : subject,
            subtitle: [
              s(d['class']),
              '${d['year'] ?? ''}',
            ].where((e) => e.isNotEmpty).join(' · '),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s(d['learning_objectives_title']).isEmpty
                        ? l.t('Malengo', 'Objectives')
                        : s(d['learning_objectives_title']),
                    style: _tBold(context),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _objectives.add(_c('')));
                    showAppToast(
                      context,
                      l.t('Lengo limeongezwa', 'Objective added'),
                    );
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l.t('Ongeza lengo', 'Add objective')),
                ),
              ],
            ),
          ),
          for (var i = 0; i < _objectives.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l.t('Lengo', 'Objective')} ${i + 1}',
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _objectives[i],
                          minLines: 2,
                          maxLines: 4,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          cursorColor: AppColors.primary,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: context.palette.card,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFE0E0E5),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFE0E0E5),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.primary,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_objectives.length > 1)
                        IconButton(
                          onPressed: () {
                            setState(() {
                              _objectives.removeAt(i).dispose();
                            });
                            showAppToast(
                              context,
                              l.t('Lengo limeondolewa', 'Objective removed'),
                            );
                          },
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          _sectionTitle(context, l.t('Safu za scheme', 'Scheme rows')),
          for (var i = 0; i < _meta.length; i++)
            if (s(_meta[i]['type']) == 'holiday')
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF7EE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFB7E4C7)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_rounded,
                      size: 18,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s(_meta[i]['label']), style: _tBody(context)),
                    ),
                  ],
                ),
              )
            else
              _ManageRowCard(
                month: s(_meta[i]['month']),
                done: _meta[i]['is_done'] == true,
                canDone: asInt(_meta[i]['itemID']) != null,
                editors: _rows[i],
                onToggleDone: () => _toggleDone(i),
                onAddRow: () => _addRowAfter(i),
                onRemoveRow: () => _removeRowAt(i),
                l: l,
              ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Simamia', 'Manage'),
      subtitle: subject.isEmpty ? null : subject,
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
          onSelected: (v) {
            final id = widget.schemeId;
            if (v == 'delete') {
              _delete();
              return;
            }
            downloadAndOpen(
              context,
              v == 'pdf'
                  ? '/scheme-of-work/$id/pdf'
                  : '/scheme-of-work/$id/excel',
              filename: 'Scheme_of_Work_$id',
            );
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'pdf', child: Text('PDF')),
            const PopupMenuItem(value: 'excel', child: Text('Excel')),
            PopupMenuItem(
              value: 'delete',
              child: Text(
                l.t('Futa', 'Delete'),
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          ],
        ),
      ],
      body: body,
      bottomBar: _data == null
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: context.palette.card,
                  border: Border(
                    top: BorderSide(color: context.palette.border),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.palette.text,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => context.pop(),
                        child: Text(l.t('Rudi', 'Back')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(l.t('Hifadhi', 'Save')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ManageRowCard extends StatelessWidget {
  final String month;
  final bool done;
  final bool canDone;
  final Map<String, TextEditingController> editors;
  final VoidCallback? onToggleDone;
  final VoidCallback? onAddRow;
  final VoidCallback? onRemoveRow;
  final LocaleProvider l;

  const _ManageRowCard({
    required this.month,
    required this.done,
    required this.canDone,
    required this.editors,
    this.onToggleDone,
    this.onAddRow,
    this.onRemoveRow,
    required this.l,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: _card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(month, style: _tBold(context))),
              if (onAddRow != null)
                IconButton(
                  tooltip: l.t('Ongeza safu', 'Add row'),
                  onPressed: onAddRow,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
              if (onRemoveRow != null)
                IconButton(
                  tooltip: l.t('Ondoa safu', 'Remove row'),
                  onPressed: onRemoveRow,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
              if (canDone && onToggleDone != null)
                Pressable(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onToggleDone!();
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Icons.check_rounded,
                      size: 22,
                      color: done ? AppColors.success : AppColors.textHint,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          BoardTextField(
            label: l.t('Uwezo mkuu', 'Main competence'),
            controller: editors['main_competence']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Uwezo maalum', 'Specific competences'),
            controller: editors['specific_competences']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Shughuli za kujifunza', 'Learning activities'),
            controller: editors['learning_activities']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Shughuli maalum', 'Specific activities'),
            controller: editors['specific_activities']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: BoardTextField(
                  label: l.t('Wiki', 'Week'),
                  controller: editors['week']!,
                  compact: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BoardTextField(
                  label: l.t('Idadi ya vipindi', 'Number of periods'),
                  controller: editors['number_of_periods']!,
                  keyboardType: TextInputType.number,
                  compact: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Mbinu za kufundisha', 'Teaching and learning methods'),
            controller: editors['teaching_methods']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Rasilimali', 'Teaching and learning resources'),
            controller: editors['teaching_resources']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Zana za tathmini', 'Assessment tools'),
            controller: editors['assessment_tools']!,
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 12),
          BoardTextField(
            label: l.t('Marejeo', 'References'),
            controller: editors['references']!,
            maxLines: 4,
            minLines: 3,
          ),
        ],
      ),
    );
  }
}
