import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart' show downloadAndOpen;

const _reasonTypes = [
  'medical',
  'official',
  'professional',
  'emergency',
  'other',
];

const _maxAttachmentBytes = 5120 * 1024;

String _reasonLabel(LocaleProvider l, String v) {
  switch (v) {
    case 'medical':
      return l.t('Matibabu', 'Medical');
    case 'official':
      return l.t('Kazi rasmi', 'Official');
    case 'professional':
      return l.t('Kitaaluma', 'Professional');
    case 'emergency':
      return l.t('Dharura', 'Emergency');
    default:
      return l.t('Nyingine', 'Other');
  }
}

IconData _reasonIcon(String v) {
  switch (v) {
    case 'medical':
      return Icons.medical_services_rounded;
    case 'official':
      return Icons.work_rounded;
    case 'professional':
      return Icons.school_rounded;
    case 'emergency':
      return Icons.emergency_rounded;
    default:
      return Icons.assignment_ind_rounded;
  }
}

/// Mon–Fri working days between two inclusive dates.
int _workingDays(DateTime start, DateTime end) {
  var count = 0;
  var d = DateTime(start.year, start.month, start.day);
  final last = DateTime(end.year, end.month, end.day);
  while (!d.isAfter(last)) {
    if (d.weekday >= DateTime.monday && d.weekday <= DateTime.friday) {
      count++;
    }
    d = d.add(const Duration(days: 1));
  }
  return count;
}

bool _isImagePath(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png');
}

/// My leave / permission requests, split by status.
class TeacherPermissionsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const TeacherPermissionsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<TeacherPermissionsScreen> createState() =>
      _TeacherPermissionsScreenState();
}

