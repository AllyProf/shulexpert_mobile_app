import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/image_adjust_page.dart';
import '../../../core/widgets/school_logo_avatar.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import 'super_admin_widgets.dart';

class SuperAdminSchoolViewScreen extends StatefulWidget {
  final int schoolId;
  const SuperAdminSchoolViewScreen({super.key, required this.schoolId});

  @override
  State<SuperAdminSchoolViewScreen> createState() =>
      _SuperAdminSchoolViewScreenState();
}

class _SuperAdminSchoolViewScreenState
    extends State<SuperAdminSchoolViewScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<SuperAdminApi>().school(widget.schoolId);
      if (!mounted) return;
      final data = extractSaData(res);
      final nested = asMap(data['school']);
      setState(() {
        _data = nested.isNotEmpty ? nested : data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Set<String> get _actions {
    final raw = asMaps(_data?['actions']);
    if (raw.isEmpty) {
      return {'view', 'edit', 'features', 'block', 'unblock', 'delete'};
    }
    return {for (final a in raw) s(a['key']).toLowerCase()}
        .where((e) => e.isNotEmpty)
        .toSet();
  }

  Future<void> _pickUpload(String kind) async {
    final l = context.read<LocaleProvider>();
    final source = await pickFromSheet(
      context: context,
      title: l.t('Picha', 'Photo'),
      options: [
        AppPickerOption(
          id: 'gallery',
          label: l.t('Albamu', 'Gallery'),
          icon: Icons.photo_library_rounded,
        ),
        AppPickerOption(
          id: 'camera',
          label: l.t('Piga picha', 'Camera'),
          icon: Icons.photo_camera_rounded,
        ),
      ],
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(
      source: source.id == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
    if (file == null || !mounted) return;
    final adjusted = await ImageAdjustPage.open(
      context,
      path: file.path,
      title: l.t('Panga picha', 'Adjust photo'),
      useLabel: l.t('Tumia', 'Use'),
      cancelLabel: l.t('Ghairi', 'Cancel'),
      lockRatio: 1,
    );
    if (adjusted == null || !mounted) return;
    final bytes = await File(adjusted).length();
    if (bytes > 5 * 1024 * 1024) {
      showAppToast(
        context,
        l.t('Picha isizidi 5 MB', 'Image must be under 5 MB'),
        error: true,
      );
      return;
    }
    try {
      await context.read<SuperAdminApi>().uploadSchoolFile(
        id: widget.schoolId,
        kind: kind,
        filePath: adjusted,
      );
      if (!mounted) return;
      showAppToast(context, l.t('Imehifadhiwa', 'Saved'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _block() async {
    final l = context.read<LocaleProvider>();
    final reason = TextEditingController();
    final msg = await showFormSheet(
      context: context,
      title: l.t('Zuia shule', 'Block school'),
      submitLabel: l.t('Zuia', 'Block'),
      fields: (ctx, set) => [
        BoardTextField(
          label: l.t('Sababu', 'Reason'),
          controller: reason,
          errorKey: 'suspension_reason',
          maxLines: 3,
        ),
      ],
      onSubmit: () async {
        final text = reason.text.trim();
        if (text.isEmpty) {
          throw FormError(
            l.t('Andika sababu', 'Enter a reason'),
            field: 'suspension_reason',
          );
        }
        final res = await context.read<SuperAdminApi>().blockSchool(
          widget.schoolId,
          reason: text,
        );
        return s(res['message']).isEmpty
            ? l.t('Imezuiliwa', 'Blocked')
            : s(res['message']);
      },
    );
    reason.dispose();
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    await _load();
  }

  Future<void> _unblock() async {
    final l = context.read<LocaleProvider>();
    final ok = await showAppConfirm(
      context,
      title: l.t('Fungua shule', 'Unblock school'),
      message: l.t(
        'Ruhusu watumiaji kuingia tena?',
        'Allow users to log in again?',
      ),
    );
    if (!ok || !mounted) return;
    try {
      final res = await context.read<SuperAdminApi>().unblockSchool(
        widget.schoolId,
      );
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Imefunguliwa', 'Unblocked')
            : s(res['message']),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _delete() async {
    final l = context.read<LocaleProvider>();
    final ok = await showAppConfirm(
      context,
      title: l.t('Futa shule', 'Delete school'),
      message: l.t(
        'Futa shule hii kabisa? Haiwezi kurejeshwa.',
        'Delete this school permanently? This cannot be undone.',
      ),
    );
    if (!ok || !mounted) return;
    try {
      await context.read<SuperAdminApi>().deleteSchool(widget.schoolId);
      if (!mounted) return;
      showAppToast(context, l.t('Imefutwa', 'Deleted'));
      context.pop();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final row = _data ?? const <String, dynamic>{};
    final name = s(row['school_name']);
    final blocked =
        row['blocked'] == true ||
        row['login_status'] == 0 ||
        row['login_status'] == '0';
    final phone = s(row['phone']).replaceAll(' ', '');
    final email = s(row['email']);
    final logo = s(row['logo_url'] ?? row['school_logo_url']);
    final keys = _actions;
    final canEdit = keys.isEmpty || keys.contains('edit');
    final canFeatures = keys.isEmpty || keys.contains('features');
    final canBlock = !blocked && (keys.isEmpty || keys.contains('block'));
    final canUnblock = blocked && (keys.isEmpty || keys.contains('unblock'));
    final canDelete = keys.isEmpty || keys.contains('delete');

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      final branches = asMaps(row['branches']);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            Center(
              child: SchoolLogoAvatar(
                logoUrl: logo.isEmpty ? null : logo,
                size: 88,
                fallback: Icon(
                  Icons.apartment_rounded,
                  size: 40,
                  color: palette.muted,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            if (s(row['registration_number']).isNotEmpty)
              Text(
                s(row['registration_number']),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  color: palette.muted,
                ),
              ),
            const SizedBox(height: 18),
            saTable(context, l.t('Taarifa', 'Details'), [
              (l.t('Aina', 'Type'), s(row['school_type'])),
              (l.t('Umiliki', 'Ownership'), s(row['ownership'])),
              (l.t('Mazingira', 'Environment'), s(row['environment'])),
              (
                l.t('Hali', 'Status'),
                blocked ? l.t('Imezuiliwa', 'Blocked') : s(row['status']),
              ),
              (l.t('Sender ID', 'Sender ID'), s(row['senderID'])),
              (
                l.t('Kituo cha mtihani', 'Exam centre'),
                s(row['exam_center_number']),
              ),
              (l.t('Mwaka', 'Established'), s(row['established_year'])),
            ]),
            const SizedBox(height: 18),
            saTable(context, l.t('Mahali', 'Location'), [
              (l.t('Mkoa', 'Region'), s(row['region'])),
              (l.t('Wilaya', 'District'), s(row['district'])),
              (l.t('Kata', 'Ward'), s(row['ward'])),
              (l.t('Kijiji', 'Village'), s(row['village'])),
              (l.t('Anwani', 'Address'), s(row['address'])),
            ]),
            const SizedBox(height: 18),
            saTable(context, l.t('Mawasiliano', 'Contact'), [
              (l.t('Simu', 'Phone'), s(row['phone'])),
              (l.t('Barua pepe', 'Email'), email),
            ]),
            const SizedBox(height: 18),
            saTable(context, l.t('Hesabu', 'Counts'), [
              (l.t('Wanafunzi', 'Students'), '${row['students'] ?? ''}'),
              (l.t('Walimu', 'Teachers'), '${row['teachers'] ?? ''}'),
              (l.t('Wafanyakazi', 'Staff'), '${row['staff'] ?? ''}'),
              (l.t('Wazazi', 'Parents'), '${row['parents'] ?? ''}'),
              (l.t('Matawi', 'Branches'), '${row['branch_count'] ?? ''}'),
            ]),
            if (s(row['organization_name']).isNotEmpty) ...[
              const SizedBox(height: 18),
              saTable(context, l.t('Shirika', 'Organization'), [
                (l.t('Jina', 'Name'), s(row['organization_name'])),
              ]),
            ],
            if (s(row['suspension_reason']).isNotEmpty) ...[
              const SizedBox(height: 18),
              saTable(context, l.t('Kuzuiliwa', 'Suspension'), [
                (l.t('Sababu', 'Reason'), s(row['suspension_reason'])),
              ]),
            ],
            if (s(row['stamp_url'] ?? row['school_stamp_url']).isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                l.t('MUHURI', 'STAMP'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.4,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 120,
                  child: AppNetworkImage(
                    s(row['stamp_url'] ?? row['school_stamp_url']),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ],
            if (branches.isNotEmpty) ...[
              const SizedBox(height: 18),
              saTable(context, l.t('Matawi', 'Branches'), [
                for (final b in branches)
                  (
                    s(b['registration_number'] ?? b['schoolID']),
                    s(b['school_name'] ?? b['name']),
                  ),
              ]),
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: name.isEmpty ? l.t('Shule', 'School') : name,
      subtitle: [
        s(row['environment']),
        blocked ? l.t('Imezuiliwa', 'Blocked') : s(row['status']),
      ].where((e) => e.isNotEmpty).join(' · '),
      actions: [
        if (phone.isNotEmpty)
          IconButton(
            tooltip: l.t('Piga simu', 'Call'),
            onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
            icon: const Icon(Icons.call_rounded, color: Colors.white),
          ),
        IconButton(
          tooltip: l.t('Vitendo', 'Actions'),
          onPressed: () async {
            final v = await showSaActionGrid(
              context: context,
              title: l.t('Vitendo', 'Actions'),
              options: [
                if (canEdit)
                  AppPickerOption(
                    id: 'edit',
                    label: l.t('Hariri', 'Edit'),
                    icon: Icons.edit_outlined,
                    iconColor: AppColors.primary,
                  ),
                if (canFeatures)
                  AppPickerOption(
                    id: 'modules',
                    label: l.t('Moduli', 'Modules'),
                    icon: Icons.apps_rounded,
                    iconColor: const Color(0xFF00897B),
                  ),
                AppPickerOption(
                  id: 'logo',
                  label: l.t('Nembo', 'Logo'),
                  icon: Icons.image_outlined,
                ),
                AppPickerOption(
                  id: 'stamp',
                  label: l.t('Muhuri', 'Stamp'),
                  icon: Icons.verified_outlined,
                ),
                AppPickerOption(
                  id: 'signature',
                  label: l.t('Sahihi', 'Signature'),
                  icon: Icons.draw_outlined,
                ),
                if (canBlock)
                  AppPickerOption(
                    id: 'block',
                    label: l.t('Zuia', 'Block'),
                    icon: Icons.block_rounded,
                    iconColor: const Color(0xFFC62828),
                  ),
                if (canUnblock && blocked)
                  AppPickerOption(
                    id: 'unblock',
                    label: l.t('Fungua', 'Unblock'),
                    icon: Icons.lock_open_rounded,
                    iconColor: AppColors.success,
                  ),
                if (canDelete)
                  AppPickerOption(
                    id: 'delete',
                    label: l.t('Futa', 'Delete'),
                    icon: Icons.delete_outline_rounded,
                    iconColor: const Color(0xFFC62828),
                  ),
              ],
            );
            if (!mounted || v == null) return;
            if (v == 'edit') {
              await context.push(
                '/super-admin/schools/${widget.schoolId}/edit',
              );
              if (mounted) _load();
            } else if (v == 'modules') {
              await context.push(
                '/super-admin/schools/${widget.schoolId}/modules',
              );
              if (mounted) _load();
            } else if (v == 'logo') {
              await _pickUpload('logo');
            } else if (v == 'stamp') {
              await _pickUpload('stamp');
            } else if (v == 'signature') {
              await _pickUpload('signature');
            } else if (v == 'block') {
              await _block();
            } else if (v == 'unblock') {
              await _unblock();
            } else if (v == 'delete') {
              await _delete();
            }
          },
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
        ),
      ],
      body: body,
    );
  }
}

class SuperAdminSchoolModulesScreen extends StatefulWidget {
  final int schoolId;
  const SuperAdminSchoolModulesScreen({super.key, required this.schoolId});

  @override
  State<SuperAdminSchoolModulesScreen> createState() =>
      _SuperAdminSchoolModulesScreenState();
}

class _SuperAdminSchoolModulesScreenState
    extends State<SuperAdminSchoolModulesScreen> {
  List<Map<String, dynamic>> _features = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<SuperAdminApi>().schoolFeatures(
        widget.schoolId,
      );
      if (!mounted) return;
      final data = extractSaData(res);
      setState(() {
        _features = asMaps(data['features'] ?? res['features']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (!await confirmAction(
      context,
      sw: 'Hifadhi mabadiliko ya moduli?',
      en: 'Save module changes?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final map = <String, bool>{
        for (final f in _features) s(f['key']): f['enabled'] == true,
      };
      final res = await context.read<SuperAdminApi>().saveSchoolFeatures(
        widget.schoolId,
        map,
      );
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? context.read<LocaleProvider>().t('Imehifadhiwa', 'Saved')
            : s(res['message']),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final f in _features) {
      final g = s(f['group']).isEmpty
          ? l.t('Moduli', 'Modules')
          : s(f['group']);
      groups.putIfAbsent(g, () => []).add(f);
    }

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      final onCount = _features.where((f) => f['enabled'] == true).length;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Material(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.t(
                        '$onCount kati ya ${_features.length} zimewashwa',
                        '$onCount of ${_features.length} on',
                      ),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      for (final f in _features) {
                        f['enabled'] = true;
                      }
                    }),
                    child: Text(l.t('Zote', 'All on')),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      for (final f in _features) {
                        f['enabled'] = false;
                      }
                    }),
                    child: Text(l.t('Zima', 'All off')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (final e in groups.entries) ...[
            Material(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    child: Text(
                      e.key,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: palette.text,
                      ),
                    ),
                  ),
                  for (var i = 0; i < e.value.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: palette.divider),
                    _ModuleRow(
                      label: s(e.value[i]['label']).isEmpty
                          ? s(e.value[i]['key'])
                          : s(e.value[i]['label']),
                      enabled: e.value[i]['enabled'] == true,
                      onChanged: (v) =>
                          setState(() => e.value[i]['enabled'] = v),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Moduli', 'Modules'),
      subtitle: l.t('Gusa kuwasha au kuzima', 'Tap to turn on or off'),
      actions: [
        if (_features.isNotEmpty)
          TextButton(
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
                : Text(
                    l.t('Hifadhi', 'Save'),
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
          ),
      ],
      body: body,
    );
  }
}

class _ModuleRow extends StatelessWidget {
  final String label;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _ModuleRow({
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: () => onChanged(!enabled),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        child: Row(
          children: [
            Icon(
              enabled ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 20,
              color: enabled ? AppColors.primary : palette.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
            ),
            Switch.adaptive(
              value: enabled,
              onChanged: onChanged,
              activeThumbColor: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}
