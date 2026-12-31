import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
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

const _purple = Color(0xFF7E57C2);
const _teal = Color(0xFF00897B);
const _orange = Color(0xFFEF6C00);

TextStyle _tBold(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 15,
  fontWeight: FontWeight.w800,
  color: context.palette.text,
);

TextStyle _tLabel(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: context.palette.text,
);

BoxDecoration _card(BuildContext context, {Color? tint, Color? border}) =>
    BoxDecoration(
      color: tint ?? context.palette.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: border ?? context.palette.border,
        width: border == null ? 0.8 : 1.2,
      ),
    );

Widget _tile(IconData icon, Color color) => Container(
  width: 48,
  height: 48,
  decoration: BoxDecoration(
    color: color.withValues(alpha: 0.1),
    borderRadius: BorderRadius.circular(14),
  ),
  child: Icon(icon, color: color, size: 22),
);

Future<Map<String, dynamic>> _unwrap(
  TeacherApi api,
  String path, {
  Map<String, Object?> query = const {},
}) async {
  final res = await api.page(path, query: query);
  if (res['success'] == false) throw FormError(s(res['message']));
  return asMap(res['data'] ?? res);
}

// ===========================================================================
// Shared Staff-style list card + action bottom sheet
// ===========================================================================

class _ActionItem {
  final String id;
  final String label;
  final IconData icon;
  final bool danger;
  const _ActionItem(this.id, this.label, this.icon, {this.danger = false});
}

String _initialOf(String title) {
  final t = title.trim();
  if (t.isEmpty) return '?';
  return t[0].toUpperCase();
}

/// Staff-style action sheet: title + icon/label rows (Delete in red).
Future<String?> _showActionSheet({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<_ActionItem> actions,
}) {
  if (actions.isEmpty) return Future.value(null);
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bottom = MediaQuery.of(ctx).padding.bottom;
      return Container(
        decoration: BoxDecoration(
          color: context.palette.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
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
                  color: context.palette.muted,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Divider(height: 1, color: ctx.palette.border),
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0)
                Divider(height: 1, indent: 56, color: ctx.palette.border),
              ListTile(
                leading: Icon(
                  actions[i].icon,
                  color: actions[i].danger
                      ? AppColors.primary
                      : ctx.palette.text,
                ),
                title: Text(
                  actions[i].label,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: actions[i].danger
                        ? AppColors.primary
                        : ctx.palette.text,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, actions[i].id),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                minVerticalPadding: 16,
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      );
    },
  );
}

