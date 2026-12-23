import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/hostel_api.dart';
import 'hostel_widgets.dart';

/// Hostel Daily Report screen (`GET /api/v1/hostel/report`).
class HostelReportScreen extends StatefulWidget {
  final int? initialBlockId;
  final String? initialDate;
  final String? initialSession;

  const HostelReportScreen({
    super.key,
    this.initialBlockId,
    this.initialDate,
    this.initialSession,
  });

  @override
  State<HostelReportScreen> createState() => _HostelReportScreenState();
}

class _HostelReportScreenState extends State<HostelReportScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  int? _blockId;
  late String _date;
  late String _session;
  String _breakdownTab = 'present';

  @override
  void initState() {
    super.initState();
    _blockId = widget.initialBlockId;
    _date = widget.initialDate ?? hostelTodayIso();
    _session = widget.initialSession ?? hostelDefaultSession();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await context.read<HostelApi>().report(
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
      setState(() {
        _data = data;
        _blockId = hostelInt(block['blockID']) ?? _blockId;
        if (s(rc['date']).isNotEmpty) _date = s(rc['date']);
        // Keep time-aware / user-picked session (Morning vs Night).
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

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final blocks = asMaps(_data?['blocks']);
    final stats = asMap(_data?['stats']);
    final breakdown = asMap(_data?['rollcall_breakdown']);
    final activeSick = asMaps(_data?['active_sick_reports']);

    final presentList = asMaps(breakdown['present']);
    final absentList = asMaps(breakdown['absent']);
    final permList = asMaps(breakdown['permission']);
    final unmarkedList = asMaps(breakdown['unmarked']);

    final currentList = switch (_breakdownTab) {
      'absent' => absentList,
      'permission' => permList,
      'unmarked' => unmarkedList,
      _ => presentList,
    };

    final tabColor = switch (_breakdownTab) {
      'absent' => hostelRed,
      'permission' => hostelBlue,
      'unmarked' => palette.muted,
      _ => hostelGreen,
    };

    final tabLabel = switch (_breakdownTab) {
      'absent' => l.t('Hayupo', 'Absent'),
      'permission' => l.t('Ruhusa', 'Permission'),
      'unmarked' => l.t('Bado', 'Unmarked'),
      _ => l.t('Yupo', 'Present'),
    };

    return AppScreenScaffold(
      title: l.t('Ripoti ya Bweni', 'Hostel Report'),
      subtitle: '$_date · $_session',
      actions: [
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
          icon: const Icon(Icons.calendar_today_rounded, color: Colors.white, size: 20),
        ),
      ],
      body: _loading && _data == null
          ? const SkeletonList(padding: EdgeInsets.fromLTRB(16, 16, 16, 40))
          : _data == null
          ? AppEmptyState(
              title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            )
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () => _load(soft: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: LinearProgressIndicator(
                        color: AppColors.primary,
                        minHeight: 2,
                      ),
                    ),
                  HostelSessionTabs(
                    session: _session,
                    onChanged: (sess) {
                      setState(() => _session = sess);
                      _load(soft: true);
                    },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l.t('Uwezo wa Bweni', 'Hostel Capacity'),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Clean 3-card pastel capacity row
                  Row(
                    children: [
                      Expanded(
                        child: _CapacityCard(
                          label: l.t('Vyumba', 'Rooms'),
                          value: '${stats['total_rooms'] ?? 0}',
                          icon: Icons.meeting_room_outlined,
                          bg: const Color(0xFFE6EEFF),
                          accent: hostelBlue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _CapacityCard(
                          label: l.t('Vitanda', 'Occupied'),
                          value:
                              '${stats['occupied_beds'] ?? 0}/${stats['total_beds'] ?? 0}',
                          icon: Icons.bed_rounded,
                          bg: const Color(0xFFE8FCEB),
                          accent: hostelGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _CapacityCard(
                          label: l.t('Wazi', 'Available'),
                          value: '${stats['available_beds'] ?? 0}',
                          icon: Icons.bed_outlined,
                          bg: const Color(0xFFFDECF3),
                          accent: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l.t('Muhtasari wa Mahudhurio', 'Roll Call Breakdown'),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Clean segmented 4-tab bar with count badges
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: palette.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        _BreakdownTab(
                          label: l.t('Wapo', 'Present'),
                          count: presentList.length,
                          color: hostelGreen,
                          selected: _breakdownTab == 'present',
                          onTap: () =>
                              setState(() => _breakdownTab = 'present'),
                        ),
                        _BreakdownTab(
                          label: l.t('Hawapo', 'Absent'),
                          count: absentList.length,
                          color: hostelRed,
                          selected: _breakdownTab == 'absent',
                          onTap: () => setState(() => _breakdownTab = 'absent'),
                        ),
                        _BreakdownTab(
                          label: l.t('Ruhusa', 'Perm'),
                          count: permList.length,
                          color: hostelBlue,
                          selected: _breakdownTab == 'permission',
                          onTap: () =>
                              setState(() => _breakdownTab = 'permission'),
                        ),
                        _BreakdownTab(
                          label: l.t('Bado', 'None'),
                          count: unmarkedList.length,
                          color: palette.muted,
                          selected: _breakdownTab == 'unmarked',
                          onTap: () =>
                              setState(() => _breakdownTab = 'unmarked'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (currentList.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        l.t(
                          'Hakuna mwanafunzi katika kundi hili',
                          'No students in this category',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 13,
                          color: palette.muted,
                        ),
                      ),
                    )
                  else
                    for (final st in currentList)
                      _BreakdownStudentCard(
                        student: st,
                        statusLabel: tabLabel,
                        statusColor: tabColor,
                      ),
                  if (activeSick.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      '${l.t('Wagonjwa Bwenini', 'Active Sick Students')} (${activeSick.length})',
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final r in activeSick) HostelSickCard(report: r),
                  ],
                ],
              ),
            ),
    );
  }
}

class _CapacityCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color bg;
  final Color accent;

  const _CapacityCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.bg,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: isDark ? palette.card : bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? palette.border : accent.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownTab extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _BreakdownTab({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : palette.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BreakdownStudentCard extends StatelessWidget {
  final Map<String, dynamic> student;
  final String statusLabel;
  final Color statusColor;

  const _BreakdownStudentCard({
    required this.student,
    required this.statusLabel,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final name = s(student['full_name'] ?? student['student_name']);
    final className = s(student['class_name']);
    final bed = asMap(student['bed']);
    final bedLabel = s(bed['label']).isNotEmpty
        ? s(bed['label'])
        : s(student['bed_label']).isNotEmpty
        ? s(student['bed_label'])
        : [
            s(bed['room_name']),
            if (s(bed['bed_number']).isNotEmpty) 'Bed ${s(bed['bed_number'])}',
          ].where((e) => e.isNotEmpty).join(' · ');
    final att = asMap(student['attendance']);
    final notes = s(att['notes'] ?? student['notes']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: palette.border),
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
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: statusColor.withValues(alpha: 0.12),
                child: Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const SizedBox(width: 10),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                    if (className.isNotEmpty)
                      Text(
                        className,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (bedLabel.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: palette.page,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.bed_outlined,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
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
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              notes,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11.5,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
