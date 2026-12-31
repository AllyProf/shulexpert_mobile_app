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
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'approved':
      return AppColors.success;
    case 'rejected':
      return AppColors.error;
    case 'pending':
      return AppColors.warning;
    default:
      return AppColors.textHint;
  }
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _shortDate(String raw) {
  final t = raw.trim();
  if (t.length >= 10) return t.substring(0, 10);
  return t;
}

/// Teacher → Admin feedback (incidents / suggestions).
class TeacherFeedbackScreen extends StatefulWidget {
  final String type;

  const TeacherFeedbackScreen({super.key, required this.type});

  const TeacherFeedbackScreen.incidents({super.key}) : type = 'incident';

  const TeacherFeedbackScreen.suggestions({super.key}) : type = 'suggestion';

  @override
  State<TeacherFeedbackScreen> createState() => _TeacherFeedbackScreenState();
}

class _TeacherFeedbackScreenState extends State<TeacherFeedbackScreen> {
  late String _type;
  bool _booting = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _items = const [];
  String? _dateFrom;
  String? _dateTo;

  bool get _isIncident => _type != 'suggestion';

  @override
  void initState() {
    super.initState();
    _type = widget.type == 'suggestion' ? 'suggestion' : 'incident';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(boot: true);
    });
  }

  Future<void> _load({bool boot = false}) async {
    if (!mounted) return;
    setState(() {
      if (boot) {
        _booting = true;
        _error = null;
      } else {
        _busy = true;
      }
    });
    final api = context.read<TeacherApi>();
    try {
      if (boot) {
        try {
          final hub = await api.feedbackHub(_type);
          if (!mounted) return;
          final data = asMap(hub['data'] ?? hub);
          final report = asMap(asMap(data['sections'])['report']);
          _stats = asMap(data['stats']).isNotEmpty
              ? asMap(data['stats'])
              : asMap(report['stats']);
        } catch (_) {}
      }

      final res = await api.feedbackList(
        _type,
        section: 'view',
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      );
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final stats = asMap(data['stats']);
      setState(() {
        _booting = false;
        _busy = false;
        _error = null;
        if (stats.isNotEmpty) _stats = stats;
        _items = asMaps(data['items'] ?? data['feedback'] ?? res['items']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _booting = false;
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _setType(String type) async {
    if (type == _type) return;
    // Soft reload — never remount the scaffold body (avoids _dependents crash).
    setState(() {
      _type = type;
      _items = const [];
      _stats = const {};
      _error = null;
    });
    await _load(boot: true);
  }

  Future<void> _pickFrom() async {
    final d = await pickDateString(
      context,
      initial: _dateFrom ?? _ymd(DateTime.now()),
    );
    if (d == null || !mounted) return;
    setState(() => _dateFrom = d);
    await _load();
  }

  Future<void> _pickTo() async {
    final d = await pickDateString(
      context,
      initial: _dateTo ?? _dateFrom ?? _ymd(DateTime.now()),
    );
    if (d == null || !mounted) return;
    setState(() => _dateTo = d);
    await _load();
  }

  Future<void> _openSend() async {
    final l = context.read<LocaleProvider>();
    try {
      final result = await showModalBottomSheet<(String, String)>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _SendFeedbackSheet(initialType: _type),
      );
      if (result == null || !mounted) return;
      showAppToast(context, l.t('Inatuma…', 'Sending…'), animate: false);
      final res = await context.read<TeacherApi>().sendTypedFeedback(
            type: result.$1,
            message: result.$2,
          );
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Ujumbe umetumwa', 'Message sent successfully')
            : s(res['message']),
      );
      setState(() => _type = result.$1);
      await _load(boot: true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _openDetail(Map<String, dynamic> item) async {
    final id = asInt(item['feedbackID'] ?? item['feedback_id'] ?? item['id']);
    if (id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FeedbackDetailScreen(
          type: _type,
          feedbackId: id,
          preview: item,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Widget _typeTabs(LocaleProvider l, AppPalette palette) {
    final tabs = [
      ('suggestion', l.t('Mapendekezo', 'Suggestions')),
      ('incident', l.t('Matukio', 'Incidents')),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: palette.chip,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final t in tabs)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _setType(t.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: _type == t.$1 ? palette.card : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: _type == t.$1
                          ? const [
                              BoxShadow(
                                color: Color(0x14000000),
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      t.$2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color:
                            _type == t.$1 ? AppColors.primary : palette.muted,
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

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = _isIncident
        ? l.t('Matukio', 'Incidents')
        : l.t('Mapendekezo', 'Suggestions');

    final rangeSub = [
      if (_dateFrom != null && _dateFrom!.isNotEmpty) _dateFrom!,
      if (_dateTo != null && _dateTo!.isNotEmpty) _dateTo!,
    ].join(' → ');

    final actions = <Widget>[
      IconButton(
        tooltip: l.t('Kuanzia', 'From'),
        onPressed: _pickFrom,
        icon: Icon(
          Icons.calendar_today_rounded,
          size: 20,
          color: Colors.white.withValues(
            alpha: (_dateFrom != null && _dateFrom!.isNotEmpty) ? 1 : 0.85,
          ),
        ),
      ),
      IconButton(
        tooltip: l.t('Mpaka', 'To'),
        onPressed: _pickTo,
        icon: Icon(
          Icons.event_rounded,
          size: 21,
          color: Colors.white.withValues(
            alpha: (_dateTo != null && _dateTo!.isNotEmpty) ? 1 : 0.85,
          ),
        ),
      ),
      IconButton(
        tooltip: l.t('Tuma', 'Send'),
        onPressed: _openSend,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
      ),
    ];

    if (_booting && _items.isEmpty && _stats.isEmpty) {
      return AppScreenScaffold(
        title: title,
        subtitle: l.t('Kwa admin', 'To admin'),
        actions: actions,
        body: const SkeletonList(),
      );
    }

    return AppScreenScaffold(
      title: title,
      subtitle: rangeSub.isNotEmpty ? rangeSub : l.t('Kwa admin', 'To admin'),
      actions: actions,
      body: ColoredBox(
        color: palette.page,
        child: Column(
          children: [
            _typeTabs(l, palette),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            if (_error != null && _items.isEmpty)
              Expanded(
                child: AppEmptyState(
                  title: _error!,
                  actionLabel: l.t('Jaribu tena', 'Try again'),
                  onAction: () => _load(boot: true),
                ),
              )
            else
              Expanded(
                child: _FeedbackBody(
                  type: _type,
                  stats: _stats,
                  items: _items,
                  dateFrom: _dateFrom,
                  dateTo: _dateTo,
                  onClearDates: () async {
                    setState(() {
                      _dateFrom = null;
                      _dateTo = null;
                    });
                    await _load();
                  },
                  onRefresh: () => _load(),
                  onOpen: _openDetail,
                  onSend: _openSend,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Owns its [TextEditingController] so dispose happens after the sheet route
/// finishes tearing down (avoids disposed-controller / _dependents crash).
class _SendFeedbackSheet extends StatefulWidget {
  final String initialType;

  const _SendFeedbackSheet({required this.initialType});

  @override
  State<_SendFeedbackSheet> createState() => _SendFeedbackSheetState();
}

class _SendFeedbackSheetState extends State<_SendFeedbackSheet> {
  late final TextEditingController _msg;
  late String _sendType;

  @override
  void initState() {
    super.initState();
    _msg = TextEditingController();
    _sendType = widget.initialType == 'suggestion' ? 'suggestion' : 'incident';
  }

  @override
  void dispose() {
    final ctrl = _msg;
    // Defer until sheet route dependents detach.
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final pad = MediaQuery.paddingOf(context).bottom;
    final inset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Material(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + pad),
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
                l.t('Tuma ujumbe', 'Send message'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 12),
              AppSheetField(
                label: l.t('Aina', 'Type'),
                value: _sendType == 'suggestion'
                    ? l.t('Pendekezo', 'Suggestion')
                    : l.t('Tukio', 'Incident'),
                placeholder: l.t('Chagua', 'Choose'),
                onTap: () async {
                  final p = await pickFromSheet(
                    context: context,
                    title: l.t('Aina', 'Type'),
                    options: [
                      AppPickerOption(
                        id: 'suggestion',
                        label: l.t('Pendekezo', 'Suggestion'),
                        icon: Icons.lightbulb_outline_rounded,
                      ),
                      AppPickerOption(
                        id: 'incident',
                        label: l.t('Tukio', 'Incident'),
                        icon: Icons.report_outlined,
                      ),
                    ],
                  );
                  if (p != null && mounted) setState(() => _sendType = p.id);
                },
              ),
              const SizedBox(height: 12),
              Text(
                l.t('Ujumbe', 'Message'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _msg,
                maxLines: 5,
                minLines: 4,
                autofocus: true,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: l.t('Andika hapa…', 'Write here…'),
                  filled: true,
                  fillColor: palette.card,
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
                      width: 1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: () {
                    final text = _msg.text.trim();
                    if (text.isEmpty) return;
                    Navigator.pop(context, (_sendType, text));
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    l.t('Tuma', 'Send'),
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
      ),
    );
  }
}

class _FeedbackBody extends StatelessWidget {
  final String type;
  final Map<String, dynamic> stats;
  final List<Map<String, dynamic>> items;
  final String? dateFrom;
  final String? dateTo;
  final VoidCallback onClearDates;
  final Future<void> Function() onRefresh;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final VoidCallback onSend;

  const _FeedbackBody({
    required this.type,
    required this.stats,
    required this.items,
    required this.dateFrom,
    required this.dateTo,
    required this.onClearDates,
    required this.onRefresh,
    required this.onOpen,
    required this.onSend,
  });

  Widget _statCard(
    BuildContext context, {
    required String label,
    required dynamic value,
    required Color lightBg,
    required Color darkBg,
  }) {
    final palette = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: palette.isDark ? darkBg : lightBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: palette.isDark ? palette.muted : const Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              s(value).isEmpty ? '0' : s(value),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: palette.isDark ? palette.text : const Color(0xFF111827),
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final hasFilter =
        (dateFrom != null && dateFrom!.isNotEmpty) ||
        (dateTo != null && dateTo!.isNotEmpty);

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (hasFilter) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (dateFrom != null && dateFrom!.isNotEmpty)
                        '${l.t('Kuanzia', 'From')}: $dateFrom',
                      if (dateTo != null && dateTo!.isNotEmpty)
                        '${l.t('Mpaka', 'To')}: $dateTo',
                    ].join('  ·  '),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: palette.muted,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onClearDates,
                  child: Text(
                    l.t('Futa', 'Clear'),
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          // Compact 2x2 pastel summary cards
          Row(
            children: [
              _statCard(
                context,
                label: l.t('Jumla', 'Total'),
                value: stats['total'] ?? items.length,
                lightBg: const Color(0xFFE6F0FF),
                darkBg: const Color(0xFF1A2840),
              ),
              const SizedBox(width: 8),
              _statCard(
                context,
                label: l.t('Inasubiri', 'Pending'),
                value: stats['pending'] ?? 0,
                lightBg: const Color(0xFFFFF8DF),
                darkBg: const Color(0xFF332B14),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _statCard(
                context,
                label: l.t('Imeidhinishwa', 'Approved'),
                value: stats['approved'] ?? 0,
                lightBg: const Color(0xFFE6FAEC),
                darkBg: const Color(0xFF143320),
              ),
              const SizedBox(width: 8),
              _statCard(
                context,
                label: l.t('Imekataliwa', 'Rejected'),
                value: stats['rejected'] ?? 0,
                lightBg: const Color(0xFFFDECF3),
                darkBg: const Color(0xFF381A28),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            AppEmptyState(
              title: type == 'suggestion'
                  ? l.t('Hakuna mapendekezo', 'No suggestions')
                  : l.t('Hakuna matukio', 'No incidents'),
              subtitle: l.t(
                'Bonyeza + kuandika ujumbe.',
                'Tap + to write a message.',
              ),
              actionLabel: l.t('Tuma', 'Send'),
              onAction: onSend,
            )
          else
            for (var i = 0; i < items.length; i++)
              Builder(
                builder: (_) {
                  final m = items[i];
                  final status = s(m['status']);
                  final statusLabel =
                      s(m['status_label']).isEmpty ? status : s(m['status_label']);
                  final message = s(m['message']);
                  final date = _shortDate(s(m['created_date'] ?? m['created_at']));
                  final hasReply =
                      m['has_admin_response'] == true ||
                      s(m['admin_response']).isNotEmpty;
                  final color = _statusColor(status);
                  final statusLine = [
                    if (statusLabel.isNotEmpty) statusLabel,
                    if (hasReply)
                      l.t('Imejibiwa', 'Replied')
                    else
                      l.t('Hakuna jibu', 'No reply'),
                  ].join(' · ');

                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: i == items.length - 1 ? 0 : 10,
                    ),
                    child: _FeedbackCard(
                      title: message.isEmpty ? '—' : message,
                      subtitle: date,
                      statusText: statusLine,
                      statusColor: color,
                      statusIcon: switch (status.toLowerCase()) {
                        'approved' => Icons.check_circle_rounded,
                        'rejected' => Icons.cancel_rounded,
                        _ => Icons.schedule_rounded,
                      },
                      icon: type == 'suggestion'
                          ? Icons.lightbulb_outline_rounded
                          : Icons.report_problem_outlined,
                      onTap: () => onOpen(m),
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }
}

/// Clean mobile list card matching the reference layout:
/// 52x52 tinted icon box | title, subtitle, colored status row | 3-dot action.
class _FeedbackCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String statusText;
  final Color statusColor;
  final IconData statusIcon;
  final IconData icon;
  final VoidCallback onTap;

  const _FeedbackCard({
    required this.title,
    required this.subtitle,
    required this.statusText,
    required this.statusColor,
    required this.statusIcon,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      animateIn: false,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 6, 13),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border, width: 0.8),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: AppColors.primary, size: 24),
            ),
            const SizedBox(width: 14),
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
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                      height: 1.2,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: palette.muted,
                        height: 1.2,
                      ),
                    ),
                  ],
                  if (statusText.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(statusIcon, size: 15, color: statusColor),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            statusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              onPressed: onTap,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.more_vert_rounded,
                color: palette.muted,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackDetailScreen extends StatefulWidget {
  final String type;
  final int feedbackId;
  final Map<String, dynamic> preview;

  const _FeedbackDetailScreen({
    required this.type,
    required this.feedbackId,
    this.preview = const {},
  });

  @override
  State<_FeedbackDetailScreen> createState() => _FeedbackDetailScreenState();
}

class _FeedbackDetailScreenState extends State<_FeedbackDetailScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _item = const {};

  @override
  void initState() {
    super.initState();
    _item = widget.preview;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().feedbackDetail(
            widget.type,
            widget.feedbackId,
          );
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final item = asMap(data['item'] ?? data['feedback'] ?? data);
      setState(() {
        _loading = false;
        _item = item.isEmpty ? data : item;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Widget _kv(BuildContext context, String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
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
                height: 1.35,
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
    final status = s(_item['status']);
    final statusLabel =
        s(_item['status_label']).isEmpty ? status : s(_item['status_label']);
    final message = s(_item['message']);
    final reply = s(_item['admin_response']);
    final created = s(_item['created_at'] ?? _item['created_date']);
    final responded = s(_item['responded_at']);

    Widget body;
    if (_loading && message.isEmpty) {
      body = const SkeletonList();
    } else if (_error != null && message.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.type == 'suggestion'
                              ? l.t('Pendekezo', 'Suggestion')
                              : l.t('Tukio', 'Incident'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (statusLabel.isNotEmpty)
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: _statusColor(status),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    message.isEmpty ? '—' : message,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      height: 1.4,
                      color: palette.text,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  _kv(context, l.t('Tarehe', 'Date'), created),
                  if (responded.isNotEmpty) ...[
                    Divider(height: 1, indent: 14, color: palette.border),
                    _kv(context, l.t('Imejibiwa', 'Responded'), responded),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              l.t('Jibu la admin', 'Admin response').toUpperCase(),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
                letterSpacing: 0.35,
                color: palette.muted,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                reply.isEmpty
                    ? l.t('Bado hakuna jibu.', 'No reply yet.')
                    : reply,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  height: 1.4,
                  color: reply.isEmpty ? palette.muted : palette.text,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: widget.type == 'suggestion'
          ? l.t('Pendekezo', 'Suggestion')
          : l.t('Tukio', 'Incident'),
      body: body,
    );
  }
}
