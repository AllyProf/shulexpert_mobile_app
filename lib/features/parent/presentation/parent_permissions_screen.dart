import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/image_adjust_page.dart';
import '../../../core/widgets/pressable.dart';
import '../../auth/data/auth_provider.dart';
import '../data/parent_api.dart';

class ParentPermissionsScreen extends StatefulWidget {
  const ParentPermissionsScreen({super.key});

  @override
  State<ParentPermissionsScreen> createState() =>
      _ParentPermissionsScreenState();
}

class _ParentPermissionsScreenState extends State<ParentPermissionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _pending = const [];
  List<Map<String, dynamic>> _approved = const [];
  List<Map<String, dynamic>> _rejected = const [];
  Map<String, dynamic> _unread = const {};

  @override
  void initState() {
    super.initState();
    // Default tab: All requests.
    _tabs = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().permissions();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      if (!mounted) return;
      setState(() {
        _pending = _asMaps(data['pending']);
        _approved = _asMaps(data['approved']);
        _rejected = _asMaps(data['rejected']);
        _unread = (data['unread'] as Map?)?.cast<String, dynamic>() ?? {};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  List<Map<String, dynamic>> _asMaps(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  List<Map<String, dynamic>> get _all {
    final merged = <Map<String, dynamic>>[
      for (final p in _pending) {...p, '_bucket': 'pending'},
      for (final p in _approved) {...p, '_bucket': 'approved'},
      for (final p in _rejected) {...p, '_bucket': 'rejected'},
    ];
    merged.sort(
      (a, b) =>
          '${b['start_date'] ?? ''}'.compareTo('${a['start_date'] ?? ''}'),
    );
    return merged;
  }

  Future<void> _openForm() async {
    final submitted = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PermissionFormSheet(),
    );
    if (submitted != null && mounted) {
      _tabs.animateTo(0);
      showAppToast(context, submitted);
      await _load();
    }
  }

  Color _statusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('approv')) return AppColors.success;
    if (s.contains('reject') || s.contains('declin')) return AppColors.error;
    return AppColors.warning;
  }

  IconData _statusIcon(String status) {
    final s = status.toLowerCase();
    if (s.contains('approv')) return Icons.check_circle_rounded;
    if (s.contains('reject') || s.contains('declin')) {
      return Icons.cancel_rounded;
    }
    return Icons.schedule_rounded;
  }

  void _openDetail(Map<String, dynamic> p, LocaleProvider locale) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PermissionDetailSheet(
        permission: p,
        color: _statusColor('${p['status'] ?? p['_bucket'] ?? ''}'),
        icon: _statusIcon('${p['status'] ?? p['_bucket'] ?? ''}'),
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>> items, LocaleProvider locale) {
    if (_loading) {
      return const SkeletonList();
    }
    if (_error != null) {
      return AppEmptyState(
        title: _error!,
        imageHeight: 200,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    }
    if (items.isEmpty) {
      return AppEmptyState(
        title: locale.t('Hakuna maombi', 'No requests'),
        subtitle: locale.t(
          'Bonyeza + kuomba ruhusa mpya.',
          'Tap + to create a new request.',
        ),
        actionLabel: locale.t('Omba ruhusa', 'New request'),
        onAction: _openForm,
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final p = items[i];
          final status = '${p['status'] ?? p['_bucket'] ?? ''}';
          final type = '${p['reason_type'] ?? ''}'.toLowerCase();
          return AppListCard(
            icon: type == 'sick'
                ? Icons.medical_services_rounded
                : Icons.assignment_ind_rounded,
            iconColor: _statusColor(status),
            title: '${p['student_name'] ?? ''}',
            category: type == 'sick'
                ? locale.t('Ugonjwa', 'Sick')
                : locale.t('Ruhusa', 'Permission'),
            meta: '${p['start_date'] ?? ''} → ${p['end_date'] ?? ''}',
            status: status,
            statusColor: _statusColor(status),
            statusIcon: _statusIcon(status),
            trailing: '${p['days_count'] ?? ''}d',
            onTap: () => _openDetail(p, locale),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    String tabLabel(String text, String badge) =>
        badge.isEmpty || badge == '0' ? text : '$text ($badge)';

    return AppScreenScaffold(
      title: locale.t('Ruhusa', 'Permissions'),
      subtitle: locale.t('Ombi la kutokuwepo', 'Leave / sick requests'),
      actions: [
        IconButton(
          tooltip: locale.t('Omba ruhusa', 'New request'),
          onPressed: _openForm,
          icon: const Icon(
            Icons.add_circle_outline_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
      ],
      body: Stack(
        children: [
          Column(
            children: [
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: AppColors.primary,
                unselectedLabelColor: context.palette.muted,
                indicatorColor: AppColors.primary,
                tabs: [
                  Tab(text: locale.t('Zote', 'All')),
                  Tab(
                    text: tabLabel(
                      locale.t('Zinasubiri', 'Pending'),
                      '${_unread['pending'] ?? ''}',
                    ),
                  ),
                  Tab(
                    text: tabLabel(
                      locale.t('Zilizokubaliwa', 'Approved'),
                      '${_unread['approved'] ?? ''}',
                    ),
                  ),
                  Tab(
                    text: tabLabel(
                      locale.t('Zilizokataliwa', 'Rejected'),
                      '${_unread['rejected'] ?? ''}',
                    ),
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _list(_all, locale),
                    _list(_pending, locale),
                    _list(_approved, locale),
                    _list(_rejected, locale),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 16 + MediaQuery.of(context).padding.bottom,
            child: FloatingActionButton.extended(
              onPressed: _openForm,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: Text(
                locale.t('Omba', 'Request'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// New-request form shown in a bottom sheet.
class _PermissionFormSheet extends StatefulWidget {
  const _PermissionFormSheet();

  @override
  State<_PermissionFormSheet> createState() => _PermissionFormSheetState();
}

class _PermissionFormSheetState extends State<_PermissionFormSheet> {
  final _reason = TextEditingController();
  Map<String, dynamic>? _child;
  String _reasonType = 'permission';
  DateTime? _start;
  DateTime? _end;
  bool _submitting = false;
  XFile? _attachment;
  String? _childError;
  String? _dateError;
  String? _reasonError;
  String? _headerError;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    if (auth.children.isNotEmpty) {
      _child = auth.children.firstWhere(
        (c) => '${c['studentID']}' == '${auth.selectedStudentId}',
        orElse: () => auth.children.first,
      );
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickChild(LocaleProvider locale) async {
    final children = context.read<AuthProvider>().children;
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua mtoto', 'Choose child'),
      options: [
        for (final c in children)
          AppPickerOption(
            id: '${c['studentID']}',
            label: '${c['full_name'] ?? ''}',
            subtitle: '${c['class_label'] ?? ''}',
          ),
      ],
    );
    if (picked == null) return;
    setState(() {
      _child = children.firstWhere((c) => '${c['studentID']}' == picked.id);
    });
  }

  Future<void> _pickReasonType(LocaleProvider locale) async {
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Aina ya sababu', 'Reason type'),
      options: [
        AppPickerOption(
          id: 'permission',
          label: locale.t('Ruhusa', 'Permission'),
        ),
        AppPickerOption(id: 'sick', label: locale.t('Ugonjwa', 'Sick')),
      ],
    );
    if (picked == null) return;
    setState(() => _reasonType = picked.id);
  }

  Future<void> _pickDate({required bool start}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? (_start ?? now) : (_end ?? _start ?? now),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end != null && _end!.isBefore(picked)) _end = picked;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _pickAttachment(LocaleProvider locale) async {
    final source = await pickFromSheet(
      context: context,
      title: locale.t('Kiambatisho', 'Attachment'),
      options: [
        AppPickerOption(
          id: 'gallery',
          label: locale.t('Kutoka gallery', 'From gallery'),
          icon: Icons.photo_library_rounded,
          iconColor: AppColors.primary,
        ),
        AppPickerOption(
          id: 'camera',
          label: locale.t('Piga picha', 'Take photo'),
          icon: Icons.photo_camera_rounded,
          iconColor: AppColors.primary,
        ),
      ],
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(
      source: source.id == 'camera' ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null || !mounted) return;

    // Crop / adjust before attaching.
    final adjusted = await ImageAdjustPage.open(
      context,
      path: file.path,
      title: locale.t('Rekebisha picha', 'Adjust photo'),
      useLabel: locale.t('Tumia picha', 'Use photo'),
      cancelLabel: locale.t('Ghairi', 'Cancel'),
    );
    if (adjusted == null || !mounted) return;

    final size = await File(adjusted).length();
    if (size > 5 * 1024 * 1024) {
      if (!mounted) return;
      showAppToast(
        context,
        locale.t('Faili isizidi 5MB', 'File must be under 5MB'),
        error: true,
      );
      return;
    }
    setState(() => _attachment = XFile(adjusted, name: 'attachment.png'));
  }

  Future<void> _submit() async {
    final locale = context.read<LocaleProvider>();
    final studentId = int.tryParse('${_child?['studentID']}');
    final requiredMsg = locale.t('Jaza sehemu hii', 'This field is required');
    setState(() {
      _childError = studentId == null ? requiredMsg : null;
      _dateError = (_start == null || _end == null) ? requiredMsg : null;
      _reasonError = _reason.text.trim().length < 5
          ? locale.t(
              'Maelezo angalau herufi 5',
              'Description needs at least 5 characters',
            )
          : null;
      _headerError = null;
    });
    if (studentId == null ||
        _start == null ||
        _end == null ||
        _reason.text.trim().length < 5) {
      return;
    }
    if (!await confirmAction(
      context,
      sw: 'Tuma ombi hili la ruhusa?',
      en: 'Send this permission request?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _submitting = true);
    final api = context.read<ParentApi>();
    final messenger = Navigator.of(context);
    try {
      final files = <http.MultipartFile>[];
      if (_attachment != null) {
        files.add(
          await http.MultipartFile.fromPath(
            'attachment',
            _attachment!.path,
            filename: _attachment!.name,
          ),
        );
      }
      final res = await api.submitPermission(
        fields: {
          'student_id': '$studentId',
          'start_date': _fmt(_start!),
          'end_date': _fmt(_end!),
          'reason_type': _reasonType,
          'reason_description': _reason.text.trim(),
        },
        files: files,
      );
      if (!mounted) return;
      final msg =
          '${res['message'] ?? locale.t('Ombi limetumwa', 'Request submitted')}';
      messenger.pop(msg);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _headerError = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final media = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        decoration: BoxDecoration(
          color: context.palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      locale.t('Ombi la ruhusa', 'New permission request'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.palette.text,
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
            if (_headerError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  _headerError!,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.error,
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSheetField(
                      label: locale.t('Mtoto', 'Child'),
                      value: _child == null ? null : '${_child?['full_name']}',
                      placeholder: locale.t('Chagua mtoto', 'Choose child'),
                      error: _childError,
                      onTap: () => _pickChild(locale),
                    ),
                    const SizedBox(height: 12),
                    AppSheetField(
                      label: locale.t('Aina', 'Type'),
                      value: _reasonType == 'sick'
                          ? locale.t('Ugonjwa', 'Sick')
                          : locale.t('Ruhusa', 'Permission'),
                      placeholder: locale.t('Chagua', 'Choose'),
                      onTap: () => _pickReasonType(locale),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: AppSheetField(
                            label: locale.t('Kuanzia', 'Start date'),
                            value: _start == null ? null : _fmt(_start!),
                            placeholder: locale.t('Chagua tarehe', 'Pick date'),
                            error: _start == null ? _dateError : null,
                            onTap: () => _pickDate(start: true),
                            icon: Icons.calendar_today_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppSheetField(
                            label: locale.t('Hadi', 'End date'),
                            value: _end == null ? null : _fmt(_end!),
                            placeholder: locale.t('Chagua tarehe', 'Pick date'),
                            error: _end == null ? _dateError : null,
                            onTap: () => _pickDate(start: false),
                            icon: Icons.calendar_today_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      locale.t('Maelezo', 'Description'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: context.palette.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _reason,
                      maxLines: 3,
                      style: TextStyle(color: context.palette.text),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: context.palette.card,
                        hintText: locale.t(
                          'Andika sababu (angalau herufi 5)',
                          'Write reason (min 5 characters)',
                        ),
                        errorText: _reasonError,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppSheetField(
                      label: locale.t(
                        'Kiambatisho (si lazima)',
                        'Attachment (optional)',
                      ),
                      value: _attachment == null
                          ? null
                          : locale.t('Picha imechaguliwa', 'Photo selected'),
                      placeholder: locale.t(
                        'Picha JPG/PNG · max 5MB (si lazima)',
                        'Photo JPG/PNG · max 5MB (optional)',
                      ),
                      icon: Icons.attach_file_rounded,
                      onTap: () => _pickAttachment(locale),
                    ),
                    if (_attachment != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(
                          children: [
                            Image.file(
                              File(_attachment!.path),
                              height: 150,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Row(
                                children: [
                                  _miniAction(
                                    Icons.crop_rounded,
                                    () => _pickAttachment(locale),
                                  ),
                                  const SizedBox(width: 6),
                                  _miniAction(
                                    Icons.close_rounded,
                                    () => setState(() => _attachment = null),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                10 + (media.viewInsets.bottom > 0 ? 0 : media.padding.bottom),
              ),
              decoration: BoxDecoration(
                color: context.palette.card,
                border: Border(top: BorderSide(color: context.palette.border)),
              ),
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          locale.t('Wasilisha ombi', 'Submit request'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w700,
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

  Widget _miniAction(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.black54,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

class _PermissionDetailSheet extends StatelessWidget {
  final Map<String, dynamic> permission;
  final Color color;
  final IconData icon;

  const _PermissionDetailSheet({
    required this.permission,
    required this.color,
    required this.icon,
  });

  bool _isImage(String url) {
    final u = url.toLowerCase().split('?').first;
    return u.endsWith('.jpg') ||
        u.endsWith('.jpeg') ||
        u.endsWith('.png') ||
        u.endsWith('.webp');
  }

  Widget _row(BuildContext context, String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                color: palette.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 14,
                fontWeight: FontWeight.w600,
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
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final p = permission;
    final status = '${p['status'] ?? p['_bucket'] ?? ''}';
    final type = '${p['reason_type'] ?? ''}'.toLowerCase();
    final attachment = '${p['attachment_url'] ?? ''}';

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
      decoration: BoxDecoration(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      type == 'sick'
                          ? Icons.medical_services_rounded
                          : Icons.assignment_ind_rounded,
                      color: color,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p['student_name'] ?? ''}',
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: palette.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(icon, size: 15, color: color),
                            const SizedBox(width: 5),
                            Text(
                              status,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const AppDivider(),
              const SizedBox(height: 16),
              _row(
                context,
                locale.t('Aina', 'Type'),
                type == 'sick'
                    ? locale.t('Ugonjwa', 'Sick')
                    : locale.t('Ruhusa', 'Permission'),
              ),
              _row(
                context,
                locale.t('Kuanzia', 'From'),
                '${p['start_date'] ?? ''}',
              ),
              _row(context, locale.t('Hadi', 'To'), '${p['end_date'] ?? ''}'),
              _row(
                context,
                locale.t('Siku', 'Days'),
                p['days_count'] == null ? '' : '${p['days_count']}',
              ),
              _row(
                context,
                locale.t('Maelezo', 'Reason'),
                '${p['reason_description'] ?? ''}',
              ),
              _row(
                context,
                locale.t('Imeombwa', 'Requested'),
                '${p['created_at'] ?? ''}',
              ),
              if (attachment.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  locale.t('Kiambatisho', 'Attachment'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 8),
                if (_isImage(attachment))
                  GestureDetector(
                    onTap: () => launchUrl(
                      Uri.parse(attachment),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        attachment,
                        width: double.infinity,
                        height: 200,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(attachment),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.attach_file_rounded),
                    label: Text(
                      locale.t('Fungua kiambatisho', 'Open attachment'),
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
