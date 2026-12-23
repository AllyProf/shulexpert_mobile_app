import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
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

const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _maxBytes = 10 * 1024 * 1024; // 10 MB

String _cleanClassLabel(String raw) {
  final cls = raw.trim();
  if (cls.isEmpty) return cls;
  final parts = cls.split(RegExp(r'\s*[-–]\s*'));
  if (parts.length == 2) {
    final a = parts[0].trim();
    final b = parts[1].trim();
    if (b.toLowerCase().startsWith(a.toLowerCase()) ||
        b.toLowerCase().contains(a.toLowerCase())) {
      return b;
    }
  }
  return cls;
}

String _subjectTitle(Map<String, dynamic> sub) {
  final name = s(sub['subject_name']).isNotEmpty
      ? s(sub['subject_name'])
      : s(sub['subject']);
  var cls = s(sub['class_label']);
  if (cls.isEmpty) {
    cls = [
      s(sub['class_name']),
      s(sub['subclass_name']),
    ].where((e) => e.isNotEmpty).join(' ');
  }
  cls = _cleanClassLabel(cls);
  if (name.isNotEmpty && cls.toLowerCase().startsWith(name.toLowerCase())) {
    final rest =
        cls.substring(name.length).replaceFirst(RegExp(r'^[\s·\-–]+'), '');
    if (rest.isEmpty) return name;
    return '$name · $rest';
  }
  if (name.isEmpty) return cls;
  if (cls.isEmpty) return name;
  return '$name · $cls';
}

int? _classSubjectId(Map<String, dynamic>? m) =>
    asInt(m?['class_subjectID'] ?? m?['class_subject_id']);

int? _packageId(Map<String, dynamic> pkg) =>
    asInt(pkg['home_packageID'] ?? pkg['id']);

String _packageTitle(Map<String, dynamic> pkg) {
  // Never show raw upload filename in the list — holiday / custom title only.
  final holiday = s(pkg['holiday_name']);
  if (holiday.isNotEmpty) return holiday;
  final t = s(pkg['title']);
  final file = s(pkg['original_filename']);
  if (t.isNotEmpty && t != file) return t;
  final subject = s(pkg['_subject_label']);
  if (subject.isNotEmpty) return subject;
  return 'Package';
}

String _packageSubtitle(Map<String, dynamic> pkg) {
  final subject = s(pkg['_subject_label']);
  final holiday = s(pkg['holiday_name']);
  final title = _packageTitle(pkg);
  if (title == holiday) return subject;
  return [
    if (subject.isNotEmpty) subject,
    if (holiday.isNotEmpty && holiday != title) holiday,
  ].join(' · ');
}

/// Home Package — clean uploaded list; subject is chosen only on upload.
class TeacherHomePackagesScreen extends StatefulWidget {
  const TeacherHomePackagesScreen({super.key});

  @override
  State<TeacherHomePackagesScreen> createState() =>
      _TeacherHomePackagesScreenState();
}