class _TeacherPermissionsScreenState extends State<TeacherPermissionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  int _rev = 0;
  Map<String, int> _counts = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHub());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadHub() async {
    try {
      final res = await context.read<TeacherApi>().permissionsHub();
      if (!mounted) return;
      final tabs = asMap(asMap(res['data'] ?? res)['tabs'] ?? res['tabs']);
      setState(() {
        _counts = {
          for (final key in const ['pending', 'approved', 'rejected'])
            key: asInt(asMap(tabs[key])['count']) ?? 0,
        };
      });
    } catch (_) {
      // Counts are optional; lists still load.
    }
  }

  Future<void> _openForm({Map<String, dynamic>? resubmit}) async {
    final msg = await showPermissionRequestSheet(context, resubmit: resubmit);
    if (msg != null && mounted) {
      showAppToast(context, msg);
      _tabs.animateTo(0); // Pending
      setState(() => _rev++);
      await _loadHub();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final tabs = [
      ('pending', locale.t('Yanasubiri', 'Pending')),
      ('approved', locale.t('Yaliyokamilika', 'Completed')),
      ('rejected', locale.t('Yaliyokataliwa', 'Rejected')),
    ];

    return AppScreenScaffold(
      title: locale.t('Ruhusa', 'Permissions'),
      subtitle: locale.t('Maombi ya kutokuwepo', 'Leave & permission requests'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: Column(
        children: [
          TabBar(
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
              for (final t in tabs)
                Tab(
                  text: (_counts[t.$1] ?? 0) > 0
                      ? '${t.$2} (${_counts[t.$1]})'
                      : t.$2,
                ),
            ],
          ),
          Expanded(
            child: Stack(
              children: [
                TabBarView(
                  controller: _tabs,
                  key: ValueKey(_rev),
                  children: [
                    for (final t in tabs)
                      _PermList(
                        status: t.$1,
                        onResubmit: t.$1 == 'rejected'
                            ? (p) => _openForm(resubmit: p)
                            : null,
                      ),
                  ],
                ),
                Positioned(
                  right: 16,
                  bottom: 16 + MediaQuery.of(context).padding.bottom,
                  child: boardFab(
                    context,
                    locale.t('Omba ruhusa', 'Request'),
                    () => _openForm(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermList extends StatefulWidget {
  final String status;
  final ValueChanged<Map<String, dynamic>>? onResubmit;
  const _PermList({required this.status, this.onResubmit});

  @override
  State<_PermList> createState() => _PermListState();
}

class _PermListState extends State<_PermList> {
  Future<List<Map<String, dynamic>>>? _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<Map<String, dynamic>>> _fetch() async {
    final res = await context.read<TeacherApi>().permissionsList(
      status: widget.status,
    );
    final data = asMap(res['data'] ?? res);
    final list = asMaps(data['permissions']);
    if (list.isNotEmpty) return list;
    return asMaps(data['items']);
  }

  Future<void> _reload() async {
    setState(() => _future = _fetch());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SkeletonList(
            count: 5,
            padding: EdgeInsets.fromLTRB(16, 70, 16, 110),
          );
        }
        if (snap.hasError) {
          return AppEmptyState(
            title: friendlyError(snap.error!),
            imageHeight: 200,
            actionLabel: locale.t('Jaribu tena', 'Try again'),
            onAction: _reload,
          );
        }
        final items = snap.data ?? const [];
        if (items.isEmpty) {
          return AppEmptyState(
            title: locale.t('Hakuna maombi', 'No requests'),
            subtitle: locale.t(
              'Bonyeza "Omba ruhusa" kuanza.',
              'Tap "Request" to start.',
            ),
          );
        }
        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _reload,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final p = items[i];
              final type = s(p['reason_type']);
              final status = s(p['status']);
              final range = s(p['period_label']).isNotEmpty
                  ? s(p['period_label'])
                  : [
                      s(p['start_date'] ?? p['start_time']),
                      s(p['end_date'] ?? p['end_time']),
                    ].where((e) => e.isNotEmpty).join(' → ');
              final days = asInt(p['days_count']);
              final canResubmit =
                  widget.onResubmit != null &&
                  (p['can_edit_resubmit'] == true ||
                      status.toLowerCase() == 'rejected');
              return AppListCard(
                icon: _reasonIcon(type),
                title: _reasonLabel(locale, type),
                category: range,
                meta: days != null
                    ? '$days ${locale.t('siku', 'days')}'
                    : s(p['reason_description']),
                status: status,
                statusColor: boardStatusColor(status),
                trailing: canResubmit
                    ? locale.t('Tuma tena', 'Resubmit')
                    : null,
                onTap: canResubmit ? () => widget.onResubmit!(p) : null,
              );
            },
          ),
        );
      },
    );
  }
}

/// Request form with required attachment + preview/remove.
Future<String?> showPermissionRequestSheet(
  BuildContext context, {
  Map<String, dynamic>? resubmit,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PermissionRequestSheet(resubmit: resubmit),
  );
}

class _PermissionRequestSheet extends StatefulWidget {
  final Map<String, dynamic>? resubmit;
  const _PermissionRequestSheet({this.resubmit});

  @override
  State<_PermissionRequestSheet> createState() =>
      _PermissionRequestSheetState();
}

class _PermissionRequestSheetState extends State<_PermissionRequestSheet> {
  late final TextEditingController _desc;
  String _mode = 'days';
  String _reason = 'medical';
  String? _start;
  String? _end;
  String? _startTime;
  String? _endTime;
  PlatformFile? _file;
  bool _keepExistingAttachment = false;
  bool _removeExistingAttachment = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.resubmit;
    _desc = TextEditingController(text: s(r?['reason_description']));
    if (r != null) {
      _mode = s(r['time_mode']).isEmpty ? 'days' : s(r['time_mode']);
      _reason = s(r['reason_type']).isEmpty ? 'medical' : s(r['reason_type']);
      _start = s(r['start_date']).isEmpty ? null : s(r['start_date']);
      _end = s(r['end_date']).isEmpty ? null : s(r['end_date']);
      _startTime = s(r['start_time']).isEmpty ? null : s(r['start_time']);
      _endTime = s(r['end_time']).isEmpty ? null : s(r['end_time']);
      _keepExistingAttachment =
          s(r['attachment']).isNotEmpty || s(r['attachment_path']).isNotEmpty;
    }
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  int? get _daysCount {
    final a = DateTime.tryParse(_start ?? '');
    final b = DateTime.tryParse(_end ?? '');
    if (a == null || b == null) return null;
    return _workingDays(a, b);
  }

  String? get _permissionId {
    final r = widget.resubmit;
    if (r == null) return null;
    for (final k in const ['permissionID', 'permission_id', 'id']) {
      if (r[k] != null && '${r[k]}'.isNotEmpty) return '${r[k]}';
    }
    return null;
  }

  Future<void> _pickAttachment() async {
    final l = context.read<LocaleProvider>();
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      withData: false,
    );
    final file = picked != null && picked.files.isNotEmpty
        ? picked.files.first
        : null;
    if (file == null || file.path == null) return;
    if (file.size > _maxAttachmentBytes) {
      if (!mounted) return;
      showAppToast(
        context,
        l.t('Faili ni kubwa (max 5 MB)', 'File too large (max 5 MB)'),
        error: true,
      );
      return;
    }
    setState(() {
      _file = file;
      _keepExistingAttachment = false;
      _removeExistingAttachment = false;
    });
  }

  void _clearAttachment() {
    setState(() {
      _file = null;
      if (widget.resubmit != null) {
        _keepExistingAttachment = false;
        _removeExistingAttachment = true;
      }
    });
  }

  Future<void> _previewLocal() async {
    final path = _file?.path;
    if (path == null) return;
    if (_isImagePath(path)) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: InteractiveViewer(
            child: Image.file(File(path), fit: BoxFit.contain),
          ),
        ),
      );
      return;
    }
    // PDF / other: open via system / in-app using local path copy through kit
    // fallback — show filename toast; downloadAndOpen needs remote path.
    if (!mounted) return;
    showAppToast(
      context,
      context.read<LocaleProvider>().t(
        'Faili: ${_file?.name ?? ''}',
        'File: ${_file?.name ?? ''}',
      ),
      animate: false,
    );
  }

  Future<void> _submit() async {
    final l = context.read<LocaleProvider>();
    final desc = _desc.text.trim();
    if (desc.length < 5) {
      showAppToast(
        context,
        l.t(
          'Maelezo yawe angalau herufi 5',
          'Description needs at least 5 characters',
        ),
        error: true,
      );
      return;
    }

    final fields = <String, String>{
      'time_mode': _mode,
      'reason_type': _reason,
      'reason_description': desc,
    };

    if (_mode == 'days') {
      final days = _daysCount;
      if (_start == null || _end == null || days == null) {
        showAppToast(
          context,
          l.t('Chagua tarehe mbili', 'Pick both dates'),
          error: true,
        );
        return;
      }
      if (days < 1) {
        showAppToast(
          context,
          l.t(
            'Tarehe ya mwisho iwe baada ya kuanza',
            'End date must be on or after start',
          ),
          error: true,
        );
        return;
      }
      if (days > 7) {
        showAppToast(
          context,
          l.t(
            'Siku za kazi max 7 (Jumatatu–Ijumaa)',
            'Max 7 working days (Mon–Fri)',
          ),
          error: true,
        );
        return;
      }
      fields.addAll({
        'start_date': _start!,
        'end_date': _end!,
        'days_count': '$days',
      });
    } else {
      if (_startTime == null || _endTime == null) {
        showAppToast(
          context,
          l.t('Chagua muda wote mbili', 'Pick both times'),
          error: true,
        );
        return;
      }
      if (_endTime!.compareTo(_startTime!) <= 0) {
        showAppToast(
          context,
          l.t(
            'Muda wa kumaliza uwe baada ya kuanza',
            'End time must be after start time',
          ),
          error: true,
        );
        return;
      }
      fields.addAll({'start_time': _startTime!, 'end_time': _endTime!});
    }

    final pid = _permissionId;
    if (pid != null) fields['permission_id'] = pid;

    final hasNewFile = _file?.path != null;
    final hasKept = _keepExistingAttachment && !_removeExistingAttachment;
    if (!hasNewFile && !hasKept) {
      showAppToast(
        context,
        l.t(
          'Pakia kiambatisho (PDF/JPG/PNG)',
          'Upload supporting document (PDF/JPG/PNG)',
        ),
        error: true,
      );
      return;
    }
    if (_removeExistingAttachment && !hasNewFile) {
      showAppToast(
        context,
        l.t(
          'Pakia kiambatisho kipya baada ya kutoa kilichopo',
          'Upload a new document after removing the existing one',
        ),
        error: true,
      );
      return;
    }
    if (_removeExistingAttachment) {
      fields['remove_attachment'] = '1';
    }

    if (!await confirmAction(
      context,
      sw: 'Tuma ombi hili la ruhusa?',
      en: 'Send this permission request?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final res = await context.read<TeacherApi>().requestPermission(
        fields: fields,
        attachmentPath: _file?.path,
      );
      if (!mounted) return;
      final server = s(res['message']);
      Navigator.of(context).pop(
        server.isEmpty
            ? l.t('Ombi limewasilishwa', 'Request submitted')
            : server,
      );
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
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final bottomPad = media.viewInsets.bottom + media.padding.bottom + 12;
    final days = _daysCount;
    final existingLabel = _keepExistingAttachment
        ? l.t('Kiambatisho kilichopo', 'Existing attachment')
        : null;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomPad),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.resubmit == null
                              ? l.t('Omba ruhusa', 'Request permission')
                              : l.t('Tuma tena', 'Resubmit'),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: palette.text,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<String>(
                            segments: [
                              ButtonSegment(
                                value: 'days',
                                label: Text(l.t('Siku', 'Days')),
                              ),
                              ButtonSegment(
                                value: 'hours',
                                label: Text(l.t('Masaa', 'Hours')),
                              ),
                            ],
                            selected: {_mode},
                            onSelectionChanged: (v) =>
                                setState(() => _mode = v.first),
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppSheetField(
                          label: l.t('Sababu', 'Reason'),
                          value: _reasonLabel(l, _reason),
                          placeholder: l.t('Chagua', 'Choose'),
                          icon: _reasonIcon(_reason),
                          onTap: () async {
                            final p = await pickFromSheet(
                              context: context,
                              title: l.t('Aina ya sababu', 'Reason type'),
                              options: [
                                for (final r in _reasonTypes)
                                  AppPickerOption(
                                    id: r,
                                    label: _reasonLabel(l, r),
                                    icon: _reasonIcon(r),
                                  ),
                              ],
                            );
                            if (p != null) setState(() => _reason = p.id);
                          },
                        ),
                        const SizedBox(height: 12),
                        if (_mode == 'days')
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: AppSheetField(
                                  label: l.t('Kuanzia', 'From'),
                                  value: _start,
                                  placeholder: l.t('Chagua', 'Pick'),
                                  icon: Icons.calendar_today_rounded,
                                  onTap: () async {
                                    final d = await pickDateString(
                                      context,
                                      initial: _start,
                                    );
                                    if (d != null) {
                                      setState(() => _start = d);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AppSheetField(
                                  label: l.t('Hadi', 'To'),
                                  value: _end,
                                  placeholder: l.t('Chagua', 'Pick'),
                                  icon: Icons.calendar_today_rounded,
                                  onTap: () async {
                                    final d = await pickDateString(
                                      context,
                                      initial: _end ?? _start,
                                    );
                                    if (d != null) setState(() => _end = d);
                                  },
                                ),
                              ),
                            ],
                          )
                        else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: AppSheetField(
                                  label: l.t('Muda wa kuanza', 'Start time'),
                                  value: _startTime,
                                  placeholder: '--:--',
                                  icon: Icons.access_time_rounded,
                                  onTap: () async {
                                    final t = await pickTimeString(context);
                                    if (t != null) {
                                      setState(() => _startTime = t);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AppSheetField(
                                  label: l.t('Muda wa kumaliza', 'End time'),
                                  value: _endTime,
                                  placeholder: '--:--',
                                  icon: Icons.access_time_rounded,
                                  onTap: () async {
                                    final t = await pickTimeString(context);
                                    if (t != null) {
                                      setState(() => _endTime = t);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        if (_mode == 'days' && days != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '$days ${l.t('siku za kazi (max 7)', 'working days (max 7)')}',
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                              color: days > 7
                                  ? AppColors.error
                                  : AppColors.primary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        BoardTextField(
                          label: l.t('Maelezo', 'Description'),
                          controller: _desc,
                          maxLines: 3,
                          hint: l.t(
                            'Angalau herufi 5',
                            'At least 5 characters',
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          l.t(
                            'Kiambatisho (lazima)',
                            'Supporting document (required)',
                          ),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_file != null || existingLabel != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: palette.chip,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                if (_file?.path != null &&
                                    _isImagePath(_file!.path!))
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(
                                      File(_file!.path!),
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                else
                                  Icon(
                                    (_file?.name.toLowerCase().endsWith(
                                              '.pdf',
                                            ) ??
                                            false)
                                        ? Icons.picture_as_pdf_rounded
                                        : Icons.attach_file_rounded,
                                    color: AppColors.primary,
                                  ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _file?.name ?? existingLabel!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontWeight: FontWeight.w700,
                                      color: palette.text,
                                    ),
                                  ),
                                ),
                                if (_file != null)
                                  IconButton(
                                    tooltip: l.t('Hakiki', 'Preview'),
                                    onPressed: _previewLocal,
                                    icon: const Icon(Icons.visibility_rounded),
                                  ),
                                if (_file == null &&
                                    existingLabel != null &&
                                    _permissionId != null)
                                  IconButton(
                                    tooltip: l.t('Hakiki', 'Preview'),
                                    onPressed: () => downloadAndOpen(
                                      context,
                                      '/permissions/$_permissionId/attachment',
                                      filename: 'attachment',
                                    ),
                                    icon: const Icon(Icons.visibility_rounded),
                                  ),
                                IconButton(
                                  tooltip: l.t('Ondoa', 'Remove'),
                                  onPressed: _clearAttachment,
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: AppColors.error,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: _pickAttachment,
                            icon: const Icon(Icons.upload_file_rounded),
                            label: Text(
                              l.t(
                                'Chagua PDF / JPG / PNG',
                                'Pick PDF / JPG / PNG',
                              ),
                            ),
                          ),
                        if (_file != null || existingLabel != null) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _pickAttachment,
                            icon: const Icon(Icons.swap_horiz_rounded),
                            label: Text(l.t('Badilisha faili', 'Change file')),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _saving ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _saving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    l.t('Wasilisha', 'Submit'),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
