import 'dart:io';

import 'package:file_picker/file_picker.dart';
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
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_my_class_detail_screens.dart';

const _green = Color(0xFF2E7D32);

/// Hidden from Manage (not needed on mobile).
const _hiddenActions = {
  'fingerprint_attendance',
  'system_attendance',
  'quick_template',
  'quick_import',
};

/// My Class — list → Manage bottom sheet → action screens.
class TeacherMyClassScreen extends StatefulWidget {
  const TeacherMyClassScreen({super.key});

  @override
  State<TeacherMyClassScreen> createState() => _TeacherMyClassScreenState();
}

class _TeacherMyClassScreenState extends State<TeacherMyClassScreen> {
  bool _loading = true;
  bool _coordinator = false;
  String? _error;
  String _year = '';
  List<Map<String, dynamic>> _classes = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String _headerSubtitle(LocaleProvider l) {
    final role = _coordinator
        ? l.t('Mratibu', 'Coordinator')
        : l.t('Mwalimu wa darasa', 'Class teacher');
    return _year.isEmpty ? role : '$role · $_year';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().myClass(
            coordinator: _coordinator,
          );
      if (!mounted) return;
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final raw = data['classes'] ?? res['classes'];
      final list = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final e in raw) {
          if (e is Map) list.add(e.cast<String, dynamic>());
        }
      }
      setState(() {
        _loading = false;
        _year = s(data['academic_year_label'] ?? res['academic_year_label']);
        _classes = list;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
        _classes = const [];
      });
    }
  }

  Future<void> _manage(Map<String, dynamic> item) async {
    final l = context.read<LocaleProvider>();
    final role = s(item['role']);
    final isCoord = role == 'coordinator' || _coordinator;
    final subclassId = asInt(item['subclassID']);
    final classId = asInt(item['classID']);
    final title = s(item['display_name']).isNotEmpty
        ? s(item['display_name'])
        : [
            s(item['class_name']),
            s(item['subclass_name']),
          ].where((e) => e.isNotEmpty).join(' ');

    Map<String, dynamic> hub;
    Map<String, dynamic> signature = const {};
    try {
      final res = await context.read<TeacherApi>().myClassManage(
            subclassId: subclassId,
            classId: classId,
            coordinator: isCoord,
          );
      if (!mounted) return;
      hub = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      signature =
          (hub['signature'] as Map?)?.cast<String, dynamic>() ??
          (res['signature'] as Map?)?.cast<String, dynamic>() ??
          {};
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
      return;
    }

    final actions = <Map<String, dynamic>>[];
    final raw = hub['actions'];
    if (raw is List) {
      for (final e in raw) {
        if (e is! Map) continue;
        final m = e.cast<String, dynamic>();
        final key = s(m['key']);
        if (_hiddenActions.contains(key) || m['available'] == false) continue;
        actions.add(m);
      }
    }
    if (actions.isEmpty) {
      showAppToast(context, l.t('Hakuna vitendo', 'No actions'), animate: false);
      return;
    }

    final pick = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        final maxH = MediaQuery.sizeOf(ctx).height * 0.7;
        final palette = ctx.palette;
        return SafeArea(
          child: Material(
            color: palette.card,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(22)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: Padding(
                padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + pad),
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
                        (title.isEmpty ? l.t('Simamia', 'Manage') : title)
                            .toUpperCase(),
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
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: actions.length,
                        itemBuilder: (_, i) {
                          final a = actions[i];
                          return ListTile(
                            leading: Icon(_iconFor(s(a['key']))),
                            title: Text(
                              s(a['label']).isEmpty
                                  ? s(a['key']).replaceAll('_', ' ')
                                  : s(a['label']),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onTap: () => Navigator.pop(ctx, a),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted || pick == null) return;
    await _runAction(
      pick,
      subclassId: subclassId,
      classId: classId,
      coordinator: isCoord,
      classTitle: title,
      signature: signature,
    );
  }

  IconData _iconFor(String key) {
    switch (key) {
      case 'quick_registration':
        return Icons.person_add_alt_1_rounded;
      case 'enroll_student':
      case 'enroll':
        return Icons.how_to_reg_rounded;
      case 'view_students':
        return Icons.groups_rounded;
      case 'view_parents':
        return Icons.family_restroom_rounded;
      case 'view_results':
        return Icons.assessment_rounded;
      case 'send_attendance_sms':
      case 'attendance_sms':
        return Icons.sms_rounded;
      case 'subject_management':
        return Icons.menu_book_rounded;
      case 'teacher_signature':
        return Icons.draw_rounded;
      default:
        return Icons.widgets_rounded;
    }
  }

  Future<void> _runAction(
    Map<String, dynamic> action, {
    required int? subclassId,
    required int? classId,
    required bool coordinator,
    required String classTitle,
    required Map<String, dynamic> signature,
  }) async {
    final l = context.read<LocaleProvider>();
    final key = s(action['key']);

    switch (key) {
      case 'quick_registration':
        if (subclassId != null) await _quickRegister(subclassId);
        break;
      case 'enroll_student':
      case 'enroll':
        if (subclassId != null) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TeacherMyClassEnrollScreen(
                subclassId: subclassId,
                classTitle: classTitle,
              ),
            ),
          );
        }
        break;
      case 'view_students':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TeacherMyClassStudentsScreen(
              subclassId: subclassId,
              classId: classId,
              coordinator: coordinator,
            ),
          ),
        );
        break;
      case 'view_parents':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TeacherMyClassParentsScreen(
              subclassId: subclassId,
              classId: classId,
              coordinator: coordinator,
            ),
          ),
        );
        break;
      case 'view_results':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TeacherMyClassResultsScreen(
              subclassId: subclassId,
              classId: classId,
              coordinator: coordinator,
              classTitle: classTitle,
            ),
          ),
        );
        break;
      case 'send_attendance_sms':
      case 'attendance_sms':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TeacherMyClassAttendanceSmsScreen(
              subclassId: subclassId,
              classId: classId,
              coordinator: coordinator,
              classTitle: classTitle,
            ),
          ),
        );
        break;
      case 'subject_management':
        if (subclassId != null) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  TeacherMyClassSubjectsScreen(subclassId: subclassId),
            ),
          );
        }
        break;
      case 'teacher_signature':
        await _signatureSheet(signature);
        break;
      default:
        showAppToast(context, l.t('Haipatikani', 'Not available'), animate: false);
    }
  }

  Future<void> _quickRegister(int subclassId) async {
    final l = context.read<LocaleProvider>();
    final nameCtrl = TextEditingController();
    final admCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    var gender = 'M';

    try {
      final msg = await showFormSheet(
        context: context,
        title: l.t('Usajili wa haraka', 'Quick Registration'),
        submitLabel: l.t('Sajili', 'Register'),
        fields: (ctx, set) => [
          BoardTextField(
            label: l.t('Jina kamili', 'Full name'),
            controller: nameCtrl,
          ),
          AppSheetField(
            label: l.t('Jinsia', 'Gender'),
            value: gender == 'F'
                ? l.t('Msichana', 'Female')
                : l.t('Mvulana', 'Male'),
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () async {
              final p = await pickFromSheet(
                context: ctx,
                title: l.t('Jinsia', 'Gender'),
                options: [
                  AppPickerOption(
                    id: 'M',
                    label: l.t('Mvulana', 'Male'),
                    icon: Icons.male_rounded,
                  ),
                  AppPickerOption(
                    id: 'F',
                    label: l.t('Msichana', 'Female'),
                    icon: Icons.female_rounded,
                  ),
                ],
              );
              if (p != null) set(() => gender = p.id);
            },
          ),
          BoardTextField(
            label: l.t('Namba ya usajili', 'Admission no.'),
            controller: admCtrl,
          ),
          BoardTextField(
            label: l.t('Simu', 'Phone'),
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
          ),
        ],
        onSubmit: () async {
          final name = nameCtrl.text.trim();
          if (name.isEmpty) {
            throw FormError(l.t('Weka jina kamili', 'Enter full name'));
          }
          final res = await context.read<TeacherApi>().myClassQuickRegister({
            'subclassID': subclassId,
            'full_name': name,
            'gender': gender,
            if (admCtrl.text.trim().isNotEmpty)
              'admission_number': admCtrl.text.trim(),
            if (phoneCtrl.text.trim().isNotEmpty)
              'phone': phoneCtrl.text.trim(),
          });
          return s(res['message']).isEmpty
              ? l.t('Imesajiliwa', 'Registered')
              : s(res['message']);
        },
      );
      if (mounted && msg != null) showAppToast(context, msg);
    } finally {
      // Defer dispose until the sheet route has fully torn down
      // (avoids InheritedWidget `_dependents.isEmpty` crash).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        nameCtrl.dispose();
        admCtrl.dispose();
        phoneCtrl.dispose();
      });
    }
  }

  Future<void> _signatureSheet(Map<String, dynamic> signature) async {
    final l = context.read<LocaleProvider>();
    final has = signature['has_signature'] == true;
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pad = MediaQuery.paddingOf(ctx).bottom;
        final palette = ctx.palette;
        return Material(
          color: palette.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + pad),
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
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.upload_rounded),
                  title: Text(l.t('Pakia sahihi', 'Upload signature')),
                  onTap: () => Navigator.pop(ctx, 'upload'),
                ),
                if (has)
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
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == 'upload') {
      final pick = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'gif', 'webp', 'svg'],
      );
      final path = pick?.files.single.path;
      if (path == null || !mounted) return;
      if (File(path).lengthSync() > 5 * 1024 * 1024) {
        showAppToast(
          context,
          l.t('Faili ni kubwa (max 5MB)', 'File too large (max 5MB)'),
          error: true,
        );
        return;
      }
      try {
        await context.read<TeacherApi>().uploadSignature(path);
        if (!mounted) return;
        showAppToast(context, l.t('Imehifadhiwa', 'Saved'));
      } catch (e) {
        if (!mounted) return;
        showAppToast(context, friendlyError(e), error: true);
      }
    } else if (action == 'delete') {
      try {
        await context.read<TeacherApi>().deleteSignature();
        if (!mounted) return;
        showAppToast(context, l.t('Imefutwa', 'Deleted'));
      } catch (e) {
        if (!mounted) return;
        showAppToast(context, friendlyError(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null && _classes.isEmpty) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_classes.isEmpty) {
      body = AppEmptyState(title: l.t('Huna darasa', 'No assigned class'));
    } else {
      body = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _classes.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final item = _classes[i];
          final name = s(item['display_name']).isNotEmpty
              ? s(item['display_name'])
              : [
                  s(item['class_name']),
                  s(item['subclass_name']),
                ].where((e) => e.isNotEmpty).join(' ');
          final students = asInt(item['student_count']) ?? 0;
          final absent = asInt(
                item['absent_today'] ??
                    item['absentees'] ??
                    item['absent_count'],
              ) ??
              0;
          final unpaid = asInt(
                item['unpaid_fees'] ??
                    item['debtors'] ??
                    item['fee_defaulters'] ??
                    item['unpaid_count'],
              ) ??
              0;
          final notes = asInt(
                item['behaviour_notes'] ??
                    item['black_book'] ??
                    item['character_notes'] ??
                    item['discipline_count'],
              ) ??
              0;
          return _SimpleCard(
            leading: Icons.class_rounded,
            color: _green,
            title: name.isEmpty ? l.t('Darasa', 'Class') : name,
            subtitle: l.t('$students wanafunzi', '$students students'),
            radar: _ClassRadar(
              absent: absent,
              unpaid: unpaid,
              notes: notes,
            ),
            trailing: Text(
              l.t('Simamia', 'Manage'),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppColors.primary,
              ),
            ),
            onTap: () => _manage(item),
          );
        },
      );
    }

    return AppScreenScaffold(
      title: l.t('Darasa langu', 'My class'),
      subtitle: _headerSubtitle(l),
      actions: [
        TextButton(
          onPressed: () {
            setState(() => _coordinator = !_coordinator);
            _load();
          },
          child: Text(
            _coordinator
                ? l.t('Darasa', 'Class')
                : l.t('Mratibu', 'Coordinator'),
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontSize: 13,
            ),
          ),
        ),
      ],
      body: ColoredBox(
        color: palette.page,
        child: RefreshIndicator(onRefresh: _load, child: body),
      ),
    );
  }
}

