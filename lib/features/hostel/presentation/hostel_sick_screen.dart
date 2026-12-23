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
import '../data/hostel_api.dart';
import 'hostel_widgets.dart';

/// Sick Bay & Follow-up screen (`POST /hostel/sick`, `POST /hostel/sick/{id}`).
class HostelSickScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final int? initialBlockId;
  final VoidCallback? onUpdated;

  const HostelSickScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.initialBlockId,
    this.onUpdated,
  });

  @override
  State<HostelSickScreen> createState() => HostelSickScreenState();
}

class HostelSickScreenState extends State<HostelSickScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  int? _blockId;
  bool _showResolved = false;

  @override
  void initState() {
    super.initState();
    _blockId = widget.initialBlockId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> reload({int? blockId}) {
    if (blockId != null) _blockId = blockId;
    return _load(soft: true);
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _data == null) setState(() => _loading = true);
    try {
      final res = await context.read<HostelApi>().dashboard(blockId: _blockId);
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final block = asMap(data['block']);
      setState(() {
        _data = data;
        _blockId = hostelInt(block['blockID']) ?? _blockId;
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

  Future<void> _reportSick() async {
    final blockId = _blockId;
    if (blockId == null) return;
    final students = asMaps(_data?['students']);
    final msg = await showReportSickSheet(
      context,
      blockId: blockId,
      students: students,
    );
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    widget.onUpdated?.call();
    await _load(soft: true);
  }

  Future<void> _followUp(Map<String, dynamic> report) async {
    final msg = await showSickFollowUpSheet(context, report: report);
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    widget.onUpdated?.call();
    await _load(soft: true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final blocks = asMaps(_data?['blocks']);
    final block = asMap(_data?['block']);
    final active = asMaps(_data?['active_sick_reports']);
    final resolved = asMaps(_data?['recent_resolved_reports']);
    final list = _showResolved ? resolved : active;

    return AppScreenScaffold(
      title: l.t('Wagonjwa Bwenini', 'Hostel Sick Bay'),
      subtitle: s(block['block_name']),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: l.t('Ripoti mgonjwa', 'Report sick'),
          onPressed: _blockId == null ? null : _reportSick,
          icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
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
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () => _load(soft: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: LinearProgressIndicator(
                        color: AppColors.primary,
                        minHeight: 2,
                      ),
                    ),
                  if (blocks.length > 1) ...[
                    HostelFilterBar(
                      blocks: blocks,
                      selectedBlockId: _blockId,
                      selectedBlockName: s(block['block_name']),
                      date: hostelTodayIso(),
                      session: hostelDefaultSession(),
                      showDateAndSession: false,
                      onBlockChanged: (id) {
                        setState(() => _blockId = id);
                        _load(soft: true);
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Segmented toggle: Active vs Resolved
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: palette.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        _TabChip(
                          label: '${l.t('Wanaoendelea', 'Active')} (${active.length})',
                          selected: !_showResolved,
                          onTap: () => setState(() => _showResolved = false),
                        ),
                        _TabChip(
                          label: '${l.t('Waliopona', 'Resolved')} (${resolved.length})',
                          selected: _showResolved,
                          onTap: () => setState(() => _showResolved = true),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (list.isEmpty)
                    AppEmptyState(
                      title: _showResolved
                          ? l.t(
                              'Hakuna taarifa za waliopona karibuni',
                              'No recently resolved reports',
                            )
                          : l.t(
                              'Hakuna mwanafunzi mgonjwa kwa sasa',
                              'No active sick students',
                            ),
                      actionLabel: _showResolved
                          ? null
                          : l.t('Ripoti mgonjwa', 'Report sick student'),
                      onAction: _showResolved ? null : _reportSick,
                    )
                  else
                    for (final r in list)
                      HostelSickCard(
                        report: r,
                        onFollowUp: _showResolved ? null : () => _followUp(r),
                      ),
                ],
              ),
            ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : palette.text,
            ),
          ),
        ),
      ),
    );
  }
}
