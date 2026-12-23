import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
import 'teacher_kit.dart';


/// Report Student — `GET /black-book/report-form` + search/submit/my reports.
class TeacherBlackBookReportScreen extends StatefulWidget {
  final bool embedded;
  const TeacherBlackBookReportScreen({super.key, this.embedded = false});

  @override
  State<TeacherBlackBookReportScreen> createState() =>
      _TeacherBlackBookReportScreenState();
}

class _TeacherBlackBookReportScreenState
    extends State<TeacherBlackBookReportScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _reports = const [];
  bool _loading = true;
  String? _error;
  bool _smsDefault = false;
  String _tab = 'all';
  TabController? _tabs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        '/black-book/report-form',
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final tabs = asMaps(data['tabs']);
      _tabs?.dispose();
      _tabs = TabController(
        length: tabs.isEmpty ? 1 : tabs.length,
        vsync: this,
      );
      _tabs!.addListener(() {
        if (_tabs!.indexIsChanging) return;
        final t = tabs.isEmpty ? null : tabs[_tabs!.index];
        setState(() => _tab = s(t?['key']).isEmpty ? 'all' : s(t?['key']));
      });
      setState(() {
        _data = data;
        _reports = asMaps(data['my_reports']);
        _smsDefault = data['parent_sms_default'] == true;
        _loading = false;
        _error = null;
        _tab = tabs.isEmpty ? 'all' : s(tabs.first['key']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _refreshReports({String? status}) async {
    try {
      final res = await context.read<TeacherApi>().page(
        '/black-book/reports',
        query: {
          'mine': 1,
          if (status != null && status.isNotEmpty) 'status': status,
        },
      );
      if (!mounted) return;
      setState(() {
        _reports = asMaps(res['reports'] ?? res['data'] ?? res);
      });
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_tab == 'all' || _tab.isEmpty) return _reports;
    return _reports.where((r) => s(r['status']) == _tab).toList();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return const Color(0xFFEF6C00);
      case 'viewed':
        return const Color(0xFF1565C0);
      case 'monitored':
        return const Color(0xFF7E57C2);
      case 'resolved':
        return const Color(0xFF2E7D32);
      default:
        return context.palette.muted;
    }
  }

  Future<Map<String, dynamic>?> _searchStudent() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final rules = asMap(_data?['form_rules']);
    final minLen = asInt(rules['student_search_min']) ?? 2;
    final cache = <String, Map<String, dynamic>>{};

    final pick = await showAsyncSearchPickerSheet(
      context: context,
      title: l.t('Chagua mwanafunzi', 'Choose student'),
      searchHint: l.t('Jina au namba ya usajili', 'Name or admission no.'),
      minChars: minLen,
      emptyHint: l.t(
        'Andika angalau herufi $minLen',
        'Type at least $minLen characters',
      ),
      onSearch: (q) async {
        try {
          final res = await api.page(
            '/black-book/students/search',
            query: {'search': q, 'for_report': 1},
          );
          final list = asMaps(res['students'] ?? res['data'] ?? res)
              .where((st) => st['can_report'] != false)
              .toList();
          cache.clear();
          return [
            for (final st in list)
              () {
                final id = '${asInt(st['studentID'] ?? st['id']) ?? ''}';
                cache[id] = st;
                return AppPickerOption(
                  id: id,
                  label: s(st['display']).isNotEmpty
                      ? s(st['display'])
                      : [
                          s(st['full_name'] ?? st['student_name']),
                          s(st['class_name']),
                          s(st['admission_number']),
                        ].where((e) => e.isNotEmpty).join(' · '),
                  icon: Icons.person_rounded,
                );
              }(),
          ];
        } catch (e) {
          throw Exception(friendlyError(e));
        }
      },
    );
    if (pick == null || !mounted) return null;
    return cache[pick.id];
  }

  Future<void> _submitReport() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    if (_data?['can_report'] == false) {
      showAppToast(
        context,
        l.t('Huwezi kuripoti sasa', 'Reporting is not available'),
        error: true,
      );
      return;
    }
    final student = await _searchStudent();
    if (student == null || !mounted) return;
    final studentId = asInt(student['studentID'] ?? student['id']);
    if (studentId == null) return;

    final cats = asMaps(_data?['problem_categories']);
    final other = asMap(_data?['other_category']);
    final rules = asMap(_data?['form_rules']);
    final descMin = asInt(rules['description_min']) ?? 5;
    final descMax = asInt(rules['description_max']) ?? 2000;

    final options = <AppPickerOption>[
      for (final c in cats)
        AppPickerOption(
          id: '${asInt(c['categoryID'] ?? c['id']) ?? ''}',
          label: s(c['name']),
          subtitle: c['weight'] == null ? null : 'W:${c['weight']}',
        ),
      if (other.isNotEmpty)
        AppPickerOption(
          id: s(other['value']).isEmpty ? 'other' : s(other['value']),
          label: s(other['label']).isEmpty ? l.t('Nyingine', 'Other') : s(other['label']),
        ),
    ];
    var sms = false;
    var categoryId = '';
    var categoryLabel = '';
    final customCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    bool isOtherOf(String id) =>
        id == 'other' || id == s(other['value']);

    Future<void> promptOtherName(StateSetter setSheet) async {
      final nameCtrl = TextEditingController(text: customCtrl.text);
      try {
        final saved = await showFormSheet(
          context: context,
          title: s(other['label']).isEmpty
              ? l.t('Nyingine', 'Other')
              : s(other['label']),
          submitLabel: l.t('Hifadhi', 'Save'),
          fields: (_, __) => [
            BoardTextField(
              label: l.t('Jina la tatizo', 'Custom problem name'),
              controller: nameCtrl,
              hint: l.t('Andika jina...', 'Enter name…'),
            ),
          ],
          onSubmit: () async {
            final t = nameCtrl.text.trim();
            final cmin = asInt(other['custom_name_min']) ?? 2;
            final cmax = asInt(other['custom_name_max']) ?? 150;
            if (t.length < cmin || t.length > cmax) {
              throw FormError(
                l.t(
                  'Jina la tatizo: herufi $cmin–$cmax',
                  'Custom name: $cmin–$cmax characters',
                ),
              );
            }
            return t;
          },
        );
        if (saved != null) {
          setSheet(() {
            customCtrl.text = saved;
            final otherLabel = s(other['label']).isEmpty
                ? l.t('Nyingine', 'Other')
                : s(other['label']);
            categoryLabel = '$otherLabel: $saved';
          });
        }
      } finally {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        nameCtrl.dispose();
      }
    }

    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final palette = ctx.palette;
        final bottomSafe = MediaQuery.of(ctx).padding.bottom;
        final keyboard = MediaQuery.of(ctx).viewInsets.bottom;
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final isOther = isOtherOf(categoryId);
            return Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: Container(
                decoration: BoxDecoration(
                  color: palette.sheet,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomSafe),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: palette.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l.t('Ripoti mwanafunzi', 'Report student'),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s(student['display']).isNotEmpty
                            ? s(student['display'])
                            : s(student['full_name']),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          color: palette.muted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      AppSheetField(
                        label: l.t('Aina ya tatizo', 'Problem category'),
                        value: categoryLabel.isEmpty ? null : categoryLabel,
                        placeholder: l.t('Chagua', 'Select'),
                        onTap: () async {
                          final p = await pickFromSheet(
                            context: ctx,
                            title: l.t(
                              'Aina ya tatizo',
                              'Problem category',
                            ),
                            options: options,
                          );
                          if (p == null) return;
                          setSheet(() {
                            categoryId = p.id;
                            categoryLabel = p.label;
                            if (!isOtherOf(p.id)) customCtrl.clear();
                          });
                          if (isOtherOf(p.id)) {
                            await promptOtherName(setSheet);
                          }
                        },
                      ),
                      if (isOther && customCtrl.text.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          customCtrl.text.trim(),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        l.t('Maelezo', 'Description'),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: palette.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: descCtrl,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: l.t('Andika maelezo…', 'Write details…'),
                          filled: true,
                          fillColor: palette.chip,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l.t('Tuma SMS kwa mzazi', 'Send SMS to parent'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        value: sms,
                        activeThumbColor: AppColors.primary,
                        onChanged: (v) => setSheet(() => sms = v),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            l.t('Tuma ripoti', 'Submit report'),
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
          },
        );
      },
    );

    final desc = descCtrl.text.trim();
    final custom = customCtrl.text.trim();
    final submitCategoryId = categoryId;
    final submitSms = sms;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    descCtrl.dispose();
    customCtrl.dispose();

    if (ok != true || !mounted) return;

    if (submitCategoryId.isEmpty) {
      showAppToast(
        context,
        l.t('Chagua aina ya tatizo', 'Pick a problem category'),
        error: true,
      );
      return;
    }
    if (desc.length < descMin || desc.length > descMax) {
      showAppToast(
        context,
        l.t(
          'Maelezo: herufi $descMin–$descMax',
          'Description: $descMin–$descMax characters',
        ),
        error: true,
      );
      return;
    }
    final isOther = isOtherOf(submitCategoryId);
    if (isOther) {
      final cmin = asInt(other['custom_name_min']) ?? 2;
      final cmax = asInt(other['custom_name_max']) ?? 150;
      if (custom.length < cmin || custom.length > cmax) {
        showAppToast(
          context,
          l.t(
            'Jina la tatizo: herufi $cmin–$cmax',
            'Custom name: $cmin–$cmax characters',
          ),
          error: true,
        );
        return;
      }
    }

    try {
      final body = <String, dynamic>{
        'studentID': studentId,
        'problem_categoryID': isOther
            ? 'other'
            : (int.tryParse(submitCategoryId) ?? submitCategoryId),
        'description': desc,
        'send_parent_sms': submitSms,
        if (isOther) 'custom_problem_name': custom,
      };
      final res = await api.send('/black-book/reports', body);
      if (!mounted) return;
      showAppToast(
        context,
        resultMessage(
          res,
          l.t('Ripoti imetumwa', 'Student reported successfully'),
        ),
      );
      final report = asMap(res['report']);
      if (report.isNotEmpty) {
        setState(() => _reports = [report, ..._reports]);
      } else {
        await _refreshReports();
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  void _openDetail(Map<String, dynamic> r) {
    final l = context.read<LocaleProvider>();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: context.palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        Widget row(String k, String v) {
          if (v.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    k,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      color: context.palette.muted,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    v,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: SingleChildScrollView(
            child: Column(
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
                const SizedBox(height: 12),
                Text(
                  l.t('Maelezo ya ripoti', 'Report detail'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                row(l.t('Mwanafunzi', 'Student'), s(r['student_name'])),
                row(l.t('Usajili', 'Admission'), s(r['admission_number'])),
                row(l.t('Darasa', 'Class'), s(r['class_name'])),
                row(
                  l.t('Tatizo', 'Problem'),
                  [
                    s(r['problem_category']),
                    s(r['custom_problem_name']),
                  ].where((e) => e.isNotEmpty).join(' · '),
                ),
                row(l.t('Hali', 'Status'), s(r['status_label']).isEmpty
                    ? s(r['status'])
                    : s(r['status_label'])),
                row(l.t('Tarehe', 'Date'), s(r['created_at'])),
                row(l.t('Maelezo', 'Description'), s(r['description'])),
                row(
                  l.t('Adhabu', 'Punishment'),
                  [
                    s(r['punishment_category']),
                    s(r['punishment_description']),
                  ].where((e) => e.isNotEmpty).join(' · '),
                ),
                row(
                  l.t('SMS kwa mzazi', 'Parent SMS'),
                  r['parent_sms_sent'] == true
                      ? l.t('Ndiyo', 'Yes')
                      : l.t('Hapana', 'No'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final title = s(_data?['title']).isEmpty
        ? l.t('Ripoti mwanafunzi', 'Report Student')
        : s(_data?['title']);
    final tabs = asMaps(_data?['tabs']);
    final canManage = _data?['can_manage'] == true;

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
      body = Column(
        children: [
          if (canManage)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.push('/teacher/m/hub-black-book'),
                child: Text(l.t('Simamia', 'Manage')),
              ),
            ),
          if (_tabs != null && tabs.isNotEmpty)
            Material(
              color: context.palette.card,
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: AppColors.primary,
                unselectedLabelColor: context.palette.muted,
                indicatorColor: AppColors.primary,
                labelStyle: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
                tabs: [
                  for (final t in tabs)
                    Tab(
                      text:
                          '${s(t['label'])}${t['count'] == null ? '' : ' (${t['count']})'}',
                    ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _refreshReports(
                status: _tab == 'all' ? null : _tab,
              ),
              child: _filtered.isEmpty
                  ? ListView(
                      children: [
                        AppEmptyState(
                          title: l.t('Hakuna ripoti', 'No reports'),
                        ),
                      ],
                    )
                  : ListView.builder(
                      itemCount: _filtered.length,
                      itemBuilder: (_, i) {
                        final r = _filtered[i];
                        final status = s(r['status']);
                        return InkWell(
                          onTap: () => _openDetail(r),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: context.palette.border,
                                  width: 0.8,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.report_gmailerrorred_rounded,
                                  size: 18,
                                  color: _statusColor(status),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s(r['student_name']),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        [
                                          s(r['problem_category']),
                                          s(r['class_name']),
                                          s(r['created_at']),
                                        ].where((e) => e.isNotEmpty).join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 11,
                                          color: context.palette.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  s(r['status_label']).isEmpty
                                      ? status
                                      : s(r['status_label']),
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _statusColor(status),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      );
    }

    final fab = FloatingActionButton.extended(
      onPressed: _submitReport,
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded, color: Colors.white),
      label: Text(
        l.t('Ripoti', 'Report'),
        style: TextStyle(
          color: context.palette.card,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    if (widget.embedded) {
      final bottom = MediaQuery.of(context).padding.bottom;
      return Stack(
        children: [
          body,
          Positioned(
            right: 16,
            bottom: 16 + bottom,
            child: fab,
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: title,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom,
        ),
        child: fab,
      ),
      body: body,
    );
  }
}
