import 'dart:convert';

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
import 'teacher_kit.dart' show confirmDialog, downloadAndOpen, resultMessage;

// ===========================================================================
// Shared helpers
// ===========================================================================

const _orange = AppColors.primary;

const _stateColors = <String, Color>{
  'upcoming': Color(0xFFB0B0B0),
  'waiting': AppColors.primary,
  'draft': AppColors.textSecondary,
  'sent': AppColors.success,
  'approved': AppColors.success,
};

Color _colorOfState(String state) =>
    _stateColors[state.toLowerCase()] ?? const Color(0xFF9E9E9E);

String _stateLabel(LocaleProvider l, String state) {
  switch (state.toLowerCase()) {
    case 'upcoming':
      return l.t('Inakuja', 'Upcoming');
    case 'waiting':
      return l.t('Inasubiri', 'To do');
    case 'draft':
      return l.t('Rasimu', 'Draft');
    case 'sent':
      return l.t('Imetumwa', 'Sent');
    case 'approved':
      return l.t('Imeidhinishwa', 'Approved');
    default:
      return state;
  }
}

IconData _stateIcon(String state) {
  switch (state.toLowerCase()) {
    case 'upcoming':
      return Icons.lock_clock_rounded;
    case 'waiting':
      return Icons.edit_note_rounded;
    case 'draft':
      return Icons.drafts_rounded;
    case 'sent':
      return Icons.check_circle_rounded;
    case 'approved':
      return Icons.verified_rounded;
    default:
      return Icons.circle_outlined;
  }
}

const _daysEn = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _daysSw = [
  'Jumatatu',
  'Jumanne',
  'Jumatano',
  'Alhamisi',
  'Ijumaa',
  'Jumamosi',
  'Jumapili',
];
String _dayName(LocaleProvider l, String day) {
  final i = _daysEn.indexOf(day);
  return i < 0 ? day : l.t(_daysSw[i], day);
}