class _TeacherHomePackagesScreenState extends State<TeacherHomePackagesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _subjects = const [];
  List<Map<String, dynamic>> _packages = const [];
  bool _searchOpen = false;
  String _query = '';
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _query = '';
        _searchCtrl.clear();
      }
    });
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _packages;
    return _packages.where((p) {
      final hay = [
        _packageTitle(p),
        _packageSubtitle(p),
        s(p['holiday_name']),
        s(p['_subject_label']),
        s(p['title']),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<TeacherApi>();
      final res = await api.homePackageSubjects();
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final subjects = asMaps(data['subjects']).isNotEmpty
          ? asMaps(data['subjects'])
          : asMaps(res['subjects']);

      final rows = await Future.wait(
        subjects.map((sub) async {
          final id = _classSubjectId(sub);
          if (id == null) return <Map<String, dynamic>>[];
          try {
            final pr = await api.homePackages(id);
            if (pr['success'] == false) return <Map<String, dynamic>>[];
            final pdata = asMap(pr['data'] ?? pr);
            final list = asMaps(pdata['packages']).isNotEmpty
                ? asMaps(pdata['packages'])
                : asMaps(pr['packages']);
            return [
              for (final p in list)
                {
                  ...p,
                  '_subject': sub,
                  '_subject_label': _subjectTitle(sub),
                },
            ];
          } catch (_) {
            return <Map<String, dynamic>>[];
          }
        }),
      );

      final flat = <Map<String, dynamic>>[
        for (final chunk in rows) ...chunk,
      ];
      // Newest first when created_at is present.
      flat.sort((a, b) {
        final aa = s(a['created_at']);
        final bb = s(b['created_at']);
        return bb.compareTo(aa);
      });

      if (!mounted) return;
      setState(() {
        _subjects = subjects;
        _packages = flat;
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

  Future<void> _openUpload({Map<String, dynamic>? existing}) async {
    final l = context.read<LocaleProvider>();
    if (_subjects.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna masomo.', 'No subjects available.'),
        error: true,
      );
      return;
    }
    final msg = await showHomePackageUploadSheet(
      context: context,
      subjects: _subjects,
      existing: existing,
    );
    if (!mounted) return;
    if (msg != null && msg.isNotEmpty) {
      showAppToast(context, msg);
      await _reload();
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> pkg) async {
    final l = context.read<LocaleProvider>();
    final id = _packageId(pkg);
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('Futa package?', 'Delete package?')),
        content: Text(
          _packageTitle(pkg).isEmpty
              ? l.t('Hatua hii haiwezi kutenduliwa.', 'This cannot be undone.')
              : _packageTitle(pkg),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('Ghairi', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('Futa', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await context.read<TeacherApi>().deleteHomePackage(id);
      if (!mounted) return;
      showAppToast(context, resultMessage(res, l.t('Imefutwa', 'Deleted')));
      await _reload();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _packageActions(Map<String, dynamic> pkg) async {
    final l = context.read<LocaleProvider>();
    final id = _packageId(pkg);
    if (id == null) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).padding.bottom;
        final palette = context.palette;
        return Container(
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Text(
                  _packageTitle(pkg).toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: palette.muted,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: const Icon(Icons.visibility_rounded),
                title: Text(l.t('Angalia', 'View')),
                onTap: () => Navigator.pop(ctx, 'view'),
              ),
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: Text(l.t('Pakua', 'Download')),
                onTap: () => Navigator.pop(ctx, 'download'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: Text(l.t('Hariri', 'Edit')),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.error,
                ),
                title: Text(
                  l.t('Futa', 'Delete'),
                  style: const TextStyle(color: AppColors.error),
                ),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'view':
        viewFileInApp(
          context,
          '/home-packages/$id/view',
          title: _packageTitle(pkg),
          filename: s(pkg['original_filename']).isEmpty
              ? 'package'
              : s(pkg['original_filename']),
        );
      case 'download':
        downloadAndOpen(
          context,
          '/home-packages/$id/download',
          filename: s(pkg['original_filename']).isEmpty
              ? 'package'
              : s(pkg['original_filename']),
        );
      case 'edit':
        await _openUpload(existing: pkg);
      case 'delete':
        await _confirmDelete(pkg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final filtered = _filtered;

    Widget listBody;
    if (_loading) {
      listBody = const SkeletonList();
    } else if (_error != null && _packages.isEmpty) {
      listBody = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _reload,
      );
    } else if (_packages.isEmpty) {
      listBody = AppEmptyState(
        title: l.t('Hakuna packages', 'No packages yet'),
        subtitle: l.t(
          'Pakia faili ya likizo kwa somo lako.',
          'Upload a holiday package for your subject.',
        ),
        actionLabel: l.t('Pakia', 'Upload'),
        onAction: () => _openUpload(),
      );
    } else if (filtered.isEmpty) {
      listBody = AppEmptyState(
        title: l.t('Hakuna matokeo', 'No matches'),
        subtitle: l.t(
          'Jaribu neno lingine la kutafuta.',
          'Try a different search term.',
        ),
      );
    } else {
      listBody = RefreshIndicator(
        onRefresh: _reload,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          itemCount: filtered.length,
          itemBuilder: (context, i) {
            final p = filtered[i];
            return Padding(
              padding:
                  EdgeInsets.only(bottom: i == filtered.length - 1 ? 0 : 10),
              child: _PackageCard(
                title: _packageTitle(p),
                subtitle: _packageSubtitle(p),
                status: l.t('Inapatikana', 'Available'),
                onMenu: () => _packageActions(p),
              ),
            );
          },
        ),
      );
    }

    final body = Column(
      children: [
        if (_searchOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l.t(
                  'Tafuta somo au likizo…',
                  'Search subject or holiday…',
                ),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.clear_rounded),
                      ),
                filled: true,
                fillColor: palette.chip,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        Expanded(child: listBody),
      ],
    );

    return AppScreenScaffold(
      title: l.t('Home Package', 'Home Package'),
      subtitle: l.t('Vifurushi vilivyopakiwa', 'Uploaded packages'),
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: _packages.isEmpty && !_searchOpen ? null : _toggleSearch,
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : () => _openUpload(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.upload_file_rounded, color: Colors.white),
        label: Text(
          l.t('Pakia', 'Upload'),
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      body: body,
    );
  }
}

/// Staff-style card: icon tile, title, grey details, green status, ⋮ menu.
class _PackageCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String status;
  final VoidCallback onMenu;

  const _PackageCard({
    required this.title,
    required this.subtitle,
    required this.status,
    required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      onTap: onMenu,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border, width: 0.8),
          boxShadow: palette.isDark
              ? const []
              : const [
                  BoxShadow(
                    color: Color(0x0A101828),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.folder_rounded,
                color: _orange,
                size: 22,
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
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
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
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                        height: 1.2,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 14,
                        color: _green,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _green,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onMenu,
              icon: const Icon(Icons.more_vert_rounded),
              color: palette.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Upload form — same pattern as Send Feedback (`showFormSheet` + pickers).
Future<String?> showHomePackageUploadSheet({
  required BuildContext context,
  required List<Map<String, dynamic>> subjects,
  Map<String, dynamic>? existing,
}) async {
  final l = context.read<LocaleProvider>();
  final api = context.read<TeacherApi>();
  final editing = existing != null;
  final titleCtrl = TextEditingController(
    text: editing ? s(existing['title']) : '',
  );

  Map<String, dynamic>? subject;
  if (editing) {
    final attached = existing['_subject'];
    if (attached is Map) {
      subject = attached.cast<String, dynamic>();
    } else {
      final want = asInt(
        existing['class_subjectID'] ?? existing['class_subject_id'],
      );
      for (final sub in subjects) {
        if (_classSubjectId(sub) == want) {
          subject = sub;
          break;
        }
      }
    }
  }

  Map<String, dynamic>? holiday;
  List<Map<String, dynamic>> holidays = const [];
  PlatformFile? file;
  String? fileError;
  var loadingHolidays = false;

  Future<List<Map<String, dynamic>>> fetchHolidays(int classSubjectId) async {
    final res = await api.homePackageHolidays(classSubjectId);
    if (res['success'] == false) {
      throw FormError(
        s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
      );
    }
    final data = asMap(res['data'] ?? res);
    return asMaps(data['holidays']).isNotEmpty
        ? asMaps(data['holidays'])
        : asMaps(res['holidays']);
  }

  Future<void> loadHolidays(
    StateSetter set,
    Map<String, dynamic> sub, {
    bool clearHoliday = true,
  }) async {
    final id = _classSubjectId(sub);
    if (id == null) return;
    set(() {
      loadingHolidays = true;
      holidays = const [];
      if (clearHoliday) holiday = null;
      fileError = null;
    });
    try {
      final list = await fetchHolidays(id);
      Map<String, dynamic>? selected = clearHoliday ? null : holiday;
      if (editing && selected == null) {
        final want = asInt(existing['holidayID']);
        for (final h in list) {
          if (asInt(h['holidayID']) == want) {
            selected = h;
            break;
          }
        }
      }
      set(() {
        holidays = list;
        holiday = selected;
        loadingHolidays = false;
      });
    } catch (e) {
      set(() {
        holidays = const [];
        loadingHolidays = false;
        fileError = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  // Prefill holidays when editing an existing package.
  if (editing && subject != null) {
    final id = _classSubjectId(subject);
    if (id != null) {
      try {
        holidays = await fetchHolidays(id);
        final want = asInt(existing['holidayID']);
        for (final h in holidays) {
          if (asInt(h['holidayID']) == want) {
            holiday = h;
            break;
          }
        }
      } catch (_) {}
    }
  }

  if (!context.mounted) {
    titleCtrl.dispose();
    return null;
  }

  final result = await showFormSheet(
    context: context,
    title: editing
        ? l.t('Hariri package', 'Edit package')
        : l.t('Pakia package', 'Upload package'),
    submitLabel: l.t('Hifadhi', 'Save'),
    fields: (ctx, set) => [
      AppSheetField(
        label: l.t('Somo', 'Subject'),
        value: () {
          final sub = subject;
          return sub == null ? null : _subjectTitle(sub);
        }(),
        placeholder: l.t('Chagua somo', 'Select subject'),
        onTap: () async {
          final p = await pickFromSheet(
            context: ctx,
            title: l.t('Chagua somo', 'Select subject'),
            options: [
              for (final sub in subjects)
                AppPickerOption(
                  id: '${_classSubjectId(sub) ?? ''}',
                  label: _subjectTitle(sub),
                  icon: Icons.menu_book_rounded,
                  iconColor: _orange,
                ),
            ],
          );
          if (p == null || p.id.isEmpty) return;
          final id = int.tryParse(p.id);
          for (final sub in subjects) {
            if (_classSubjectId(sub) == id) {
              set(() {
                subject = sub;
                holiday = null;
                file = null;
                fileError = null;
              });
              await loadHolidays(set, sub);
              return;
            }
          }
        },
      ),
      if (subject != null && loadingHolidays)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text(
                l.t('Inapakia likizo…', 'Loading holidays…'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  color: ctx.palette.muted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        )
      else if (subject != null)
        AppSheetField(
          label: l.t('Likizo', 'Holiday'),
          value: holiday == null ? null : s(holiday!['holiday_name']),
          placeholder: l.t('Chagua likizo', 'Pick holiday'),
          onTap: () async {
            final options = editing
                ? holidays
                : holidays.where((h) => h['has_package'] != true).toList();
            if (options.isEmpty) {
              showAppToast(
                ctx,
                editing
                    ? l.t('Hakuna likizo.', 'No holidays.')
                    : l.t(
                        'Kila likizo ina package tayari.',
                        'Every holiday already has a package.',
                      ),
                error: true,
              );
              return;
            }
            final p = await pickFromSheet(
              context: ctx,
              title: l.t('Chagua likizo', 'Pick holiday'),
              options: [
                for (final h in options)
                  AppPickerOption(
                    id: '${asInt(h['holidayID']) ?? ''}',
                    label: s(h['holiday_name']),
                    subtitle: [
                      if (s(h['start_date']).isNotEmpty) s(h['start_date']),
                      if (s(h['end_date']).isNotEmpty) s(h['end_date']),
                    ].where((e) => e.isNotEmpty).join(' – '),
                    icon: Icons.beach_access_rounded,
                    iconColor: _orange,
                  ),
              ],
            );
            if (p == null || p.id.isEmpty) return;
            final id = int.tryParse(p.id);
            for (final h in holidays) {
              if (asInt(h['holidayID']) == id) {
                set(() {
                  holiday = h;
                  file = null;
                  fileError = null;
                });
                return;
              }
            }
          },
        ),
      if (holiday != null) ...[
        BoardTextField(
          label: l.t('Kichwa (si lazima)', 'Title (optional)'),
          controller: titleCtrl,
        ),
        AppSheetField(
          label: editing
              ? l.t('Faili (si lazima)', 'File (optional)')
              : l.t('Faili', 'File'),
          value: file?.name ??
              (editing && s(existing['original_filename']).isNotEmpty
                  ? s(existing['original_filename'])
                  : null),
          placeholder: l.t(
            'PDF / DOC / DOCX · max 10 MB',
            'PDF / DOC / DOCX · max 10 MB',
          ),
          icon: Icons.attach_file_rounded,
          onTap: () async {
            final result = await FilePicker.platform.pickFiles(
              type: FileType.custom,
              allowedExtensions: const ['pdf', 'doc', 'docx'],
              withData: false,
            );
            if (result == null || result.files.isEmpty) return;
            final picked = result.files.first;
            if (picked.size <= 0) {
              set(() {
                file = null;
                fileError = l.t('Faili si sahihi.', 'Invalid file.');
              });
              return;
            }
            if (picked.size > _maxBytes) {
              final mb = (picked.size / (1024 * 1024)).toStringAsFixed(1);
              set(() {
                file = null;
                fileError = l.t(
                  'Faili ni kubwa ($mb MB). Max ni 10 MB.',
                  'File is too large ($mb MB). Max is 10 MB.',
                );
              });
              return;
            }
            final ext = (picked.extension ?? '').toLowerCase();
            if (!const {'pdf', 'doc', 'docx'}.contains(ext)) {
              set(() {
                file = null;
                fileError = l.t(
                  'Ruhusiwa: PDF, DOC, DOCX tu.',
                  'Only PDF, DOC, DOCX allowed.',
                );
              });
              return;
            }
            set(() {
              file = picked;
              fileError = null;
            });
          },
        ),
        if (fileError != null)
          Text(
            fileError!,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              color: AppColors.error,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        if (file != null && fileError == null)
          Text(
            l.t(
              'Ukubwa: ${(file!.size / (1024 * 1024)).toStringAsFixed(2)} MB',
              'Size: ${(file!.size / (1024 * 1024)).toStringAsFixed(2)} MB',
            ),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              color: ctx.palette.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    ],
    onSubmit: () async {
      final classSubjectId = _classSubjectId(subject);
      final holidayId = asInt(holiday?['holidayID']);
      if (classSubjectId == null) {
        throw FormError(l.t('Chagua somo.', 'Select a subject.'));
      }
      if (holidayId == null) {
        throw FormError(l.t('Chagua likizo.', 'Pick a holiday.'));
      }
      if (fileError != null) throw FormError(fileError!);
      if (!editing && (file?.path == null || file!.path!.isEmpty)) {
        throw FormError(l.t('Chagua faili.', 'Pick a file.'));
      }

      http.MultipartFile? mp;
      if (file?.path != null && file!.path!.isNotEmpty) {
        mp = await http.MultipartFile.fromPath(
          'file',
          file!.path!,
          filename: file!.name,
        );
      }

      final Map<String, dynamic> res;
      if (editing) {
        final id = _packageId(existing);
        if (id == null) throw const FormError('Invalid package');
        res = await api.updateHomePackage(
          homePackageId: id,
          classSubjectId: classSubjectId,
          holidayId: holidayId,
          title: titleCtrl.text.trim(),
          file: mp,
        );
      } else {
        res = await api.uploadHomePackage(
          classSubjectId: classSubjectId,
          holidayId: holidayId,
          title: titleCtrl.text.trim(),
          file: mp!,
        );
      }
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      return resultMessage(
        res,
        editing ? l.t('Imeboreshwa', 'Updated') : l.t('Imehifadhiwa', 'Saved'),
      );
    },
  );

  // Dispose after the sheet (and its TextField) are fully torn down.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    titleCtrl.dispose();
  });
  return result;
}