/// Router stub (manage is a bottom sheet now).
class TeacherMyClassManageScreen extends StatelessWidget {
  final int? subclassId;
  final int? classId;
  final bool coordinator;
  final String title;

  const TeacherMyClassManageScreen({
    super.key,
    this.subclassId,
    this.classId,
    this.coordinator = false,
    this.title = '',
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: title.isEmpty ? l.t('Darasa langu', 'My class') : title,
      body: AppEmptyState(
        title: l.t('Gusa Simamia kwenye orodha', 'Tap Manage on the list'),
        actionLabel: l.t('Rudi', 'Back'),
        onAction: () => Navigator.pop(context),
      ),
    );
  }
}

// ---- shared simple card (no AppListCard / Pressable quirks) ---------------

class _ClassRadar extends StatelessWidget {
  final int absent;
  final int unpaid;
  final int notes;

  const _ClassRadar({
    required this.absent,
    required this.unpaid,
    required this.notes,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    Widget chip(Color color, IconData icon, String label) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          chip(
            const Color(0xFFC62828),
            Icons.person_off_rounded,
            l.t('Hawapo $absent', '$absent absent'),
          ),
          chip(
            const Color(0xFFEF6C00),
            Icons.payments_rounded,
            l.t('Deni $unpaid', '$unpaid unpaid'),
          ),
          chip(
            const Color(0xFF6A1B9A),
            Icons.menu_book_rounded,
            l.t('Tabia $notes', '$notes notes'),
          ),
        ],
      ),
    );
  }
}

class _SimpleCard extends StatelessWidget {
  final IconData leading;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? radar;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SimpleCard({
    required this.leading,
    required this.color,
    required this.title,
    this.subtitle,
    this.radar,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(leading, color: color, size: 22),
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
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: palette.text,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          color: palette.muted,
                        ),
                      ),
                    ],
                    if (radar != null) radar!,
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