/// Staff-style list card: initial tile, title, subtitle, status, ⋮ menu.
class _RowCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? status;
  final bool statusOk;
  final IconData? icon;
  final Color color;
  final VoidCallback? onMenu;
  final VoidCallback? onTap;
  final int index;

  const _RowCard({
    required this.title,
    required this.color,
    this.subtitle,
    this.status,
    this.statusOk = true,
    this.icon,
    this.onMenu,
    this.onTap,
    this.index = 0,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = statusOk ? AppColors.success : AppColors.error;
    return Pressable(
      delay: Duration(milliseconds: 30 * index),
      onTap: onTap ?? onMenu,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        decoration: _card(context),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.palette.chip,
                borderRadius: BorderRadius.circular(12),
              ),
              child: icon != null
                  ? Icon(icon, color: AppColors.primary, size: 22)
                  : Text(
                      _initialOf(title),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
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
                    style: _tBold(context)
                        .copyWith(fontSize: 14, letterSpacing: 0.2),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                  if (status != null && status!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          statusOk
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded,
                          size: 14,
                          color: statusColor,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            status!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (onMenu != null)
              IconButton(
                onPressed: onMenu,
                icon: const Icon(Icons.more_vert_rounded),
                color: context.palette.muted,
              )
            else if (onTap != null)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textHint,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Scheme of work
// ===========================================================================

class TeacherSchemeOfWorkScreen extends StatefulWidget {
  const TeacherSchemeOfWorkScreen({super.key});

  @override
  State<TeacherSchemeOfWorkScreen> createState() =>
      _TeacherSchemeOfWorkScreenState();
}

class _TeacherSchemeOfWorkScreenState extends State<TeacherSchemeOfWorkScreen> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _selected;
  bool _loading = true;
  String? _error;
  int? _year;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final data = await _unwrap(
        context.read<TeacherApi>(),
        '/scheme-of-work',
        query: {'year': _year},
      );
      if (!mounted) return;
      final subjects = asMaps(data['subjects']);
      Map<String, dynamic>? keep;
      final prevCs = asInt(
        _selected?['class_subjectID'] ?? _selected?['class_subject_id'],
      );
      if (prevCs != null) {
        for (final e in subjects) {
          if (asInt(e['class_subjectID'] ?? e['class_subject_id']) == prevCs) {
            keep = e;
            break;
          }
        }
      }
      setState(() {
        _data = data;
        _year = asInt(data['year']) ?? DateTime.now().year;
        _selected = keep;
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

  Future<void> _pickSubject() async {
    final l = context.read<LocaleProvider>();
    final subjects = asMaps(_data?['subjects']);
    if (subjects.isEmpty) return;
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua somo', 'Choose subject'),
      options: [
        for (var i = 0; i < subjects.length; i++)
          AppPickerOption(
            id: '$i',
            label: s(subjects[i]['subject_name']),
            subtitle: s(subjects[i]['class_name']),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() => _selected = subjects[int.parse(picked.id)]);
  }

  Future<void> _pickYear() async {
    final now = DateTime.now().year;
    final years = [for (var y = now + 1; y >= now - 3; y--) y];
    final picked = await pickFromSheet(
      context: context,
      title: context.read<LocaleProvider>().t('Mwaka', 'Year'),
      options: [for (final y in years) AppPickerOption(id: '$y', label: '$y')],
    );
    if (picked == null) return;
    setState(() => _year = int.parse(picked.id));
    _load();
  }

  Future<void> _create(Map<String, dynamic> sub) async {
    final cs = asInt(sub['class_subjectID'] ?? sub['class_subject_id']);
    if (cs == null) return;
    await context.push(
      '/teacher/scheme/create',
      extra: {'classSubjectId': cs, 'year': _year ?? DateTime.now().year},
    );
    if (mounted) await _load();
  }

  Future<void> _reuse(Map<String, dynamic> sub) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final cs = asInt(sub['class_subjectID'] ?? sub['class_subject_id']);
    if (cs == null) return;
    try {
      final data = await _unwrap(api, '/scheme-of-work/existing/$cs');
      final list = asMaps(
        data['schemes'] ?? data['existing'] ?? data['items'] ?? data,
      );
      if (!mounted) return;
      if (list.isEmpty) {
        showAppToast(
          context,
          l.t('Hakuna scheme nyingine', 'No other schemes found'),
          error: true,
        );
        return;
      }
      final picked = await pickFromSheet(
        context: context,
        title: l.t('Tumia scheme iliyopo', 'Use existing scheme'),
        options: [
          for (var i = 0; i < list.length; i++)
            AppPickerOption(
              id: '$i',
              label: [
                s(list[i]['teacher_name']),
                s(list[i]['subject_name']),
                s(list[i]['year']),
              ].where((e) => e.isNotEmpty).join(' · '),
              subtitle: s(list[i]['status']),
            ),
        ],
      );
      if (picked == null || !mounted) return;
      final scheme = list[int.parse(picked.id)];
      final sid = pickId(scheme, [
        'scheme_of_workID',
        'schemeOfWorkID',
        'scheme_of_work_id',
        'id',
      ]);
      if (sid == null) return;
      final res = await api.send('/scheme-of-work/$sid/use', {
        'class_subjectID': cs,
      });
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(res, l.t('Scheme imenakiliwa', 'Scheme copied')),
      );
      final newId = asInt(
        pickId(asMap(res['data'] ?? res), [
          'scheme_of_workID',
          'schemeOfWorkID',
          'scheme_of_work_id',
          'id',
        ]),
      );
      await _load();
      if (!mounted) return;
      if (newId != null) {
        await context.push(
          '/teacher/scheme/manage',
          extra: {'schemeId': newId},
        );
      } else if (_selected != null) {
        await _open(_selected!, manage: true);
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _open(Map<String, dynamic> sub, {bool manage = false}) async {
    final scheme = asMap(sub['scheme']);
    final sid = asInt(
      pickId(scheme, [
        'scheme_of_workID',
        'schemeOfWorkID',
        'scheme_of_work_id',
        'id',
      ]),
    );
    if (sid == null) return;
    await context.push(
      manage ? '/teacher/scheme/manage' : '/teacher/scheme/view',
      extra: {'schemeId': sid},
    );
    if (mounted) _load();
  }

  Future<void> _actions(Map<String, dynamic> sub) async {
    final l = context.read<LocaleProvider>();
    final acts = asMap(sub['actions']);
    final scheme = asMap(sub['scheme']);
    final sid = pickId(scheme, [
      'scheme_of_workID',
      'schemeOfWorkID',
      'scheme_of_work_id',
      'id',
    ]);
    final items = <_ActionItem>[
      if (acts['can_create'] == true)
        _ActionItem('create', l.t('Unda', 'Create'), Icons.add_rounded),
      if (acts['can_view'] == true && sid != null)
        _ActionItem('view', l.t('Fungua', 'Open'), Icons.visibility_rounded),
      if (acts['can_manage'] == true && sid != null)
        _ActionItem('manage', l.t('Simamia', 'Manage'), Icons.edit_rounded),
      if (acts['can_use_existing'] == true)
        _ActionItem(
          'reuse',
          l.t('Tumia iliyopo', 'Use existing'),
          Icons.copy_rounded,
        ),
      if (sid != null) ...[
        _ActionItem('pdf', 'PDF', Icons.picture_as_pdf_rounded),
        _ActionItem('excel', 'Excel', Icons.table_chart_rounded),
        if (acts['can_manage'] == true)
          _ActionItem(
            'delete',
            l.t('Futa', 'Delete'),
            Icons.delete_outline_rounded,
            danger: true,
          ),
      ],
    ];
    if (items.isEmpty) return;
    final picked = await _showActionSheet(
      context: context,
      title: s(sub['subject_name']),
      subtitle: s(sub['class_name']),
      actions: items,
    );
    if (picked == null || !mounted) return;
    switch (picked) {
      case 'create':
        await _create(sub);
      case 'view':
        await _open(sub);
      case 'manage':
        await _open(sub, manage: true);
      case 'reuse':
        await _reuse(sub);
      case 'pdf':
        downloadAndOpen(
          context,
          '/scheme-of-work/$sid/pdf',
          filename: 'Scheme_of_Work_$sid',
        );
      case 'excel':
        downloadAndOpen(
          context,
          '/scheme-of-work/$sid/excel',
          filename: 'Scheme_of_Work_$sid',
        );
      case 'delete':
        final ok = await confirmDialog(
          context,
          l.t('Futa scheme hii?', 'Delete this scheme?'),
        );
        if (!ok || !mounted) return;
        try {
          final res = await context.read<TeacherApi>().remove(
            '/scheme-of-work/$sid',
          );
          if (!mounted) return;
          showAppToast(context, resultMessage(res, l.t('Imefutwa', 'Deleted')));
          _load();
        } catch (e) {
          if (!mounted) return;
          showAppToast(
            context,
            e is FormError ? e.message : friendlyError(e),
            error: true,
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final subjects = asMaps(_data?['subjects']);
    final sub = _selected;
    final has = sub?['has_scheme'] == true;
    final scheme = asMap(sub?['scheme']);
    final acts = asMap(sub?['actions']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (subjects.isEmpty) {
      body = AppEmptyState(
        title: l.t('Hakuna masomo', 'No subjects yet'),
        imageHeight: 180,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Pressable(
              onTap: _pickSubject,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: _card(context),
                child: Row(
                  children: [
                    _tile(Icons.menu_book_rounded, AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sub == null
                                ? l.t('Chagua somo', 'Choose subject')
                                : s(sub['subject_name']),
                            style: _tBold(context),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sub == null
                                ? l.t(
                                    'Gusa kuchagua somo lako',
                                    'Tap to pick your subject',
                                  )
                                : s(sub['class_name']),
                            style: _tLabel(context),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.expand_more_rounded,
                      color: context.palette.muted,
                    ),
                  ],
                ),
              ),
            ),
            if (sub != null) ...[
              const SizedBox(height: 14),
              _RowCard(
                color: AppColors.primary,
                title: s(sub['subject_name']),
                subtitle: '${s(sub['class_name'])} · $_year',
                status: has
                    ? (s(scheme['status']).isEmpty
                          ? l.t('Active', 'Active')
                          : s(scheme['status']))
                    : l.t('Bado haijaundwa', 'Not created'),
                statusOk: has,
                onMenu: () => _actions(sub),
              ),
              if (acts['can_create'] == true ||
                  acts['can_use_existing'] == true) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (acts['can_create'] == true)
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => _create(sub),
                          child: Text(l.t('Unda', 'Create')),
                        ),
                      ),
                    if (acts['can_create'] == true &&
                        acts['can_use_existing'] == true)
                      const SizedBox(width: 10),
                    if (acts['can_use_existing'] == true)
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.palette.text,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => _reuse(sub),
                          child: Text(l.t('Tumia iliyopo', 'Use existing')),
                        ),
                      ),
                  ],
                ),
              ],
              if (acts['can_view'] == true || acts['can_manage'] == true) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (acts['can_view'] == true)
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.palette.text,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => _open(sub),
                          icon: const Icon(Icons.visibility_rounded, size: 18),
                          label: Text(l.t('Fungua', 'View')),
                        ),
                      ),
                    if (acts['can_view'] == true && acts['can_manage'] == true)
                      const SizedBox(width: 10),
                    if (acts['can_manage'] == true)
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => _open(sub, manage: true),
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: Text(l.t('Simamia', 'Manage')),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: 'Scheme of work',
      subtitle: _year == null ? null : '$_year',
      actions: [
        IconButton(
          tooltip: l.t('Mwaka', 'Year'),
          icon: const Icon(Icons.date_range_rounded, color: Colors.white),
          onPressed: _pickYear,
        ),
      ],
      body: body,
    );
  }
}

// ===========================================================================
// Calendar
// ===========================================================================

class TeacherCalendarScreen extends StatefulWidget {
  const TeacherCalendarScreen({super.key});

  @override
  State<TeacherCalendarScreen> createState() => _TeacherCalendarScreenState();
}

class _TeacherCalendarScreenState extends State<TeacherCalendarScreen> {
  Map<String, dynamic>? _yearData;
  Map<String, dynamic>? _monthData;
  bool _loading = true;
  String? _error;
  late int _year = DateTime.now().year;
  late int _month = DateTime.now().month;
  bool _canManage = false;

  static const _monthsEn = [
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
  static const _monthsSw = [
    'Januari',
    'Februari',
    'Machi',
    'Aprili',
    'Mei',
    'Juni',
    'Julai',
    'Agosti',
    'Septemba',
    'Oktoba',
    'Novemba',
    'Desemba',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = context.read<TeacherApi>();
      final year = await _unwrap(api, '/calendar', query: {'year': _year});
      final month = await _unwrap(
        api,
        '/calendar/data',
        query: {'year': _year, 'month': _month},
      );
      if (!mounted) return;
      setState(() {
        _yearData = year;
        _monthData = month;
        _canManage = year['can_manage'] == true || month['can_manage'] == true;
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

  Future<void> _pickMonth(LocaleProvider l) async {
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Mwezi', 'Month'),
      options: [
        for (var i = 1; i <= 12; i++)
          AppPickerOption(
            id: '$i',
            label: l.isSwahili ? _monthsSw[i - 1] : _monthsEn[i - 1],
          ),
      ],
    );
    if (picked == null) return;
    setState(() => _month = int.parse(picked.id));
    _load();
  }

  Future<void> _pickYear(LocaleProvider l) async {
    final now = DateTime.now().year;
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Mwaka', 'Year'),
      options: [
        for (var y = now + 1; y >= now - 3; y--)
          AppPickerOption(id: '$y', label: '$y'),
      ],
    );
    if (picked == null) return;
    setState(() => _year = int.parse(picked.id));
    _load();
  }

  /// Prefer month slice when loaded; do not fall back to year-wide lists.
  List<Map<String, dynamic>> _items(String key, [String? alt]) {
    final m = _monthData;
    if (m != null) {
      return asMaps(m[key] ?? (alt == null ? null : m[alt]));
    }
    final y = _yearData ?? {};
    return asMaps(y[key] ?? (alt == null ? null : y[alt]));
  }

  List<AppPickerOption> get _yesNo => [
    AppPickerOption(id: 'true', label: 'Yes'),
    AppPickerOption(id: 'false', label: 'No'),
  ];

  List<AppPickerOption> get _holidayTypes => const [
    AppPickerOption(id: 'Public Holiday', label: 'Public Holiday'),
    AppPickerOption(id: 'School Holiday', label: 'School Holiday'),
    AppPickerOption(id: 'Other', label: 'Other'),
  ];

  List<AppPickerOption> get _eventTypes => const [
    AppPickerOption(id: 'School Event', label: 'School Event'),
    AppPickerOption(id: 'Other', label: 'Other'),
  ];

  Future<String?> _actionSheet({
    required String title,
    required List<({String id, String label, IconData icon, Color? color})>
    actions,
  }) {
    final palette = context.palette;
    return showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).padding.bottom;
        return Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 16 + bottom),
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
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
                  child: Text(
                    title,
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
                ),
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: i == 0
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  actions[i].color ?? AppColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx, actions[i].id),
                            icon: Icon(actions[i].icon, size: 18),
                            label: Text(
                              actions[i].label,
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        : OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: actions[i].color ?? palette.text,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(
                                color: actions[i].color ?? palette.border,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx, actions[i].id),
                            icon: Icon(actions[i].icon, size: 18),
                            label: Text(
                              actions[i].label,
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _chooseCreate() async {
    final l = context.read<LocaleProvider>();
    final act = await _actionSheet(
      title: l.t('Ongeza', 'Add'),
      actions: [
        (
          id: 'holiday',
          label: l.t('Likizo', 'Holiday'),
          icon: Icons.beach_access_rounded,
          color: _orange,
        ),
        (
          id: 'event',
          label: l.t('Tukio', 'Event'),
          icon: Icons.event_rounded,
          color: _teal,
        ),
      ],
    );
    if (act == 'holiday') {
      await _editHoliday();
    } else if (act == 'event') {
      await _editEvent();
    }
  }

  Future<void> _editHoliday([Map<String, dynamic>? item]) async {
    final l = context.read<LocaleProvider>();
    final editing = item != null;
    final id = pickId(item ?? {}, ['holidayID', 'holiday_id', 'id']);
    final msg = await showSpecForm(
      context,
      title: editing
          ? l.t('Hariri likizo', 'Edit holiday')
          : l.t('Ongeza likizo', 'Add holiday'),
      submit: editing ? l.t('Hifadhi', 'Save') : l.t('Unda', 'Create'),
      fields: [
        FSpec(
          'holiday_name',
          l.t('Jina', 'Name'),
          initial: s(item?['holiday_name'] ?? item?['name'] ?? item?['title']),
        ),
        FSpec(
          'start_date',
          l.t('Kuanzia', 'Start date'),
          type: FType.date,
          initial: _calDate(item?['start_date'] ?? item?['date']),
        ),
        FSpec(
          'end_date',
          l.t('Mwisho', 'End date'),
          type: FType.date,
          initial: _calDate(
            item?['end_date'] ?? item?['start_date'] ?? item?['date'],
          ),
        ),
        FSpec(
          'type',
          l.t('Aina', 'Type'),
          type: FType.choice,
          options: _holidayTypes,
          initial: s(item?['type']).isEmpty
              ? 'School Holiday'
              : s(item?['type']),
        ),
        FSpec(
          'description',
          l.t('Maelezo', 'Description'),
          type: FType.multiline,
          required: false,
          initial: s(item?['description']),
        ),
        FSpec(
          'has_working_days',
          l.t('Siku za kazi', 'Has working days'),
          type: FType.choice,
          options: _yesNo,
          initial: item?['has_working_days'] == true ? 'true' : 'false',
        ),
        FSpec(
          'working_days_count',
          l.t('Idadi ya siku za kazi', 'Working days count'),
          type: FType.number,
          required: false,
          initial: '${item?['working_days_count'] ?? 0}',
        ),
      ],
      onSubmit: (v, _) async {
        final body = <String, dynamic>{
          'holiday_name': v['holiday_name'],
          'start_date': v['start_date'],
          'end_date': v['end_date'],
          'type': v['type'],
          if ((v['description'] ?? '').isNotEmpty)
            'description': v['description'],
          'has_working_days': v['has_working_days'] == 'true',
          'working_days_count':
              int.tryParse(v['working_days_count'] ?? '0') ?? 0,
        };
        final api = context.read<TeacherApi>();
        final res = editing && id != null
            ? await api.update('/calendar/holidays/$id', body)
            : await api.send('/calendar/holidays', body);
        return resultMessage(
          res,
          editing ? l.t('Imesasishwa', 'Updated') : l.t('Imeundwa', 'Created'),
        );
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _editEvent([Map<String, dynamic>? item]) async {
    final l = context.read<LocaleProvider>();
    final editing = item != null;
    final id = pickId(item ?? {}, ['eventID', 'event_id', 'id']);
    final msg = await showSpecForm(
      context,
      title: editing
          ? l.t('Hariri tukio', 'Edit event')
          : l.t('Ongeza tukio', 'Add event'),
      submit: editing ? l.t('Hifadhi', 'Save') : l.t('Unda', 'Create'),
      fields: [
        FSpec(
          'event_name',
          l.t('Jina', 'Name'),
          initial: s(item?['event_name'] ?? item?['name'] ?? item?['title']),
        ),
        FSpec(
          'event_date',
          l.t('Tarehe', 'Date'),
          type: FType.date,
          initial: _calDate(
            item?['event_date'] ?? item?['date'] ?? item?['start_date'],
          ),
        ),
        FSpec(
          'start_time',
          l.t('Kuanzia', 'Start time'),
          type: FType.time,
          initial: _fmtClock(item?['start_time']),
        ),
        FSpec(
          'end_time',
          l.t('Mwisho', 'End time'),
          type: FType.time,
          initial: _fmtClock(item?['end_time']),
        ),
        FSpec(
          'type',
          l.t('Aina', 'Type'),
          type: FType.choice,
          options: _eventTypes,
          initial: s(item?['type']).isEmpty ? 'School Event' : s(item?['type']),
        ),
        FSpec(
          'description',
          l.t('Maelezo', 'Description'),
          type: FType.multiline,
          required: false,
          initial: s(item?['description']),
        ),
        FSpec(
          'is_non_working_day',
          l.t('Sio siku ya kazi', 'Non-working day'),
          type: FType.choice,
          options: _yesNo,
          initial: item?['is_non_working_day'] == true ? 'true' : 'false',
        ),
      ],
      onSubmit: (v, _) async {
        final body = <String, dynamic>{
          'event_name': v['event_name'],
          'event_date': v['event_date'],
          'start_time': v['start_time'],
          'end_time': v['end_time'],
          'type': v['type'],
          if ((v['description'] ?? '').isNotEmpty)
            'description': v['description'],
          'is_non_working_day': v['is_non_working_day'] == 'true',
        };
        final api = context.read<TeacherApi>();
        final res = editing && id != null
            ? await api.update('/calendar/events/$id', body)
            : await api.send('/calendar/events', body);
        return resultMessage(
          res,
          editing ? l.t('Imesasishwa', 'Updated') : l.t('Imeundwa', 'Created'),
        );
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _load();
    }
  }

  Future<void> _deleteHoliday(Map<String, dynamic> item) async {
    if (!await confirmAction(
      context,
      sw: 'Futa sikukuu hii?',
      en: 'Delete this holiday?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final id = pickId(item, ['holidayID', 'holiday_id', 'id']);
    if (id == null) return;
    final ok = await confirmDialog(
      context,
      l.t('Futa likizo hii?', 'Delete this holiday?'),
    );
    if (!ok || !mounted) return;
    try {
      final res = await context.read<TeacherApi>().remove(
        '/calendar/holidays/$id',
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imefutwa', 'Deleted')));
      _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _deleteEvent(Map<String, dynamic> item) async {
    if (!await confirmAction(
      context,
      sw: 'Futa tukio hili?',
      en: 'Delete this event?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final id = pickId(item, ['eventID', 'event_id', 'id']);
    if (id == null) return;
    final ok = await confirmDialog(
      context,
      l.t('Futa tukio hili?', 'Delete this event?'),
    );
    if (!ok || !mounted) return;
    try {
      final res = await context.read<TeacherApi>().remove(
        '/calendar/events/$id',
      );
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imefutwa', 'Deleted')));
      _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _openHoliday(Map<String, dynamic> item) async {
    final l = context.read<LocaleProvider>();
    final title = s(item['holiday_name'] ?? item['name'] ?? item['title']);
    if (!_canManage) {
      await showItemDetail(
        context,
        title: title,
        item: item,
        style: const SectionStyle(
          icon: Icons.beach_access_rounded,
          color: _orange,
        ),
      );
      return;
    }
    final act = await _actionSheet(
      title: title.isEmpty ? l.t('Likizo', 'Holiday') : title,
      actions: [
        (
          id: 'edit',
          label: l.t('Hariri', 'Edit'),
          icon: Icons.edit_rounded,
          color: AppColors.primary,
        ),
        (
          id: 'open',
          label: l.t('Fungua', 'Open'),
          icon: Icons.visibility_rounded,
          color: null,
        ),
        (
          id: 'delete',
          label: l.t('Futa', 'Delete'),
          icon: Icons.delete_outline_rounded,
          color: AppColors.error,
        ),
      ],
    );
    if (act == null || !mounted) return;
    if (act == 'edit') {
      await _editHoliday(item);
    } else if (act == 'delete') {
      await _deleteHoliday(item);
    } else if (act == 'open') {
      await showItemDetail(
        context,
        title: title,
        item: item,
        style: const SectionStyle(
          icon: Icons.beach_access_rounded,
          color: _orange,
        ),
      );
    }
  }

  Future<void> _openEvent(Map<String, dynamic> item) async {
    final l = context.read<LocaleProvider>();
    final title = s(item['event_name'] ?? item['name'] ?? item['title']);
    if (!_canManage) {
      await showItemDetail(
        context,
        title: title,
        item: item,
        style: const SectionStyle(icon: Icons.event_rounded, color: _teal),
      );
      return;
    }
    final act = await _actionSheet(
      title: title.isEmpty ? l.t('Tukio', 'Event') : title,
      actions: [
        (
          id: 'edit',
          label: l.t('Hariri', 'Edit'),
          icon: Icons.edit_rounded,
          color: AppColors.primary,
        ),
        (
          id: 'open',
          label: l.t('Fungua', 'Open'),
          icon: Icons.visibility_rounded,
          color: null,
        ),
        (
          id: 'delete',
          label: l.t('Futa', 'Delete'),
          icon: Icons.delete_outline_rounded,
          color: AppColors.error,
        ),
      ],
    );
    if (act == null || !mounted) return;
    if (act == 'edit') {
      await _editEvent(item);
    } else if (act == 'delete') {
      await _deleteEvent(item);
    } else if (act == 'open') {
      await showItemDetail(
        context,
        title: title,
        item: item,
        style: const SectionStyle(icon: Icons.event_rounded, color: _teal),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final monthName = l.isSwahili
        ? _monthsSw[_month - 1]
        : _monthsEn[_month - 1];
    final holidays = _items('holidays', 'auto_holidays')
      ..sort(
        (a, b) =>
            _calDate(a['date'] ?? a['start_date'])
                .compareTo(_calDate(b['date'] ?? b['start_date'])),
      );
    final events = _items('events', 'school_events')
      ..sort((a, b) {
        final da = _calDate(a['date'] ?? a['start_date'] ?? a['event_date']);
        final db = _calDate(b['date'] ?? b['start_date'] ?? b['event_date']);
        final c = da.compareTo(db);
        if (c != 0) return c;
        return s(a['start_time'] ?? a['time'])
            .compareTo(s(b['start_time'] ?? b['time']));
      });
    final monthly = asMap(_yearData?['monthly_stats']);
    final monthStats = asMap(monthly['$_month']);
    final stats = monthStats.isNotEmpty
        ? monthStats
        : asMap(_yearData?['stats'] ?? _monthData?['stats']);

    Widget body;
    if (_loading && _yearData == null) {
      body = const SkeletonList();
    } else if (_yearData == null && _error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
              decoration: _card(context),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _month--;
                        if (_month < 1) {
                          _month = 12;
                          _year--;
                        }
                      });
                      _load();
                    },
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _pickMonth(l),
                      child: Column(
                        children: [
                          Text(
                            monthName,
                            style: _tBold(context).copyWith(fontSize: 18),
                          ),
                          const SizedBox(height: 2),
                          GestureDetector(
                            onTap: () => _pickYear(l),
                            child: Text('$_year', style: _tLabel(context)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _month++;
                        if (_month > 12) {
                          _month = 1;
                          _year++;
                        }
                      });
                      _load();
                    },
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: _card(
                      context,
                      tint: _orange.withValues(alpha: 0.08),
                      border: _orange.withValues(alpha: 0.35),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.t('Likizo', 'Holidays'),
                          style: _tLabel(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${stats['holidays_count'] ?? stats['holidays'] ?? holidays.length}',
                          style: _tBold(context).copyWith(fontSize: 20),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: _card(
                      context,
                      tint: _teal.withValues(alpha: 0.08),
                      border: _teal.withValues(alpha: 0.35),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.t('Matukio', 'Events'), style: _tLabel(context)),
                        const SizedBox(height: 4),
                        Text(
                          '${stats['events_count'] ?? stats['events'] ?? events.length}',
                          style: _tBold(context).copyWith(fontSize: 20),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(l.t('Likizo', 'Holidays'), style: _tBold(context)),
            const SizedBox(height: 8),
            if (holidays.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l.t('Hakuna likizo mwezi huu', 'No holidays this month'),
                  style: _tLabel(context),
                ),
              )
            else
              for (var i = 0; i < holidays.length; i++)
                _HolidayCard(
                  item: holidays[i],
                  index: i,
                  l: l,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _openHoliday(holidays[i]);
                  },
                ),
            const SizedBox(height: 16),
            Text(l.t('Matukio', 'Events'), style: _tBold(context)),
            const SizedBox(height: 8),
            if (events.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l.t('Hakuna matukio mwezi huu', 'No events this month'),
                  style: _tLabel(context),
                ),
              )
            else
              for (var i = 0; i < events.length; i++)
                _EventCard(
                  item: events[i],
                  index: i,
                  l: l,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _openEvent(events[i]);
                  },
                ),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: s(_yearData?['title']).isEmpty
          ? l.t('Kalenda', 'Calendar')
          : s(_yearData?['title']),
      subtitle: '$monthName $_year',
      actions: [
        IconButton(
          icon: const Icon(Icons.calendar_month_rounded, color: Colors.white),
          onPressed: () => _pickMonth(l),
        ),
        IconButton(
          icon: const Icon(Icons.date_range_rounded, color: Colors.white),
          onPressed: () => _pickYear(l),
        ),
      ],
      floatingActionButton: _canManage
          ? FloatingActionButton(
              onPressed: _chooseCreate,
              backgroundColor: AppColors.primary,
              child: const Icon(Icons.add_rounded, color: Colors.white),
            )
          : null,
      body: body,
    );
  }
}

String _calDate(dynamic v) {
  final t = s(v);
  if (t.length >= 10) return t.substring(0, 10);
  return t;
}

String _fmtClock(dynamic v) {
  final raw = s(v);
  if (raw.isEmpty) return '';
  final dt = DateTime.tryParse(raw)?.toLocal();
  if (dt != null) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}';
  }
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw);
  if (m != null) {
    return '${m.group(1)!.padLeft(2, '0')}:${m.group(2)}';
  }
  return raw.length > 16 ? raw.substring(0, 16) : raw;
}

String _dayNum(String ymd) {
  final d = DateTime.tryParse(ymd);
  return d == null ? '--' : '${d.day}';
}

String _monthShort(LocaleProvider l, String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return '';
  const en = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  const sw = [
    'Jan',
    'Feb',
    'Mac',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return (l.isSwahili ? sw : en)[d.month - 1];
}

class _HolidayCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final int index;
  final LocaleProvider l;
  final VoidCallback? onTap;
  const _HolidayCard({
    required this.item,
    required this.index,
    required this.l,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final start = _calDate(item['date'] ?? item['start_date']);
    final end = _calDate(item['end_date']);
    final title = s(item['title'] ?? item['name'] ?? item['holiday_name']);
    final type = s(item['type']);
    final range = end.isNotEmpty && end != start ? '$start – $end' : start;
    return Pressable(
      delay: Duration(milliseconds: 25 * index),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: _card(
          context,
          tint: _orange.withValues(alpha: 0.06),
          border: _orange.withValues(alpha: 0.3),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: _orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    _dayNum(start),
                    style: _tBold(context)
                        .copyWith(fontSize: 18, color: _orange),
                  ),
                  Text(
                    _monthShort(l, start),
                    style: _tLabel(context)
                        .copyWith(fontSize: 11, color: _orange),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _tBold(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      range,
                      if (type.isNotEmpty) type,
                    ].where((e) => e.isNotEmpty).join(' · '),
                    style: _tLabel(context),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right_rounded, color: context.palette.muted),
          ],
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final int index;
  final LocaleProvider l;
  final VoidCallback? onTap;
  const _EventCard({
    required this.item,
    required this.index,
    required this.l,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final date = _calDate(
      item['date'] ?? item['start_date'] ?? item['event_date'],
    );
    final title = s(item['title'] ?? item['name'] ?? item['event_name']);
    final venue = s(item['venue'] ?? item['location'] ?? item['place']);
    final type = s(item['type']);
    final start = _fmtClock(
      item['start_time'] ?? item['time'] ?? item['start_date'],
    );
    final end = _fmtClock(item['end_time'] ?? item['end_date']);
    final time = [start, end].where((e) => e.isNotEmpty).toSet().join(' – ');
    final desc = s(item['description'] ?? item['details']);
    return Pressable(
      delay: Duration(milliseconds: 25 * index),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: _card(context),
        child: Row(
          children: [
            Container(
              width: 56,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: _teal.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    _dayNum(date),
                    style: _tBold(context).copyWith(fontSize: 20, color: _teal),
                  ),
                  Text(
                    _monthShort(l, date),
                    style: _tLabel(context)
                        .copyWith(color: _teal, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _tBold(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (time.isNotEmpty || type.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: AppColors.textHint,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            [
                              if (time.isNotEmpty) time,
                              if (type.isNotEmpty) type,
                            ].join(' · '),
                            style: _tLabel(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (venue.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: AppColors.textHint,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            venue,
                            style: _tLabel(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      style: _tLabel(context),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right_rounded, color: context.palette.muted),
          ],
        ),
      ),
    );
  }
}

// Department logbooks (HOD)
// ===========================================================================

class TeacherDepartmentLogbookScreen extends StatefulWidget {
  const TeacherDepartmentLogbookScreen({super.key});

  @override
  State<TeacherDepartmentLogbookScreen> createState() =>
      _TeacherDepartmentLogbookScreenState();
}

class _TeacherDepartmentLogbookScreenState
    extends State<TeacherDepartmentLogbookScreen> {
  Map<String, dynamic>? _boot;
  List<Map<String, dynamic>> _entries = [];
  bool _loading = true;
  bool _loadingEntries = false;
  String? _error;
  int? _subjectId;
  int? _subclassId;
  String? _subjectLabel;
  String? _classLabel;
  String? _streamLabel;
  int? _classSubjectId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBoot());
  }

  Future<void> _loadBoot() async {
    setState(() => _loading = true);
    try {
      final data = await _unwrap(
        context.read<TeacherApi>(),
        '/department-logbook',
      );
      if (!mounted) return;
      setState(() {
        _boot = data;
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

  List<Map<String, dynamic>> _list(String a, [String? b]) {
    final d = _boot ?? {};
    final x = asMaps(d[a]);
    if (x.isNotEmpty) return x;
    if (b != null) return asMaps(d[b]);
    return const [];
  }

  Future<void> _pickSubject() async {
    final l = context.read<LocaleProvider>();
    final subjects = _list('subjects', 'department_subjects');
    if (subjects.isEmpty) {
      showAppToast(context, l.t('Hakuna masomo', 'No subjects'), error: true);
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua somo', 'Choose subject'),
      options: [
        for (var i = 0; i < subjects.length; i++)
          AppPickerOption(
            id: '$i',
            label: s(subjects[i]['subject_name'] ?? subjects[i]['name']),
          ),
      ],
    );
    if (picked == null) return;
    final sub = subjects[int.parse(picked.id)];
    setState(() {
      _subjectId = asInt(sub['subjectID'] ?? sub['subject_id'] ?? sub['id']);
      _subjectLabel = s(sub['subject_name'] ?? sub['name']);
      _subclassId = null;
      _streamLabel = null;
      _entries = [];
      _classSubjectId = null;
    });
  }

  Future<void> _pickClass() async {
    final l = context.read<LocaleProvider>();
    final classes = _list('classes', 'class_list');
    if (classes.isEmpty) {
      showAppToast(context, l.t('Hakuna madarasa', 'No classes'), error: true);
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua darasa', 'Choose class'),
      options: [
        for (var i = 0; i < classes.length; i++)
          AppPickerOption(
            id: '$i',
            label: s(classes[i]['class_name'] ?? classes[i]['name']),
          ),
      ],
    );
    if (picked == null) return;
    final klass = classes[int.parse(picked.id)];
    final classId = asInt(klass['classID'] ?? klass['class_id'] ?? klass['id']);
    setState(() {
      _classLabel = s(klass['class_name'] ?? klass['name']);
      _subclassId = null;
      _streamLabel = null;
      _entries = [];
      _classSubjectId = null;
    });
    if (classId != null) await _pickStream(classId);
  }

  Future<void> _pickStream(int classId) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    try {
      final data = await _unwrap(
        api,
        '/department-logbook/subclasses/$classId',
      );
      final streams = asMaps(
        data['subclasses'] ?? data['streams'] ?? data['items'] ?? data,
      );
      if (!mounted) return;
      if (streams.isEmpty) {
        showAppToast(
          context,
          l.t('Hakuna mitiririko', 'No streams'),
          error: true,
        );
        return;
      }
      final picked = await pickFromSheet(
        context: context,
        title: l.t('Chagua stream', 'Choose stream'),
        options: [
          for (var i = 0; i < streams.length; i++)
            AppPickerOption(
              id: '$i',
              label: s(
                streams[i]['subclass_name'] ??
                    streams[i]['stream_name'] ??
                    streams[i]['name'],
              ),
            ),
        ],
      );
      if (picked == null || !mounted) return;
      final stream = streams[int.parse(picked.id)];
      setState(() {
        _subclassId = asInt(
          stream['subclassID'] ?? stream['subclass_id'] ?? stream['id'],
        );
        _streamLabel = s(
          stream['subclass_name'] ?? stream['stream_name'] ?? stream['name'],
        );
      });
      await _loadEntries();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _loadEntries() async {
    if (_subjectId == null || _subclassId == null) return;
    setState(() => _loadingEntries = true);
    try {
      final data = await _unwrap(
        context.read<TeacherApi>(),
        '/department-logbook/data',
        query: {'subjectID': _subjectId, 'subclassID': _subclassId},
      );
      if (!mounted) return;
      setState(() {
        _entries = asMaps(
          data['entries'] ?? data['logbooks'] ?? data['items'] ?? data,
        );
        _classSubjectId = asInt(
          data['class_subjectID'] ??
              data['classSubjectID'] ??
              data['class_subject_id'],
        );
        _loadingEntries = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingEntries = false);
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _sign(Map<String, dynamic> entry) async {
    if (!await confirmAction(
      context,
      sw: 'Saini kumbukumbu hii?',
      en: 'Sign this entry?',
    )) {
      return;
    }
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final id = pickId(entry, ['logbookID', 'logbook_id', 'id']);
    if (id == null) return;
    final msg = await showSpecForm(
      context,
      title: l.t('Maoni ya HOD', 'HOD comment'),
      submit: l.t('Saini', 'Sign'),
      fields: [
        FSpec(
          'hod_comment',
          l.t('Maoni', 'Comment'),
          type: FType.multiline,
          minLength: 2,
          initial: s(entry['hod_comment']),
        ),
      ],
      onSubmit: (v, _) async {
        final res = await context.read<TeacherApi>().send('/logbook/sign', {
          'logbookID': id,
          'hod_comment': v['hod_comment'],
        });
        return resultMessage(res, l.t('Imesainiwa', 'Signed'));
      },
    );
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _loadEntries();
    }
  }

  Future<void> _openEntryActions(Map<String, dynamic> entry) async {
    final l = context.read<LocaleProvider>();
    final palette = context.palette;
    final title = s(entry['main_topic'] ?? entry['topic']);
    final act = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).padding.bottom;
        return Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 16 + bottom),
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
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
                  child: Text(
                    title.isEmpty ? l.t('Kitendo', 'Actions') : title,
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
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, 'sign'),
                    icon: const Icon(Icons.draw_rounded, size: 18),
                    label: Text(
                      l.t('Saini / maoni', 'Sign / comment'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.text,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: palette.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, 'open'),
                    icon: const Icon(Icons.visibility_rounded, size: 18),
                    label: Text(
                      l.t('Fungua', 'Open'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (act == null || !mounted) return;
    if (act == 'sign') {
      await _sign(entry);
    } else {
      await showItemDetail(
        context,
        title: title,
        item: entry,
        style: const SectionStyle(
          icon: Icons.menu_book_rounded,
          color: _purple,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final classValue = [
      if (_classLabel != null && _classLabel!.isNotEmpty) _classLabel!,
      if (_streamLabel != null && _streamLabel!.isNotEmpty) _streamLabel!,
    ].join(' · ');

    Widget body;
    if (_loading && _boot == null) {
      body = const SkeletonList();
    } else if (_boot == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _loadBoot,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await _loadBoot();
          await _loadEntries();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            AppSheetField(
              label: l.t('Somo', 'Subject'),
              value: _subjectLabel,
              placeholder: l.t('Chagua somo', 'Select subject'),
              onTap: _pickSubject,
            ),
            const SizedBox(height: 10),
            AppSheetField(
              label: l.t('Darasa', 'Class'),
              value: classValue.isEmpty ? null : classValue,
              placeholder: l.t('Chagua darasa', 'Select class'),
              onTap: _pickClass,
            ),
            if (_loadingEntries)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_subjectId == null || _subclassId == null)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(
                  l.t(
                    'Chagua somo na darasa kuona logbook',
                    'Choose a subject and class to view the logbook',
                  ),
                  style: _tLabel(context),
                  textAlign: TextAlign.center,
                ),
              )
            else if (_entries.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: AppEmptyState(
                  title: l.t('Hakuna maingizo', 'No entries'),
                  imageHeight: 160,
                ),
              )
            else
              ...List.generate(_entries.length, (i) {
                final entry = _entries[i];
                final signed = s(entry['hod_comment']).isNotEmpty;
                return _RowCard(
                  index: i,
                  icon: Icons.menu_book_rounded,
                  color: _purple,
                  title: s(entry['main_topic'] ?? entry['topic']),
                  subtitle: [
                    s(entry['sub_topic']),
                    s(entry['date_started']),
                    s(entry['teacher_name']),
                  ].where((e) => e.isNotEmpty).join(' · '),
                  status: signed
                      ? l.t('Imesainiwa', 'Signed')
                      : l.t('Bado haijasainiwa', 'Not signed'),
                  statusOk: signed,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _openEntryActions(entry);
                  },
                );
              }),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Logbook ya idara', 'Department logbooks'),
      actions: [
        if (_classSubjectId != null)
          IconButton(
            tooltip: 'PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
            onPressed: () => downloadAndOpen(
              context,
              '/logbook/$_classSubjectId/pdf',
              filename: 'department_logbook',
            ),
          ),
      ],
      body: body,
    );
  }
}
