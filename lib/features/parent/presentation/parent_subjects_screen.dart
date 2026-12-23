import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import '../../../core/api/api_exception.dart';

import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../auth/data/auth_provider.dart';
import '../data/parent_api.dart';

class ParentSubjectsScreen extends StatefulWidget {
  const ParentSubjectsScreen({super.key});

  @override
  State<ParentSubjectsScreen> createState() => _ParentSubjectsScreenState();
}

class _ParentSubjectsScreenState extends State<ParentSubjectsScreen> {
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _subjects = const [];
  Map<String, dynamic>? _child;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth = context.read<AuthProvider>();
      if (auth.children.isNotEmpty) {
        _child = auth.children.firstWhere(
          (c) => '${c['studentID']}' == '${auth.selectedStudentId}',
          orElse: () => auth.children.first,
        );
        await _load();
      }
    });
  }

  Future<void> _load() async {
    final studentId = int.tryParse('${_child?['studentID']}');
    if (studentId == null) {
      setState(() {
        _loading = false;
        _error = 'No child selected';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().subjects(studentId);
      final list = res['subjects'];
      if (!mounted) return;
      setState(() {
        _subjects = list is List
            ? list
                  .whereType<Map>()
                  .map((e) => e.cast<String, dynamic>())
                  .toList()
            : const [];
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
    final child = children.firstWhere((c) => '${c['studentID']}' == picked.id);
    if (!mounted) return;
    await context.read<AuthProvider>().setSelectedChild(child);
    if (!mounted) return;
    setState(() => _child = child);
    await _load();
  }

  Future<void> _toggle(Map<String, dynamic> subject) async {
    final studentId = int.tryParse('${_child?['studentID']}');
    final classSubjectId = int.tryParse('${subject['class_subjectID']}');
    if (studentId == null || classSubjectId == null) return;
    final optional = '${subject['student_status']}' == 'Optional';
    if (!optional) return;
    final elected = subject['is_elected'] == true;
    try {
      final api = context.read<ParentApi>();
      final res = elected
          ? await api.deselectSubject(
              studentId: studentId,
              classSubjectId: classSubjectId,
            )
          : await api.electSubject(
              studentId: studentId,
              classSubjectId: classSubjectId,
            );
      if (!mounted) return;
      showAppToast(context, '${res['success'] ?? res['message'] ?? 'OK'}');
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: locale.t('Masomo', 'Subjects'),
      subtitle: locale.t('Chagua / ondoa hiari', 'Elect / deselect optional'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: AppSheetField(
              label: locale.t('Mtoto', 'Child'),
              value: _child == null ? null : '${_child?['full_name']}',
              placeholder: locale.t('Chagua mtoto', 'Choose child'),
              onTap: () => _pickChild(locale),
            ),
          ),
          Expanded(
            child: _loading
                ? const SkeletonList()
                : _error != null
                ? AppEmptyState(title: _error!, imageHeight: 200)
                : _subjects.isEmpty
                ? AppEmptyState(
                    title: locale.t('Hakuna masomo', 'No subjects'),
                    subtitle: locale.t(
                      'Masomo ya mtoto yataonekana hapa.',
                      'This child’s subjects will appear here.',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    itemCount: _subjects.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final s = _subjects[i];
                      final optional = '${s['student_status']}' == 'Optional';
                      final elected = s['is_elected'] == true;
                      return AppListCard(
                        icon: Icons.menu_book_rounded,
                        iconColor: const Color(0xFF7E57C2),
                        title: '${s['subject_name'] ?? ''}',
                        category:
                            '${s['teacher_name'] ?? s['subject_code'] ?? ''}',
                        meta:
                            '${s['elected_count'] ?? 0}/${s['total_students'] ?? 0}',
                        status: elected
                            ? locale.t('Imechaguliwa', 'Elected')
                            : (optional
                                  ? locale.t('Hiari', 'Optional')
                                  : locale.t('Lazima', 'Required')),
                        statusColor: elected
                            ? AppColors.success
                            : AppColors.primary,
                        trailing: optional
                            ? (elected
                                  ? locale.t('Ondoa', 'Remove')
                                  : locale.t('Chagua', 'Elect'))
                            : null,
                        onTap: optional ? () => _toggle(s) : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
