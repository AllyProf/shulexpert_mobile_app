import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/hostel_api.dart';
import 'hostel_widgets.dart';

/// Roll Call screen for Matron / Patron (`POST /api/v1/hostel/rollcall`).
class HostelRollCallScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final int? initialBlockId;
  final String? initialDate;
  final String? initialSession;
  final VoidCallback? onSaved;

  const HostelRollCallScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.initialBlockId,
    this.initialDate,
    this.initialSession,
    this.onSaved,
  });

  @override
  State<HostelRollCallScreen> createState() => HostelRollCallScreenState();
}

class HostelRollCallScreenState extends State<HostelRollCallScreen> {
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  int? _blockId;
  late String _date;
  late String _session;

  /// `studentID -> 'Present' | 'Absent' | 'Permission'`
  final Map<int, String> _statuses = {};
  final Map<int, String> _notes = {};

  @override
  void initState() {
    super.initState();
    _blockId = widget.initialBlockId;
    _date = widget.initialDate ?? hostelTodayIso();
    _session = widget.initialSession ?? hostelDefaultSession();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> reload({int? blockId, String? date, String? session}) {
    if (blockId != null) _blockId = blockId;
    if (date != null) _date = date;
    if (session != null) _session = session;
    return _load(soft: true);
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await context.read<HostelApi>().dashboard(
        blockId: _blockId,
        date: _date,
        session: _session,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final block = asMap(data['block']);
      final rc = asMap(data['rollcall']);
      final students = asMaps(data['students']);

      _statuses.clear();
      _notes.clear();
      for (final st in students) {
        final sid = hostelInt(st['studentID']);
        if (sid == null) continue;
        final att = asMap(st['attendance']);
        final status = s(att['status']);
        if (status.isNotEmpty) _statuses[sid] = status;
        final note = s(att['notes']);
        if (note.isNotEmpty) _notes[sid] = note;
      }

      setState(() {
        _data = data;
        _blockId = hostelInt(block['blockID']) ?? _blockId;
        if (s(rc['date']).isNotEmpty) _date = s(rc['date']);
        // Keep the time-aware / user-picked session — do not let API flip Morning↔Night.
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

  void _markAllPresent() {
    final students = asMaps(_data?['students']);
    setState(() {
      for (final st in students) {
        final sid = hostelInt(st['studentID']);
        if (sid != null) _statuses[sid] = 'Present';
      }
    });
  }

  Future<void> _editNote(int studentId, String studentName) async {
    final l = context.read<LocaleProvider>();
    final ctrl = TextEditingController(text: _notes[studentId] ?? '');
    try {
      final saved = await showFormSheet(
        context: context,
        title: studentName,
        submitLabel: l.t('Hifadhi maelezo', 'Save note'),
        fields: (ctx, set) => [
          BoardTextField(
            label: l.t('Maelezo ya mahudhurio', 'Roll call note'),
            controller: ctrl,
            hint: l.t(
              'Mfano: Ameenda kliniki / ruhusa ya mzazi',
              'e.g. Visited clinic / parent permission',
            ),
            maxLines: 3,
          ),
        ],
        onSubmit: () async {
          final text = ctrl.text.trim();
          if (mounted) {
            setState(() {
              if (text.isEmpty) {
                _notes.remove(studentId);
              } else {
                _notes[studentId] = text;
              }
            });
          }
          return text.isEmpty
              ? l.t('Maelezo yameondolewa', 'Note cleared')
              : l.t('Maelezo yameongezwa', 'Note added');
        },
      );
      if (saved != null && mounted) {
        showAppToast(context, saved);
      }
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 500), ctrl.dispose);
    }
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    final blockId = _blockId;
    if (blockId == null) return;
    final students = asMaps(_data?['students']);
    final entries = <Map<String, dynamic>>[];
    for (final st in students) {
      final sid = hostelInt(st['studentID']);
      if (sid == null) continue;
      final status = _statuses[sid];
      if (status == null || status.isEmpty) continue;
      final bed = asMap(st['bed']);
      entries.add({
        'studentID': sid,
        'bedID': hostelInt(bed['bedID']),
        'status': status,
        'notes': (_notes[sid]?.trim().isNotEmpty ?? false)
            ? _notes[sid]!.trim()
            : null,
      });
    }
    if (entries.isEmpty) {
      showAppToast(
        context,
        l.t(
          'Weka mahudhurio ya angalau mwanafunzi mmoja',
          'Mark at least one student first',
        ),
        error: true,
      );
      return;
    }

    if (!await confirmAction(
      context,
      sw: 'Hifadhi mahudhurio ya bweni?',
      en: 'Save this roll call?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final res = await context.read<HostelApi>().saveRollCall(
        blockId: blockId,
        attendanceDate: _date,
        session: _session,
        entries: entries,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Mahudhurio yamehifadhiwa', 'Roll call saved')
            : s(res['message']),
      );
      widget.onSaved?.call();
      await _load(soft: true);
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
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final blocks = asMaps(_data?['blocks']);
    final students = asMaps(_data?['students']);

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? students
        : students.where((st) {
            final hay = [
              s(st['full_name']),
              s(st['class_name']),
              s(asMap(st['bed'])['label']),
              s(asMap(st['bed'])['room_name']),
              s(asMap(st['bed'])['bed_number']),
            ].join(' ').toLowerCase();
            return hay.contains(q);
          }).toList();

    var presentCount = 0;
    var absentCount = 0;
    var permCount = 0;
    for (final st in students) {
      final sid = hostelInt(st['studentID']);
      final v = sid == null ? '' : (_statuses[sid] ?? '');
      if (v == 'Present') {
        presentCount++;
      } else if (v == 'Absent') {
        absentCount++;
      } else if (v == 'Permission') {
        permCount++;
      }
    }
    final unmarkedCount =
        students.length - presentCount - absentCount - permCount;

    return AppScreenScaffold(
      title: l.t('Mahudhurio ya Bweni', 'Hostel Roll Call'),
      subtitle: '$_date · $_session',
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: () {
            setState(() {
              _showSearch = !_showSearch;
              if (!_showSearch) _searchCtrl.clear();
            });
          },
          icon: Icon(
            _showSearch ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        if (blocks.length > 1)
          IconButton(
            tooltip: l.t('Chagua bweni', 'Select block'),
            onPressed: () async {
              final id = await pickHostelBlock(context, blocks: blocks);
              if (id != null && mounted) {
                setState(() => _blockId = id);
                _load(soft: true);
              }
            },
            icon: const Icon(Icons.apartment_rounded, color: Colors.white),
          ),
        IconButton(
          tooltip: l.t('Chagua tarehe', 'Select date'),
          onPressed: () async {
            final d = await pickHostelDate(context, _date);
            if (d != null && mounted) {
              setState(() => _date = d);
              _load(soft: true);
            }
          },
          icon: const Icon(
            Icons.calendar_today_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ],
      body: _loading && _data == null
          ? const SkeletonList(padding: EdgeInsets.fromLTRB(16, 16, 16, 110))
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : Column(
              children: [
                if (_loading)
                  const LinearProgressIndicator(
                    color: AppColors.primary,
                    minHeight: 2,
                  ),
                Expanded(
                  child: RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () => _load(soft: true),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      children: [
                        HostelSessionTabs(
                          session: _session,
                          onChanged: (sess) {
                            setState(() => _session = sess);
                            _load(soft: true);
                          },
                        ),
                        const SizedBox(height: 12),
                        // Counts + Mark all Present
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _CountBadge(
                              label: '${l.t('Wapo', 'Present')}: $presentCount',
                              color: hostelGreen,
                            ),
                            _CountBadge(
                              label: '${l.t('Hawapo', 'Absent')}: $absentCount',
                              color: hostelRed,
                            ),
                            _CountBadge(
                              label: '${l.t('Ruhusa', 'Perm')}: $permCount',
                              color: hostelBlue,
                            ),
                            if (unmarkedCount > 0)
                              _CountBadge(
                                label:
                                    '${l.t('Bado', 'Unmarked')}: $unmarkedCount',
                                color: palette.muted,
                              ),
                            InkWell(
                              onTap: _markAllPresent,
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.3,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  l.t('Wote wapo', 'Mark all Present'),
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_showSearch) ...[
                          TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13.5,
                              color: palette.text,
                            ),
                            decoration: InputDecoration(
                              hintText: l.t(
                                'Tafuta mwanafunzi, darasa au chumba…',
                                'Search student, class or room…',
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: palette.muted,
                              ),
                              suffixIcon: q.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {});
                                      },
                                    ),
                              filled: true,
                              fillColor: palette.card,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: palette.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: palette.border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (filtered.isEmpty)
                          AppEmptyState(
                            title: l.t(
                              'Hakuna wanafunzi waliopatikana',
                              'No students found',
                            ),
                          )
                        else
                          for (final st in filtered)
                            _RollCallStudentCard(
                              student: st,
                              status: _statuses[hostelInt(st['studentID'])],
                              note: _notes[hostelInt(st['studentID'])],
                              onStatusChanged: (val) {
                                final sid = hostelInt(st['studentID']);
                                if (sid == null) return;
                                setState(() => _statuses[sid] = val);
                              },
                              onEditNote: () {
                                final sid = hostelInt(st['studentID']);
                                if (sid == null) return;
                                _editNote(sid, s(st['full_name']));
                              },
                            ),
                      ],
                    ),
                  ),
                ),
                // Sticky Save bar — clears raised center button of RoleBottomNav
                Container(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    10,
                    16,
                    widget.embedded
                        ? 34
                        : 12 +
                              MediaQuery.paddingOf(context).bottom +
                              RoleNavInset.clearOf(context),
                  ),
                  decoration: BoxDecoration(
                    color: palette.card,
                    border: Border(top: BorderSide(color: palette.border)),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_rounded, size: 19),
                      label: Text(
                        _saving
                            ? l.t('Inahifadhi…', 'Saving…')
                            : '${l.t('Hifadhi Mahudhurio', 'Save Roll Call')} (${presentCount + absentCount + permCount}/${students.length})',
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _CountBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _RollCallStudentCard extends StatelessWidget {
  final Map<String, dynamic> student;
  final String? status;
  final String? note;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback onEditNote;

  const _RollCallStudentCard({
    required this.student,
    required this.status,
    required this.note,
    required this.onStatusChanged,
    required this.onEditNote,
  });

  Color? get _statusColor {
    switch (status) {
      case 'Present':
        return hostelGreen;
      case 'Absent':
        return hostelRed;
      case 'Permission':
        return hostelBlue;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name = s(student['full_name']);
    final className = s(student['class_name']);
    final bed = asMap(student['bed']);
    final bedLabel = s(bed['label']).isNotEmpty
        ? s(bed['label'])
        : [
            s(bed['room_name']),
            if (s(bed['bed_number']).isNotEmpty) 'Bed ${s(bed['bed_number'])}',
          ].where((e) => e.isNotEmpty).join(' · ');
    final activeSick = student['active_sick_report'];
    final hasSick = activeSick is Map && activeSick.isNotEmpty;
    final fill = _statusColor;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: fill == null
            ? palette.card
            : (isDark
                  ? fill.withValues(alpha: 0.42)
                  : Color.alphaBlend(
                      fill.withValues(alpha: 0.28),
                      Colors.white,
                    )),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: fill ?? palette.border,
          width: fill == null ? 1 : 1.6,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08101828),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: (fill ?? AppColors.primary).withValues(
                  alpha: 0.16,
                ),
                child: Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    color: fill ?? AppColors.primary,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 10),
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
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: palette.text,
                            ),
                          ),
                        ),
                        if (hasSick)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: hostelOrange.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              l.t('Mgonjwa', 'Sick'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: hostelOrange,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (className.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          className,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: l.t('Ongeza maelezo', 'Add note'),
                onPressed: onEditNote,
                icon: Icon(
                  (note != null && note!.isNotEmpty)
                      ? Icons.comment_rounded
                      : Icons.add_comment_outlined,
                  size: 19,
                  color: (note != null && note!.isNotEmpty)
                      ? (fill ?? AppColors.primary)
                      : palette.muted,
                ),
              ),
            ],
          ),
          // Dedicated full-width row so Room & Bed (e.g. Kilimanjaro Room · Bed B-101) is never hidden
          if (bedLabel.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: fill == null
                    ? palette.page
                    : Colors.white.withValues(alpha: isDark ? 0.08 : 0.55),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.bed_outlined,
                    size: 15,
                    color: fill ?? AppColors.primary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      bedLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (note != null && note!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: isDark ? 0.08 : 0.55),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.notes_rounded,
                    size: 14,
                    color: fill ?? AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      note!,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          // Seamless pastel 3-segment status strip
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: fill?.withValues(alpha: 0.45) ?? palette.border,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  _StatusBtn(
                    label: l.t('Yupo', 'Present'),
                    selected: status == 'Present',
                    pastelBg: const Color(0xFFE3F5E1),
                    activeColor: hostelGreen,
                    onTap: () => onStatusChanged('Present'),
                  ),
                  _StatusBtn(
                    label: l.t('Hayupo', 'Absent'),
                    selected: status == 'Absent',
                    pastelBg: const Color(0xFFF9E3E5),
                    activeColor: hostelRed,
                    onTap: () => onStatusChanged('Absent'),
                  ),
                  _StatusBtn(
                    label: l.t('Ruhusa', 'Permission'),
                    selected: status == 'Permission',
                    pastelBg: const Color(0xFFDCF0F9),
                    activeColor: hostelBlue,
                    onTap: () => onStatusChanged('Permission'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final Color pastelBg;
  final Color activeColor;
  final VoidCallback onTap;

  const _StatusBtn({
    required this.label,
    required this.selected,
    required this.pastelBg,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          color: selected
              ? activeColor
              : (isDark ? activeColor.withValues(alpha: 0.18) : pastelBg),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? Colors.white
                        : (isDark ? Colors.white : const Color(0xFF374151)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