const _monthsEn = [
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
const _monthsSw = [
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

/// Date-only values can arrive as UTC timestamps for local midnight.
String _ymd(dynamic v) {
  final t = s(v);
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return t;
  final d = DateTime.tryParse(t)?.toLocal();
  if (d == null) return t.length >= 10 ? t.substring(0, 10) : t;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// "16 Nov".
String _short(LocaleProvider l, String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return '${d.day} ${(l.isSwahili ? _monthsSw : _monthsEn)[d.month - 1]}';
}

/// "16 Nov 2026".
String _long(LocaleProvider l, String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return '${_short(l, ymd)} ${d.year}';
}

int _n(dynamic v) => num.tryParse('${v ?? ''}')?.toInt() ?? 0;

Color _pctColor(double pct) => AppColors.primary;

BoxDecoration _card(BuildContext context, {Color? border, double radius = 18}) => BoxDecoration(
  color: context.palette.card,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: border ?? context.palette.border, width: border == null ? 0.8 : 1.4),
);

TextStyle _tLabel(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: context.palette.text,
);

TextStyle _tBold(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 14,
  fontWeight: FontWeight.w800,
  color: context.palette.text,
);

TextStyle _tBody(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 13,
  height: 1.35,
  color: context.palette.text,
);

/// Quiet tag: neutral background, the colour only tints the text and icon.
class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const _Pill(this.text, this.color, {this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: context.palette.chip,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: context.palette.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// Segmented control: a white selected segment on a soft grey track.
class _Segments extends StatelessWidget {
  final List<String> labels;
  final List<int> badges;
  final int index;
  final ValueChanged<int> onChanged;

  const _Segments({
    required this.labels,
    required this.index,
    required this.onChanged,
    this.badges = const [],
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.chip,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (i == index) return;
                  HapticFeedback.selectionClick();
                  onChanged(i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: i == index ? palette.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index
                        ? const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: i == index ? Colors.black : Colors.black,
                          ),
                        ),
                      ),
                      if (i < badges.length && badges[i] > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${badges[i]}',
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: context.palette.card,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounded bottom-sheet frame with a drag handle.
class _SheetShell extends StatelessWidget {
  final Widget child;
  const _SheetShell({required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
      decoration: BoxDecoration(
        color: context.palette.page,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        16 + media.viewInsets.bottom + media.padding.bottom,
      ),
      child: SingleChildScrollView(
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
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// Neutral icon tile, like the list icons in the app.
class _IconBubble extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const _IconBubble(this.icon, this.color, {this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.palette.chip,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// Multi-line text entry / reading sheet (report fields, decision comments).
/// Number editor sheet for attendance boy/girl cells.
class _NumberSheet extends StatefulWidget {
  final String title;
  final int initial;
  final String actionLabel;

  const _NumberSheet({
    required this.title,
    required this.initial,
    required this.actionLabel,
  });

  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  late final TextEditingController _c = TextEditingController(
    text: '${widget.initial}',
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final v = int.tryParse(_c.text.trim()) ?? widget.initial;
    Navigator.pop(context, v < 0 ? 0 : v);
  }

  @override
  Widget build(BuildContext context) {
    return _SheetShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconBubble(Icons.edit_rounded, AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(widget.title, style: _tBold(context)),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: _tBold(context).copyWith(fontSize: 22),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              filled: true,
              fillColor: context.palette.card,
              hintText: '0',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: context.palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: context.palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 1.6,
                ),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _submit,
              child: Text(widget.actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _TextSheet extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color color;
  final String initial;
  final String? hint;
  final int? maxLength;
  final bool readOnly;
  final List<String> quick;
  final String actionLabel;
  final int minLength;

  const _TextSheet({
    required this.title,
    required this.icon,
    required this.color,
    required this.actionLabel,
    this.initial = '',
    this.hint,
    this.maxLength,
    this.readOnly = false,
    this.quick = const [],
    this.minLength = 0,
  });

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _append(String text) {
    HapticFeedback.selectionClick();
    final cur = _c.text.trim();
    final next = cur.isEmpty ? text : '$cur. $text';
    _c.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valid = _c.text.trim().length >= widget.minLength;
    return _SheetShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _IconBubble(widget.icon, widget.color),
              const SizedBox(width: 12),
              Expanded(child: Text(widget.title, style: _tBold(context))),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            readOnly: widget.readOnly,
            autofocus: !widget.readOnly,
            minLines: 4,
            maxLines: 8,
            maxLength: widget.maxLength,
            textCapitalization: TextCapitalization.sentences,
            style: _tBody(context),
            decoration: InputDecoration(
              filled: true,
              fillColor: context.palette.card,
              hintText: widget.hint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: context.palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: context.palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: widget.color, width: 1.6),
              ),
            ),
          ),
          if (!widget.readOnly && widget.quick.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final q in widget.quick)
                  ActionChip(
                    label: Text(q, style: TextStyle(fontSize: 12)),
                    backgroundColor: context.palette.sheet,
                    side: BorderSide(color: context.palette.border),
                    onPressed: () => _append(q),
                  ),
              ],
            ),
          ],
          if (!widget.readOnly) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: widget.color,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: valid
                    ? () => Navigator.pop(context, _c.text.trim())
                    : null,
                child: Text(widget.actionLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ===========================================================================
// Duty weeks
// ===========================================================================

class TeacherDutyBookScreen extends StatefulWidget {
  const TeacherDutyBookScreen({super.key});

  @override
  State<TeacherDutyBookScreen> createState() => _TeacherDutyBookScreenState();
}

class _TeacherDutyBookScreenState extends State<TeacherDutyBookScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String? _from;
  String? _to;
  int _filter = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/duty-book',
        query: {'from_date': _from, 'to_date': _to},
      );
      if (!mounted) return;
      if (res['success'] == false) throw FormError(s(res['message']));
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError && e.message.isNotEmpty
            ? e.message
            : friendlyError(e);
      });
    }
  }

  Future<void> _open(Map<String, dynamic> day) async {
    final report = asMap(day['report']);
    await context.push(
      '/teacher/duty/report',
      extra: {
        'date': _ymd(day['date']),
        'reportId': asInt(report['reportID']),
        'canFill': day['can_fill'] == true,
        'canSend': day['can_send'] == true,
        'studentLabel': s(_data?['student_label']),
      },
    );
    if (mounted) _load();
  }

  Future<void> _menu(String v) async {
    final period = asMap(_data?['period']);
    if (v == 'roster') {
      final from = _from ?? s(period['from_date']);
      final to = _to ?? s(period['to_date']);
      downloadAndOpen(
        context,
        '/duty-book/pdf',
        query: {'from_date': from, 'to_date': to},
        filename: 'Teacher_Duty_Roster_${from}_to_$to',
      );
    } else if (v == 'period') {
      final from = await pickDateString(
        context,
        initial: _from ?? s(period['from_date']),
      );
      if (from == null || !mounted) return;
      final to = await pickDateString(
        context,
        initial: _to ?? s(period['to_date']),
      );
      if (to == null || !mounted) return;
      setState(() {
        _from = from;
        _to = to;
      });
      _load();
    } else {
      setState(() {
        _from = null;
        _to = null;
      });
      _load();
    }
  }

  void _showPermissions(List<Map<String, dynamic>> perms) {
    final l = context.read<LocaleProvider>();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SheetShell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _IconBubble(
                  Icons.family_restroom_rounded,
                  AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.t(
                      'Ruhusa za wazazi (darasa langu)',
                      'Parent permissions (my class)',
                    ),
                    style: _tBold(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final p in perms) _PermissionCard(p: p, l: l),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final data = _data;
    final period = asMap(data?['period']);

    Widget body;
    if (_loading && data == null) {
      body = const SkeletonList();
    } else if (data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        imageHeight: 200,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = _buildBody(l, data);
    }

    return AppScreenScaffold(
      title: l.t('Kitabu cha zamu', 'Duty book'),
      subtitle: s(period['title']).isEmpty ? null : s(period['title']),
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          onSelected: _menu,
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'roster',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.picture_as_pdf_rounded),
                title: Text(l.t('Ratiba ya zamu (PDF)', 'Duty roster (PDF)')),
              ),
            ),
            PopupMenuItem(
              value: 'period',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.date_range_rounded),
                title: Text(l.t('Chagua kipindi', 'Choose period')),
              ),
            ),
            if (_from != null)
              PopupMenuItem(
                value: 'month',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.restart_alt_rounded),
                  title: Text(l.t('Mwezi huu', 'This month')),
                ),
              ),
          ],
        ),
      ],
      body: body,
    );
  }

  Widget _buildBody(LocaleProvider l, Map<String, dynamic> data) {
    final perms = asMaps(data['class_teacher_permissions']);
    final weeks = asMaps(data['weeks']).toList()
      ..sort((a, b) => _ymd(b['start_date']).compareTo(_ymd(a['start_date'])));

    bool isTodo(Map<String, dynamic> d) {
      final st = s(d['state']).toLowerCase();
      return st == 'waiting' || st == 'draft';
    }

    // One flat, newest-first list. A day is only ever listed once.
    final seen = <String>{};
    var done = 0, todo = 0, due = 0;
    final groups = <(Map<String, dynamic>, List<Map<String, dynamic>>)>[];
    final active = <Map<String, dynamic>>[];
    for (final w in weeks) {
      final days = asMaps(w['days']).toList()
        ..sort((a, b) => _ymd(b['date']).compareTo(_ymd(a['date'])));
      final keep = <Map<String, dynamic>>[];
      for (final d in days) {
        if (!seen.add(_ymd(d['date']))) continue;
        final st = s(d['state']).toLowerCase();
        if (st != 'upcoming') {
          due++;
          if (st == 'sent' || st == 'approved') done++;
          if (isTodo(d)) todo++;
        }
        if (isTodo(d) && d['can_fill'] == true) {
          active.add(d);
          continue;
        }
        if (_filter == 1 && !isTodo(d)) continue;
        keep.add(d);
      }
      if (keep.isNotEmpty) groups.add((w, keep));
    }

    final cards = <Widget>[];
    var idx = 0;
    if (active.isNotEmpty) {
      cards.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text(
            l.t('Jaza sasa', 'Fill now'),
            style: _tLabel(context).copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      );
      for (final d in active) {
        cards.add(
          _FillNowCard(
            key: ValueKey('now${_ymd(d['date'])}'),
            day: d,
            l: l,
            onOpen: _open,
          ),
        );
      }
    }
    for (final g in groups) {
      cards.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text(
            '${l.t('Wiki', 'Week')} ${s(g.$1['week_number'])} · '
            '${_short(l, _ymd(g.$1['start_date']))} – ${_short(l, _ymd(g.$1['end_date']))}',
            style: _tLabel(context).copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      );
      for (final d in g.$2) {
        cards.add(
          _DayCard(
            key: ValueKey(_ymd(d['date'])),
            day: d,
            l: l,
            index: idx++,
            onOpen: _open,
          ),
        );
      }
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _DutyHero(
            l: l,
            onDuty: data['is_on_duty_today'] == true,
            current: asMap(data['current_duty']),
            todo: todo,
            done: done,
            due: due,
          ),
          const SizedBox(height: 14),
          _Segments(
            labels: [l.t('Zote', 'All'), l.t('Za kufanya', 'To do')],
            badges: [0, todo],
            index: _filter,
            onChanged: (i) => setState(() => _filter = i),
          ),
          const SizedBox(height: 8),
          if (weeks.isEmpty)
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.4,
              child: AppEmptyState(
                title: l.t(
                  'Huna wiki za zamu kipindi hiki',
                  'No duty weeks in this period',
                ),
                imageHeight: 170,
              ),
            )
          else if (cards.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  const Icon(
                    Icons.task_alt_rounded,
                    size: 40,
                    color: AppColors.textHint,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l.t('Hakuna kazi iliyobaki', 'Nothing left to do'),
                    style: _tLabel(context),
                  ),
                ],
              ),
            )
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey(_filter),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: cards,
              ),
            ),
          if (data['is_class_teacher'] == true && perms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Pressable(
              onTap: () => _showPermissions(perms),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: _card(context, radius: 16),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.family_restroom_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.t('Ruhusa za wazazi', 'Parent permissions'),
                            style: _tBold(context).copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${perms.length} · ${l.t('darasa langu, siku 30', 'my class, last 30 days')}',
                            style: _tLabel(context),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textHint,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Summary card: two figures with thin progress lines (like the SMS / Email
/// card elsewhere in the app).
class _DutyHero extends StatelessWidget {
  final LocaleProvider l;
  final bool onDuty;
  final Map<String, dynamic> current;
  final int todo;
  final int done;
  final int due;

  const _DutyHero({
    required this.l,
    required this.onDuty,
    required this.current,
    required this.todo,
    required this.done,
    required this.due,
  });

  Widget _col(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    double progress,
    Color color,
  ) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: context.palette.muted),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: _tLabel(context))),
            Text(
              value,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: context.palette.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(end: progress),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 4,
              backgroundColor: context.palette.chip,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: _card(context, radius: 18),
      child: Column(
        children: [
          if (onDuty) ...[
            Row(
              children: [
                const Icon(
                  Icons.shield_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.t('Uko zamu leo', 'You are on duty today'),
                    style: _tBold(context).copyWith(fontSize: 13),
                  ),
                ),
                if (current.isNotEmpty)
                  Text(
                    '${_short(l, _ymd(current['start_date']))} – ${_short(l, _ymd(current['end_date']))}',
                    style: _tLabel(context),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(height: 1, color: context.palette.border),
            const SizedBox(height: 12),
          ],
          IntrinsicHeight(
            child: Row(
              children: [
                _col(
                  context,
                  Icons.edit_note_rounded,
                  l.t('Za kufanya', 'To do'),
                  '$todo',
                  due == 0 ? 0 : todo / due,
                  AppColors.primary,
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  color: context.palette.border,
                ),
                _col(
                  context,
                  Icons.mark_email_read_outlined,
                  l.t('Zimetumwa', 'Submitted'),
                  '$done/$due',
                  due == 0 ? 0 : done / due,
                  AppColors.success,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Day card and parent permission card
// ===========================================================================

const _red = AppColors.error;
const _green = AppColors.success;

/// True once the day is over. Today counts as not passed.
bool _isPast(String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return false;
  final now = DateTime.now();
  return d.isBefore(DateTime(now.year, now.month, now.day));
}

const _blue = Color(0xFF1565C0);

/// The day to fill right now: pinned on top, its own colour, with an action.
class _FillNowCard extends StatelessWidget {
  final Map<String, dynamic> day;
  final LocaleProvider l;
  final void Function(Map<String, dynamic>) onOpen;

  const _FillNowCard({
    super.key,
    required this.day,
    required this.l,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final draft = s(day['state']).toLowerCase() == 'draft';
    final date = _ymd(day['date']);
    return Pressable(
      onTap: () => onOpen(day),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _blue.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _blue, width: 1.6),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _blue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.edit_note_rounded,
                    color: _blue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_dayName(l, s(day['day']))}, ${_short(l, date)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _tBold(context).copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        draft
                            ? l.t('Rasimu', 'Draft')
                            : l.t('Inasubiri', 'To do'),
                        style: _tLabel(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => onOpen(day),
                icon: Icon(
                  draft ? Icons.play_arrow_rounded : Icons.edit_rounded,
                  size: 18,
                ),
                label: Text(
                  draft
                      ? l.t('Endelea', 'Continue')
                      : l.t('Jaza ripoti', 'Fill report'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One day. Red once the day has passed, green when it is today or later.
class _DayCard extends StatelessWidget {
  final Map<String, dynamic> day;
  final LocaleProvider l;
  final int index;
  final void Function(Map<String, dynamic>) onOpen;

  const _DayCard({
    super.key,
    required this.day,
    required this.l,
    required this.index,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final state = s(day['state']).toLowerCase();
    final date = _ymd(day['date']);
    final tone = _isPast(date) ? _red : _green;
    final canOpen = day['can_fill'] == true || day['can_view'] == true;
    final pct = num.tryParse(s(asMap(day['report'])['attendance_percentage']));

    return Pressable(
      delay: Duration(milliseconds: 35 * index),
      onTap: canOpen ? () => onOpen(day) : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tone.withValues(alpha: 0.45), width: 1.2),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_stateIcon(state), color: tone, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_dayName(l, s(day['day']))}, ${_short(l, date)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _tBold(context).copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 3),
                  Text(_stateLabel(l, state), style: _tLabel(context)),
                ],
              ),
            ),
            if (pct != null) Text('${pct.toStringAsFixed(0)}%', style: _tBold(context)),
            if (canOpen)
              const Padding(
                padding: EdgeInsets.only(left: 4),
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

Color _permColor(String status) {
  switch (status.toLowerCase()) {
    case 'approved':
      return _green;
    case 'rejected':
      return _red;
    default:
      return AppColors.textHint;
  }
}

class _PermissionCard extends StatelessWidget {
  final Map<String, dynamic> p;
  final LocaleProvider l;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const _PermissionCard({
    required this.p,
    required this.l,
    this.onApprove,
    this.onReject,
  });

  Widget _row(BuildContext context, String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: palette.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.3,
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
    final palette = context.palette;
    final status = s(p['status']);
    final color = _permColor(status);
    final reasonType = s(p['reason_type'] ?? p['permission_type'] ?? p['type']);
    final reason = s(p['reason'] ?? p['reason_text'] ?? p['description']);
    final days = s(p['days_count'] ?? p['days']);
    final className = s(p['class_name'] ?? p['class_label'] ?? p['subclass_name']);
    final parent = s(p['parent_name'] ?? p['guardian_name']);
    final student = s(p['student_name'] ?? p['full_name'] ?? p['name']);
    final canAct = p['can_act'] == true && onApprove != null;
    final start = _ymd(p['start_date']);
    final end = _ymd(p['end_date']);
    final when = [
      if (start.isNotEmpty || end.isNotEmpty)
        '${_short(l, start)} – ${_short(l, end)}',
      if (days.isNotEmpty) '$days ${l.t('siku', 'days')}',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: _card(context, radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _IconBubble(Icons.assignment_turned_in_rounded, color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.isEmpty ? '—' : student,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _tBold(context).copyWith(fontSize: 15),
                      ),
                      if (className.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          className,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _tLabel(context).copyWith(
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (status.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _Pill(status, color, icon: Icons.circle),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Column(
              children: [
                _row(context, l.t('Kipindi', 'Period'), when),
                _row(context, l.t('Aina', 'Type'), reasonType),
                _row(context, l.t('Mzazi', 'Parent'), parent),
                if (reason.isNotEmpty)
                  _row(context, l.t('Sababu', 'Reason'), reason),
              ],
            ),
          ),
          if (canAct) ...[
            Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.text,
                        side: BorderSide(color: palette.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: onReject,
                      child: Text(
                        l.t('Kataa', 'Reject'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: onApprove,
                      child: Text(
                        l.t('Idhinisha', 'Approve'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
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
// Daily report
// ===========================================================================
const _groupKeys = <String>[
  'reg',
  'pres',
  'shift',
  'new',
  'abs',
  'perm',
  'sick',
];

const _groupMeta = <String, (IconData, Color, String, String)>{
  'reg': (
    Icons.groups_rounded,
    AppColors.textSecondary,
    'Waliosajiliwa',
    'Registered',
  ),
  'pres': (
    Icons.how_to_reg_rounded,
    AppColors.textSecondary,
    'Waliohudhuria',
    'Present',
  ),
  'shift': (
    Icons.swap_horiz_rounded,
    AppColors.textSecondary,
    'Waliohama',
    'Shifted',
  ),
  'new': (
    Icons.person_add_alt_1_rounded,
    AppColors.textSecondary,
    'Wapya',
    'New comers',
  ),
  'abs': (
    Icons.person_off_rounded,
    AppColors.textSecondary,
    'Watoro',
    'Absent',
  ),
  'perm': (
    Icons.assignment_turned_in_rounded,
    AppColors.textSecondary,
    'Ruhusa',
    'Permission',
  ),
  'sick': (
    Icons.medical_services_rounded,
    AppColors.textSecondary,
    'Wagonjwa',
    'Sick',
  ),
};
const _textFields = <String>[
  'school_environment',
  'pupils_cleanliness',
  'meals',
  'timetable_status',
  'outside_activities',
  'special_events',
  'english_speaking',
  'sick_students_list',
  'teacher_comments',
];

const _fieldMeta = <String, (IconData, Color, int)>{
  'school_environment': (Icons.eco_rounded, AppColors.primary, 2000),
  'pupils_cleanliness': (
    Icons.cleaning_services_rounded,
    AppColors.primary,
    2000,
  ),
  'meals': (Icons.restaurant_rounded, AppColors.primary, 5000),
  'timetable_status': (Icons.schedule_rounded, AppColors.primary, 2000),
  'outside_activities': (Icons.sports_soccer_rounded, AppColors.primary, 2000),
  'special_events': (Icons.celebration_rounded, AppColors.primary, 2000),
  'english_speaking': (
    Icons.record_voice_over_rounded,
    AppColors.primary,
    2000,
  ),
  'sick_students_list': (
    Icons.medical_services_rounded,
    AppColors.primary,
    5000,
  ),
  'teacher_comments': (
    Icons.chat_bubble_outline_rounded,
    AppColors.primary,
    5000,
  ),
};

class TeacherDutyReportScreen extends StatefulWidget {
  final String date;
  final int? reportId;
  final bool canFill;
  final bool canSend;
  final String studentLabel;

  const TeacherDutyReportScreen({
    super.key,
    required this.date,
    this.reportId,
    this.canFill = true,
    this.canSend = true,
    this.studentLabel = '',
  });

  @override
  State<TeacherDutyReportScreen> createState() =>
      _TeacherDutyReportScreenState();
}

class _TeacherDutyReportScreenState extends State<TeacherDutyReportScreen> {
  Map<String, dynamic> _payload = {};
  Map<String, dynamic> _rep = {};
  List<Map<String, dynamic>> _classes = [];
  Map<String, Map<String, int>> _att = {};
  List<Map<String, dynamic>> _perms = [];
  bool _loading = true;
  bool _saving = false;
  bool _syncing = false;
  bool _permsLoading = true;
  bool _dirty = false;
  int _tab = 0;
  String? _error;
  late String _date = widget.date;

  final Map<String, TextEditingController> _ctl = {
    for (final k in _textFields) k: TextEditingController(),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- data ---------------------------------------------------------------

  Map<String, dynamic> _unwrap(Map<String, dynamic> res) =>
      res['data'] is Map ? asMap(res['data']) : res;

  Future<Map<String, dynamic>> _fetch() async {
    final res = await context.read<TeacherApi>().page(
      '/duty-book/report',
      query: widget.date.isNotEmpty
          ? {'date': widget.date}
          : {'report_id': widget.reportId},
    );
    if (res['success'] == false) throw FormError(s(res['message']));
    return _unwrap(res);
  }

  /// Counts the school computed (uses `shifted_*`; the saved report uses
  /// `shift_*`).
  Map<String, Map<String, int>> _fromSystem(Map<String, dynamic> p) {
    final system = asMap(p['system_attendance']);
    return {
      for (final c in asMaps(p['classes']))
        s(c['classID']): _row(asMap(system[s(c['classID'])]), shifted: true),
    };
  }

  Map<String, int> _row(Map<String, dynamic> m, {bool shifted = false}) => {
    for (final g in _groupKeys)
      for (final sx in const ['b', 'g'])
        '${g}_$sx': _n(
          m['${g}_$sx'] ?? (g == 'shift' && shifted ? m['shifted_$sx'] : null),
        ),
  };

  Map<String, Map<String, int>> _fromSaved(dynamic raw, List classes) {
    dynamic data = raw;
    if (data is String && data.trim().isNotEmpty) {
      try {
        data = jsonDecode(data);
      } catch (_) {
        data = null;
      }
    }
    final saved = asMap(data);
    return {
      for (final c in asMaps(classes))
        s(c['classID']): _row(asMap(saved[s(c['classID'])])),
    };
  }

  void _apply(Map<String, dynamic> p) {
    _payload = p;
    _rep = asMap(p['report']);
    _classes = asMaps(p['classes']);
    if (_rep.isNotEmpty) {
      _date = _ymd(_rep['report_date']);
      for (final k in _textFields) {
        _ctl[k]!.text = s(_rep[k]);
      }
      // Prefill from saved report; cells stay editable when can_fill.
      _att = _fromSaved(_rep['attendance_data'], _classes);
    } else {
      // Prefill from system attendance (shifted_* → shift_*).
      _att = _fromSystem(p);
    }
    _dirty = false;
  }

  String get _dutyTeacherName {
    final fromReport = s(_rep['teacher_name']).trim();
    if (fromReport.isNotEmpty) return fromReport;
    final fromPayload = s(_payload['teacher_name']).trim();
    if (fromPayload.isNotEmpty) return fromPayload;
    return '---';
  }

  void _setAtt(String classId, String key, int value) {
    final next = Map<String, int>.from(_att[classId] ?? const {});
    next[key] = value < 0 ? 0 : value;
    setState(() {
      _att = {..._att, classId: next};
      _dirty = true;
    });
  }

  Future<void> _load() async {
    try {
      final p = await _fetch();
      if (!mounted) return;
      setState(() {
        _apply(p);
        _loading = false;
        _error = null;
      });
      _loadPerms();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError && e.message.isNotEmpty
            ? e.message
            : friendlyError(e);
      });
    }
  }

  Future<void> _loadPerms() async {
    if (mounted) setState(() => _permsLoading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/duty-book/parent-permissions',
        query: {'date': _date},
      );
      if (!mounted) return;
      setState(() {
        _perms = asMaps(_unwrap(res)['permissions'] ?? res['permissions']);
        _permsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _perms = [];
        _permsLoading = false;
      });
    }
  }

  Future<void> _sync() async {
    final l = context.read<LocaleProvider>();
    if (_dirty) {
      final ok = await confirmDialog(
        context,
        l.t(
          'Umeandika namba. Kubadilisha na mahudhurio ya mfumo?',
          'You have typed numbers. Replace them with system attendance?',
        ),
      );
      if (!ok || !mounted) return;
    }
    setState(() => _syncing = true);
    try {
      final p = await _fetch();
      if (!mounted) return;
      setState(() {
        _payload = {..._payload, ...p, 'report': _payload['report']};
        // Sync always refreshes from system_attendance (not saved report).
        _att = _fromSystem(p);
        _syncing = false;
        _dirty = true;
      });
      HapticFeedback.mediumImpact();
      showAppToast(
        context,
        l.t('Mahudhurio yamesasishwa', 'Attendance synced'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _syncing = false);
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _editCell(String classId, String key, int current) async {
    final l = context.read<LocaleProvider>();
    final group = key.contains('_') ? key.split('_').first : key;
    final side = key.endsWith('_g')
        ? l.t('Wasichana', 'Girls')
        : l.t('Wavulana', 'Boys');
    final label = _groupMeta[group] == null
        ? key
        : '${l.t(_groupMeta[group]!.$3, _groupMeta[group]!.$4)} · $side';
    final next = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NumberSheet(
        title: label,
        initial: current,
        actionLabel: l.t('Weka', 'Set'),
      ),
    );
    if (next == null || !mounted || next == current) return;
    _setAtt(classId, key, next);
  }

  // ---- computed -----------------------------------------------------------

  bool get _editable {
    final st = s(_rep['status']).toLowerCase();
    return widget.canFill && st != 'sent' && st != 'approved';
  }

  Map<String, int> get _totals {
    final out = <String, int>{
      for (final g in _groupKeys)
        for (final sx in const ['b', 'g']) '${g}_$sx': 0,
    };
    for (final row in _att.values) {
      row.forEach((k, v) => out[k] = (out[k] ?? 0) + v);
    }
    return out;
  }

  int _sum(Map<String, int> t, String g) =>
      (t['${g}_b'] ?? 0) + (t['${g}_g'] ?? 0);

  double get _pct {
    final t = _totals;
    final reg = _sum(t, 'reg');
    final pres = _sum(t, 'pres');
    if (reg > 0) return pres / reg * 100;
    return num.tryParse(s(_rep['attendance_percentage']))?.toDouble() ??
        num.tryParse(s(_payload['calculated_attendance_percentage']))
            ?.toDouble() ??
        0;
  }

  int get _filled =>
      _textFields.where((k) => _ctl[k]!.text.trim().isNotEmpty).length;

  int get _pendingActions => _perms.where((p) => p['can_act'] == true).length;

  // ---- actions ------------------------------------------------------------

  Future<void> _back() async {
    if (_dirty && !_saving) {
      final l = context.read<LocaleProvider>();
      final leave = await confirmDialog(
        context,
        l.t(
          'Una mabadiliko ambayo hayajahifadhiwa. Toka bila kuhifadhi?',
          'You have unsaved changes. Leave without saving?',
        ),
      );
      if (!leave || !mounted) return;
    }
    if (mounted) context.pop();
  }

  Future<bool> _confirmSend() async {
    final l = context.read<LocaleProvider>();
    final empty = _textFields.length - _filled;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SheetShell(
        child: Column(
          children: [
            const _IconBubble(Icons.send_rounded, AppColors.primary, size: 56),
            const SizedBox(height: 12),
            Text(
              l.t('Tuma ripoti kwa admin?', 'Send report to the admin?'),
              style: _tBold(context).copyWith(fontSize: 17),
            ),
            const SizedBox(height: 6),
            Text(
              l.t(
                'Ukishatuma huwezi kuibadilisha tena.',
                'Once sent, the report can no longer be changed.',
              ),
              textAlign: TextAlign.center,
              style: _tLabel(context),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: l.t('Mahudhurio', 'Attendance'),
                    value: '${_pct.toStringAsFixed(1)}%',
                    color: _pctColor(_pct),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniStat(
                    label: l.t('Sehemu zilizojazwa', 'Sections filled'),
                    value: '$_filled/${_textFields.length}',
                    color: empty == 0 ? AppColors.success : _orange,
                  ),
                ),
              ],
            ),
            if (empty > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: _orange,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l.t(
                        'Sehemu $empty bado ziko wazi.',
                        '$empty section(s) are still empty.',
                      ),
                      style: _tLabel(context),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(l.t('Rudi', 'Back')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: Text(l.t('Tuma', 'Send')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _submit(String action) async {
    final l = context.read<LocaleProvider>();
    if (action == 'send' && !await _confirmSend()) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'report_date': _date,
        'action': action,
        'attendance_data': {for (final e in _att.entries) e.key: e.value},
        'attendance_percentage': double.parse(_pct.toStringAsFixed(2)),
        for (final k in _textFields) k: _ctl[k]!.text.trim(),
      };
      final res = await context.read<TeacherApi>().send(
        '/duty-book/report',
        body,
      );
      final msg = resultMessage(
        res,
        action == 'send'
            ? l.t('Ripoti imetumwa', 'Report sent')
            : l.t('Rasimu imehifadhiwa', 'Draft saved'),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showAppToast(context, msg);
      if (action == 'send') {
        _dirty = false;
        context.pop(true);
      } else {
        setState(() => _saving = false);
        await _load();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  Future<void> _editField(String key) async {
    final l = context.read<LocaleProvider>();
    final meta = _fieldMeta[key]!;
    final value = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TextSheet(
        title: _fieldLabel(l, key),
        icon: meta.$1,
        color: meta.$2,
        initial: _ctl[key]!.text,
        maxLength: meta.$3,
        readOnly: !_editable,
        hint: l.t('Andika hapa…', 'Write here…'),
        actionLabel: l.t('Weka', 'Done'),
        quick: key == 'sick_students_list' || key == 'special_events'
            ? [l.t('Hakuna', 'None')]
            : [
                l.t('Nzuri', 'Good'),
                l.t('Inaridhisha', 'Satisfactory'),
                l.t('Inahitaji kuboreshwa', 'Needs improvement'),
              ],
      ),
    );
    if (value == null || !mounted) return;
    if (value != _ctl[key]!.text) {
      setState(() {
        _ctl[key]!.text = value;
        _dirty = true;
      });
    }
  }

  Future<void> _decide(Map<String, dynamic> p, bool approve) async {
    final l = context.read<LocaleProvider>();
    final color = AppColors.primary;
    final comment = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TextSheet(
        title: approve
            ? l.t('Idhinisha ruhusa', 'Approve permission')
            : l.t('Kataa ruhusa', 'Reject permission'),
        icon: approve ? Icons.check_circle_rounded : Icons.cancel_rounded,
        color: color,
        minLength: 2,
        hint: l.t(
          'Maoni (angalau herufi 2)',
          'Comment (at least 2 characters)',
        ),
        actionLabel: approve
            ? l.t('Idhinisha', 'Approve')
            : l.t('Kataa', 'Reject'),
        quick: approve
            ? [
                l.t('Imekubaliwa', 'Approved'),
                l.t('Pona haraka', 'Get well soon'),
              ]
            : [
                l.t('Imekataliwa', 'Rejected'),
                l.t('Maelezo hayatoshi', 'Not enough information'),
              ],
      ),
    );
    if (comment == null || !mounted) return;
    try {
      final res = await context.read<TeacherApi>().send(
        '/permission-approvals/${approve ? 'approve' : 'reject'}',
        {
          'permissionID': asInt(p['id']) ?? p['id'],
          'admin_response': comment,
          'is_student_permission': 1,
        },
      );
      final msg = resultMessage(res, l.t('Imehifadhiwa', 'Saved'));
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showAppToast(context, msg);
      _loadPerms();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        e is FormError ? e.message : friendlyError(e),
        error: true,
      );
    }
  }

  // ---- ui -----------------------------------------------------------------

  String get _sl => widget.studentLabel == 'pupil' ? 'pupils' : 'students';

  String _fieldLabel(LocaleProvider l, String k) {
    switch (k) {
      case 'school_environment':
        return l.t('Mazingira ya shule', 'School environment');
      case 'pupils_cleanliness':
        return l.t('Usafi wa wanafunzi', 'Cleanliness of $_sl');
      case 'meals':
        return l.t('Chakula', 'Meals');
      case 'timetable_status':
        return l.t('Ratiba', 'Time table');
      case 'outside_activities':
        return l.t('Shughuli za nje', 'Outside activities');
      case 'special_events':
        return l.t('Matukio maalum', 'Special events');
      case 'english_speaking':
        return l.t('Kuzungumza Kiingereza', 'English speaking');
      case 'sick_students_list':
        return l.t('Orodha ya wagonjwa', 'List of sick $_sl');
      default:
        return l.t('Maoni ya mwalimu', "Teacher's comments");
    }
  }

  Uint8List? _signature(String v) {
    final i = v.indexOf('base64,');
    if (i < 0) return null;
    try {
      return base64Decode(v.substring(i + 7));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final editable = _editable;
    final hasReport = _rep.isNotEmpty;
    final dt = DateTime.tryParse(_date);
    final subtitle = dt == null
        ? _date
        : '${_dayName(l, _daysEn[dt.weekday - 1])} · ${_long(l, _date)}';

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _payload.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        imageHeight: 200,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          _load();
        },
      );
    } else {
      body = _buildBody(l, editable, hasReport);
    }

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppScreenScaffold(
        title: l.t('Ripoti ya zamu', 'Duty report'),
        subtitle: subtitle,
        onBack: _back,
        actions: [
          if (hasReport)
            IconButton(
              tooltip: 'PDF',
              icon: const Icon(
                Icons.picture_as_pdf_rounded,
                color: Colors.white,
              ),
              onPressed: () => downloadAndOpen(
                context,
                '/duty-book/report/pdf',
                query: {'date': _date},
                filename: 'Daily_Duty_Report_$_date',
              ),
            ),
        ],
        body: body,
        bottomBar: _loading || !editable ? null : _bottomBar(l),
      ),
    );
  }

  Widget _bottomBar(LocaleProvider l) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: context.palette.card,
        border: Border(top: BorderSide(color: context.palette.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _dirty
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: _orange,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l.t('Mabadiliko hayajahifadhiwa', 'Unsaved changes'),
                          style: _tLabel(context),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _saving ? null : () => _submit('draft'),
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(l.t('Hifadhi', 'Save draft')),
                ),
              ),
              if (widget.canSend) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _saving ? null : () => _submit('send'),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(l.t('Tuma', 'Send')),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(LocaleProvider l, bool editable, bool hasReport) {
    final status = s(_rep['status']);
    final totals = _totals;
    final pct = _pct;
    final source = s(_payload['attendance_source']);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _card(context, radius: 22),
                child: Row(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: pct / 100),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => SizedBox(
                        width: 86,
                        height: 86,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 86,
                              height: 86,
                              child: CircularProgressIndicator(
                                value: v.clamp(0, 1),
                                strokeWidth: 9,
                                strokeCap: StrokeCap.round,
                                backgroundColor: context.palette.chip,
                                color: _pctColor(pct),
                              ),
                            ),
                            Text(
                              '${(v * 100).round()}%',
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: context.palette.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _Pill(
                                hasReport
                                    ? _stateLabel(l, status)
                                    : l.t('Mpya', 'New'),
                                hasReport
                                    ? _colorOfState(status)
                                    : AppColors.primary,
                                icon: hasReport
                                    ? _stateIcon(status)
                                    : Icons.fiber_new_rounded,
                              ),
                              if (!editable)
                                _Pill(
                                  l.t('Kusoma tu', 'Read-only'),
                                  AppColors.textSecondary,
                                  icon: Icons.lock_outline_rounded,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l.t('Mahudhurio ya leo', "Day's attendance"),
                            style: _tLabel(context),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_sum(totals, 'pres')} / ${_sum(totals, 'reg')} '
                            '${l.t('wamehudhuria', 'present')}',
                            style: _tBold(context),
                          ),
                          Text(
                            '${_sum(totals, 'abs')} ${l.t('watoro', 'absent')} · '
                            '${_sum(totals, 'perm')} ${l.t('ruhusa', 'permission')}',
                            style: _tLabel(context),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${l.t('Mwalimu wa zamu', 'Teacher on duty')}: '
                            '$_dutyTeacherName',
                            style: _tLabel(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Segments(
                labels: [
                  l.t('Mahudhurio', 'Attendance'),
                  '${l.t('Ripoti', 'Report')} $_filled/${_textFields.length}',
                  l.t('Ruhusa', 'Permissions'),
                ],
                badges: [0, 0, _pendingActions],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ],
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0.03, 0),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(_tab),
              child: switch (_tab) {
                0 => _attendanceTab(l, editable, source),
                1 => _reportTab(l, editable),
                _ => _permissionsTab(l),
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _attendanceTab(LocaleProvider l, bool editable, String source) {
    final yearLabel = s(_payload['academic_year_label']);
    final yearPart = yearLabel.isEmpty ? '—' : yearLabel;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (_classes.length > 1)
          _ClassCard(
            key: const ValueKey('total'),
            title: l.t('Jumla ya madarasa yote', 'All classes total'),
            values: _totals,
            l: l,
            open: true,
            accent: true,
          ),
        for (var i = 0; i < _classes.length; i++)
          () {
            final c = _classes[i];
            final id = s(c['classID']);
            return _ClassCard(
              key: ValueKey('c$id'),
              title: s(c['class_name']),
              values: _att[id] ?? const {},
              l: l,
              open: _classes.length == 1 || i == 0,
              editable: editable,
              onEdit: editable
                  ? (key, current) => _editCell(id, key, current)
                  : null,
            );
          }(),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.palette.chip,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: context.palette.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.t(
                    'Inajazwa awali kutoka usajili Active ($yearPart). Unaweza kuhariri namba, au tumia Sync kusasisha.',
                    'Prefills from Active enrollments ($yearPart). You can edit the numbers, or use Sync to refresh.',
                  ),
                  style: _tLabel(context),
                ),
              ),
            ],
          ),
        ),
        if (source == 'fingerprint') ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.fingerprint_rounded,
                size: 16,
                color: context.palette.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.t(
                    'Chanzo: mahudhurio ya alama za vidole',
                    'Source: fingerprint attendance',
                  ),
                  style: _tLabel(context),
                ),
              ),
            ],
          ),
        ],
        if (editable) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _syncing || _saving ? null : _sync,
              icon: _syncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded, size: 18),
              label: Text(
                l.t('Sasisha kutoka mahudhurio', 'Sync from attendance'),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _reportTab(LocaleProvider l, bool editable) {
    final signed =
        s(_rep['signed_by']).isNotEmpty ||
        s(_rep['signature_image']).isNotEmpty;
    final sig = _signature(s(_rep['signature_image']));
    final progress = _filled / _textFields.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (signed) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _card(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.verified_rounded,
                      color: AppColors.success,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l.t('Maoni ya admin', "Admin's feedback"),
                      style: _tBold(context),
                    ),
                  ],
                ),
                if (s(_rep['admin_comments']).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(s(_rep['admin_comments']), style: _tBody(context)),
                ],
                if (s(_rep['signed_by']).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${l.t('Imesainiwa na', 'Signed by')} ${s(_rep['signed_by'])}'
                    '${s(_rep['signed_at']).isEmpty ? '' : ' · ${_ymd(_rep['signed_at'])}'}',
                    style: _tLabel(context),
                  ),
                ],
                if (sig != null) ...[
                  const SizedBox(height: 8),
                  Image.memory(sig, height: 64, fit: BoxFit.contain),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _card(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.t('Maendeleo ya ripoti', 'Report progress'),
                      style: _tBold(context),
                    ),
                  ),
                  Text('$_filled / ${_textFields.length}', style: _tBold(context)),
                ],
              ),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 8,
                    backgroundColor: context.palette.chip,
                    color: progress >= 1
                        ? AppColors.success
                        : AppColors.primary,
                  ),
                ),
              ),
              if (editable) ...[
                const SizedBox(height: 8),
                Text(
                  l.t(
                    'Gusa sehemu yoyote kuandika.',
                    'Tap any section to write.',
                  ),
                  style: _tLabel(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < _textFields.length; i++)
          _FieldCard(
            index: i,
            label: _fieldLabel(l, _textFields[i]),
            text: _ctl[_textFields[i]]!.text.trim(),
            editable: editable,
            onTap: () => _editField(_textFields[i]),
          ),
      ],
    );
  }

  Widget _permissionsTab(LocaleProvider l) {
    if (_permsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_perms.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _IconBubble(
                Icons.family_restroom_rounded,
                AppColors.textHint,
                size: 64,
              ),
              const SizedBox(height: 12),
              Text(
                l.t(
                  'Hakuna ruhusa za wazazi siku hii',
                  'No parent permissions today',
                ),
                textAlign: TextAlign.center,
                style: _tBold(context),
              ),
              const SizedBox(height: 4),
              Text(
                l.t(
                  'Wanafunzi wenye ruhusa ya wazazi wataonekana hapa.',
                  'Students away with a parent’s permission appear here.',
                ),
                textAlign: TextAlign.center,
                style: _tLabel(context),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadPerms,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          for (final p in _perms)
            _PermissionCard(
              p: p,
              l: l,
              onApprove: () => _decide(p, true),
              onReject: () => _decide(p, false),
            ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.palette.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: _tLabel(context), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// One report section. Red while empty (and editable), green once written.
class _FieldCard extends StatelessWidget {
  final int index;
  final String label;
  final String text;
  final bool editable;
  final VoidCallback onTap;

  const _FieldCard({
    required this.index,
    required this.label,
    required this.text,
    required this.editable,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final filled = text.isNotEmpty;
    final tone = filled ? _green : (editable ? _red : AppColors.textHint);
    return Pressable(
      delay: Duration(milliseconds: 30 * index),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tone.withValues(alpha: 0.45), width: 1.2),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: _tBold(context)),
                  if (filled) ...[
                    const SizedBox(height: 4),
                    Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _tBody(context),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              filled
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: tone,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

/// One class (or all classes) as tappable stat tiles instead of a table.
class _ClassCard extends StatefulWidget {
  final String title;
  final Map<String, int> values;
  final LocaleProvider l;
  final bool open;
  final bool accent;
  final bool editable;
  final Future<void> Function(String key, int current)? onEdit;

  const _ClassCard({
    super.key,
    required this.title,
    required this.values,
    required this.l,
    this.open = false,
    this.accent = false,
    this.editable = false,
    this.onEdit,
  });

  @override
  State<_ClassCard> createState() => _ClassCardState();
}

class _ClassCardState extends State<_ClassCard> {
  late bool _open = widget.open;

  int _t(String g) =>
      (widget.values['${g}_b'] ?? 0) + (widget.values['${g}_g'] ?? 0);

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: _card(
        context,
        border: widget.accent ? AppColors.primary : null,
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _open = !_open);
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  _IconBubble(
                    widget.accent
                        ? Icons.functions_rounded
                        : Icons.class_rounded,
                    AppColors.primary,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: _tBold(context)),
                        Text(
                          '${_t('pres')} / ${_t('reg')} ${l.t('wamehudhuria', 'present')}',
                          style: _tLabel(context),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: _StatTable(
                      values: widget.values,
                      l: l,
                      editable: widget.editable && !widget.accent,
                      onEdit: widget.onEdit,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Compact table: one thin row per group instead of big tiles.
/// Boys/girls are editable when [editable]; Total is always boys+girls.
class _StatTable extends StatelessWidget {
  final Map<String, int> values;
  final LocaleProvider l;
  final bool editable;
  final Future<void> Function(String key, int current)? onEdit;

  const _StatTable({
    required this.values,
    required this.l,
    this.editable = false,
    this.onEdit,
  });

  static const double _w = 56;

  Widget _cell(String text, TextStyle style) => SizedBox(
    width: _w,
    child: Text(text, textAlign: TextAlign.center, style: style),
  );

  Widget _valueCell(
    BuildContext context, {
    required String key,
    required int value,
    required TextStyle style,
  }) {
    if (!editable || onEdit == null) {
      return _cell('$value', style);
    }
    return SizedBox(
      width: _w,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onEdit!(key, value),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: style.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final small = _tLabel(context).copyWith(fontSize: 11);
    final body = _tBody(context);
    final bold = _tBold(context);
    return Column(
      children: [
        Row(
          children: [
            const Expanded(child: SizedBox()),
            _cell(l.t('Wavulana', 'Boys'), small),
            _cell(l.t('Wasichana', 'Girls'), small),
            _cell(l.t('Jumla', 'Total'), small),
          ],
        ),
        const SizedBox(height: 4),
        for (final g in _groupKeys)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: context.palette.border),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _groupMeta[g]!.$1,
                  size: 16,
                  color: context.palette.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.t(_groupMeta[g]!.$3, _groupMeta[g]!.$4),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: body,
                  ),
                ),
                _valueCell(
                  context,
                  key: '${g}_b',
                  value: values['${g}_b'] ?? 0,
                  style: body,
                ),
                _valueCell(
                  context,
                  key: '${g}_g',
                  value: values['${g}_g'] ?? 0,
                  style: body,
                ),
                // Row total — always boys + girls (read-only).
                _cell(
                  '${(values['${g}_b'] ?? 0) + (values['${g}_g'] ?? 0)}',
                  bold,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
