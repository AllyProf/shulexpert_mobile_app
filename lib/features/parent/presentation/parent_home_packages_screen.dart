import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/parent_api.dart';
import '../data/parent_provider.dart';

class ParentHomePackagesScreen extends StatefulWidget {
  const ParentHomePackagesScreen({super.key});

  @override
  State<ParentHomePackagesScreen> createState() =>
      _ParentHomePackagesScreenState();
}

class _ParentHomePackagesScreenState extends State<ParentHomePackagesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _holidays = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ParentProvider>().markPackagesRead();
      _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().homePackages();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final rawHolidays = data['holidays'] ?? res['holidays'];
      final holidays = rawHolidays is List
          ? rawHolidays
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _holidays = holidays;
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

  String _datesOf(Map<String, dynamic> h) {
    final raw = '${h['dates'] ?? ''}'.trim();
    if (raw.isNotEmpty) {
      return raw.replaceAll(' - ', ' — ');
    }
    return [
      '${h['start_date'] ?? ''}'.trim(),
      '${h['end_date'] ?? ''}'.trim(),
    ].where((e) => e.isNotEmpty).join(' — ');
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_holidays.isEmpty) {
      body = AppEmptyState(
        title: locale.t('Hakuna home packages', 'No home packages yet'),
        subtitle: locale.t(
          'Vifurushi vya likizo vitaonekana hapa vikiwa tayari.',
          'Holiday home packages will appear here once uploaded.',
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: _holidays.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final h = _holidays[i];
            final id = int.tryParse('${h['holidayID'] ?? ''}');
            final name = '${h['holiday_name'] ?? ''}'.trim();
            final dates = _datesOf(h);
            final countLabel = '${h['package_count_label'] ?? ''}'.trim();
            final countNum = int.tryParse('${h['package_count'] ?? ''}');
            final pillText = countLabel.isNotEmpty
                ? countLabel.toUpperCase()
                : (countNum != null
                      ? '$countNum ${countNum == 1 ? 'HOME PACKAGE' : 'HOME PACKAGES'}'
                      : '');

            return _HolidayCard(
              title: name,
              dates: dates,
              badgeText: pillText,
              onTap: id == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _HolidayPackagesPage(
                          holidayId: id,
                          holidayName: name,
                          holidayDates: dates,
                        ),
                      ),
                    ),
            );
          },
        ),
      );
    }

    return AppScreenScaffold(
      title: locale.t('Home Packages', 'Home Packages'),
      subtitle: locale.t('Chagua likizo kuona vifurushi', 'Select a holiday'),
      body: ColoredBox(color: palette.page, child: body),
    );
  }
}

class _HolidayCard extends StatelessWidget {
  final String title;
  final String dates;
  final String badgeText;
  final VoidCallback? onTap;

  const _HolidayCard({
    required this.title,
    required this.dates,
    required this.badgeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final blushBg = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.14)
        : const Color(0xFFFFF5F5);
    final blushBorder = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.3)
        : const Color(0xFFF2D0D0);

    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: blushBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: blushBorder, width: 0.9),
                ),
                child: Icon(
                  Icons.calendar_month_outlined,
                  size: 24,
                  color: ink,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? '—' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: ink,
                        height: 1.2,
                      ),
                    ),
                    if (dates.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            size: 14,
                            color: ink.withValues(alpha: 0.8),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              dates,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: ink.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (badgeText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: blushBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: blushBorder, width: 0.9),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.muted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HolidayPackagesPage extends StatefulWidget {
  final int holidayId;
  final String holidayName;
  final String holidayDates;

  const _HolidayPackagesPage({
    required this.holidayId,
    required this.holidayName,
    required this.holidayDates,
  });

  @override
  State<_HolidayPackagesPage> createState() => _HolidayPackagesPageState();
}

class _HolidayPackagesPageState extends State<_HolidayPackagesPage> {
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _students = const [];
  List<Map<String, dynamic>> _subjects = const [];
  List<Map<String, dynamic>> _allHolidayPackages = const [];
  List<Map<String, dynamic>> _packages = const [];

  Map<String, dynamic>? _selectedStudent;
  Map<String, dynamic>? _selectedSubject;
  final Set<String> _busyFileKeys = {};

  String _studentName(Map<String, dynamic>? s) {
    if (s == null) return '';
    final full = '${s['student_name'] ?? s['full_name'] ?? s['name'] ?? ''}'
        .trim();
    if (full.isNotEmpty) return full;
    return ['${s['first_name'] ?? ''}'.trim(), '${s['last_name'] ?? ''}'.trim()]
        .where((e) => e.isNotEmpty)
        .join(' ');
  }

  String _studentClass(Map<String, dynamic>? s) {
    if (s == null) return '';
    return '${s['class_label'] ?? s['subclass_name'] ?? s['subclass'] ?? s['class_name'] ?? s['class'] ?? ''}'
        .trim();
  }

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
      final res = await context.read<ParentApi>().homePackageHoliday(
        widget.holidayId,
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final rawPkgs = res['packages'] ?? data['packages'];
      final rawStudents =
          res['students'] ??
          data['students'] ??
          res['children'] ??
          data['children'];

      final pkgs = rawPkgs is List
          ? rawPkgs
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      final students = rawStudents is List
          ? rawStudents
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _students = students;
        _allHolidayPackages = pkgs;
        _packages = pkgs;
        _selectedStudent = null;
        _selectedSubject = null;
        _subjects = const [];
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

  Future<void> _loadSubjectsForStudent(Map<String, dynamic> student) async {
    final studentId = int.tryParse('${student['studentID'] ?? ''}');
    if (studentId == null) return;
    final res = await context.read<ParentApi>().homePackageSubjects(
      holidayId: widget.holidayId,
      studentId: studentId,
    );
    final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    final rawSubs = res['subjects'] ?? data['subjects'];
    final subs = rawSubs is List
        ? rawSubs
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : const <Map<String, dynamic>>[];
    if (!mounted) return;
    setState(() {
      _subjects = subs;
      _selectedSubject = null;
    });
  }

  Future<void> _applyFilter() async {
    if (_selectedStudent == null) {
      setState(() => _packages = _allHolidayPackages);
      return;
    }
    final studentId = int.tryParse('${_selectedStudent?['studentID'] ?? ''}');
    if (studentId == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<ParentApi>();
      if (_selectedSubject != null) {
        final csId = int.tryParse(
          '${_selectedSubject?['class_subjectID'] ?? _selectedSubject?['id'] ?? ''}',
        );
        if (csId != null) {
          final res = await api.homePackageSubjectFiles(
            holidayId: widget.holidayId,
            studentId: studentId,
            classSubjectId: csId,
          );
          final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
          final raw = res['packages'] ?? data['packages'];
          final list = raw is List
              ? raw
                    .whereType<Map>()
                    .map((e) => e.cast<String, dynamic>())
                    .toList()
              : const <Map<String, dynamic>>[];
          if (!mounted) return;
          setState(() {
            _packages = list;
            _loading = false;
          });
          return;
        }
      }

      // Filter across all subjects that have packages for this child.
      final withPkgs = _subjects.where(
        (s) => (int.tryParse('${s['package_count'] ?? 0}') ?? 0) > 0,
      );
      final groups = await Future.wait(
        withPkgs.map((s) async {
          final csId = int.tryParse('${s['class_subjectID'] ?? s['id'] ?? ''}');
          if (csId == null) return const <Map<String, dynamic>>[];
          final res = await api.homePackageSubjectFiles(
            holidayId: widget.holidayId,
            studentId: studentId,
            classSubjectId: csId,
          );
          final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
          final raw = res['packages'] ?? data['packages'];
          return raw is List
              ? raw
                    .whereType<Map>()
                    .map((e) => e.cast<String, dynamic>())
                    .toList()
              : const <Map<String, dynamic>>[];
        }),
      );
      if (!mounted) return;
      setState(() {
        _packages = [for (final g in groups) ...g];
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

  Future<void> _openFilterSheet(LocaleProvider locale) async {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheet) {
            final pad = MediaQuery.paddingOf(sheetCtx).bottom;
            return Material(
              color: palette.sheet,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 18 + pad),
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
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            locale.t('Chuja vifurushi', 'Filter packages'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          icon: Icon(Icons.close_rounded, color: palette.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AppSheetField(
                      label: locale.t('Mtoto', 'Child'),
                      value: _selectedStudent == null
                          ? locale.t('Wote', 'All children')
                          : _studentName(_selectedStudent),
                      placeholder: locale.t('Chagua mtoto', 'Choose child'),
                      onTap: () async {
                        final picked = await showAppPickerSheet(
                          context: context,
                          title: locale.t('Chagua mtoto', 'Choose child'),
                          searchHint: locale.t('Tafuta…', 'Search'),
                          options: [
                            AppPickerOption(
                              id: '__all__',
                              label: locale.t('Wote', 'All children'),
                            ),
                            for (final s in _students)
                              AppPickerOption(
                                id: '${s['studentID']}',
                                label: _studentName(s),
                                subtitle: _studentClass(s),
                              ),
                          ],
                        );
                        if (picked == null || !mounted) return;
                        if (picked.id == '__all__') {
                          setState(() {
                            _selectedStudent = null;
                            _selectedSubject = null;
                            _subjects = const [];
                          });
                          if (sheetCtx.mounted) setSheet(() {});
                        } else {
                          final next = _students.firstWhere(
                            (s) => '${s['studentID']}' == picked.id,
                            orElse: () => _students.first,
                          );
                          setState(() => _selectedStudent = next);
                          if (sheetCtx.mounted) setSheet(() {});
                          await _loadSubjectsForStudent(next);
                          if (sheetCtx.mounted) setSheet(() {});
                        }
                      },
                    ),
                    if (_selectedStudent != null) ...[
                      const SizedBox(height: 12),
                      AppSheetField(
                        label: locale.t('Somo', 'Subject'),
                        value: _selectedSubject == null
                            ? locale.t('Masomo yote', 'All subjects')
                            : '${_selectedSubject?['subject_name'] ?? ''}',
                        placeholder: locale.t('Chagua somo', 'Choose subject'),
                        onTap: _subjects.isEmpty
                            ? null
                            : () async {
                                final picked = await showAppPickerSheet(
                                  context: context,
                                  title: locale.t(
                                    'Chagua somo',
                                    'Choose subject',
                                  ),
                                  searchHint: locale.t('Tafuta…', 'Search'),
                                  options: [
                                    AppPickerOption(
                                      id: '__all__',
                                      label: locale.t(
                                        'Masomo yote',
                                        'All subjects',
                                      ),
                                    ),
                                    for (final sub in _subjects)
                                      AppPickerOption(
                                        id:
                                            '${sub['class_subjectID'] ?? sub['id']}',
                                        label: '${sub['subject_name'] ?? ''}',
                                        subtitle: [
                                          '${sub['teacher_name'] ?? ''}'.trim(),
                                          '${sub['package_count'] ?? 0}',
                                        ]
                                            .where((e) => e.isNotEmpty)
                                            .join(' · '),
                                      ),
                                  ],
                                );
                                if (picked == null || !mounted) return;
                                setState(() {
                                  if (picked.id == '__all__') {
                                    _selectedSubject = null;
                                  } else {
                                    _selectedSubject = _subjects.firstWhere(
                                      (sub) =>
                                          '${sub['class_subjectID'] ?? sub['id']}' ==
                                          picked.id,
                                      orElse: () => _subjects.first,
                                    );
                                  }
                                });
                                if (sheetCtx.mounted) setSheet(() {});
                              },
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 46,
                      child: FilledButton(
                        onPressed: () async {
                          Navigator.pop(sheetCtx);
                          await _applyFilter();
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          locale.t('Tumia kichujio', 'Apply filter'),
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
            );
          },
        );
      },
    );
  }

  Future<void> _openOrDownload(
    Map<String, dynamic> pkg, {
    required bool inline,
    required LocaleProvider locale,
  }) async {
    final pkgId = int.tryParse('${pkg['home_packageID'] ?? ''}');
    if (pkgId == null) return;
    final busyKey = '${inline ? 'view' : 'dl'}_$pkgId';
    if (_busyFileKeys.contains(busyKey)) return;

    setState(() => _busyFileKeys.add(busyKey));
    showAppToast(
      context,
      inline
          ? locale.t('Inafungua faili…', 'Opening file…')
          : locale.t('Inapakua faili…', 'Downloading file…'),
      animate: false,
    );

    try {
      final actions = pkg['actions'] is Map
          ? (pkg['actions'] as Map).cast<String, dynamic>()
          : const <String, dynamic>{};
      final directUrl = inline
          ? '${pkg['view_url'] ?? actions['view'] ?? ''}'
          : '${pkg['download_url'] ?? actions['download'] ?? ''}';
      final res = await context.read<ParentApi>().homePackageFile(
        pkgId,
        inline: inline,
        directUrl: directUrl,
      );
      if (!mounted) return;
      await handleParentFileResponse(
        context,
        res: res,
        inline: inline,
        fallbackTitle: cleanDocumentTitle(
          '${pkg['title'] ?? pkg['subject_name'] ?? 'Home Package'}',
        ),
        fallbackFilename: '${pkg['original_filename'] ?? ''}',
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busyFileKeys.remove(busyKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (_packages.isEmpty) {
      body = AppEmptyState(
        title: locale.t('Hakuna home packages', 'No packages uploaded'),
        subtitle: locale.t(
          'Hakuna faili zilizopakiwa kwa chaguo hili bado.',
          'No home packages uploaded for this selection yet.',
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            for (final pkg in _packages)
              ParentResourceCard(
                initials: '${pkg['subject_initials'] ?? ''}'.trim(),
                subject: '${pkg['subject_name'] ?? ''}'.trim(),
                title: cleanDocumentTitle(
                  '${pkg['title'] ?? pkg['subject_name'] ?? ''}',
                ),
                classLabel: '${pkg['class_label'] ?? ''}'.trim(),
                teacher: '${pkg['teacher_name'] ?? ''}'.trim(),
                viewing: _busyFileKeys.contains('view_${pkg['home_packageID']}'),
                downloading: _busyFileKeys.contains(
                  'dl_${pkg['home_packageID']}',
                ),
                onView: () =>
                    _openOrDownload(pkg, inline: true, locale: locale),
                onDownload: () =>
                    _openOrDownload(pkg, inline: false, locale: locale),
              ),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: widget.holidayName.isEmpty
          ? locale.t('Home Packages', 'Home Packages')
          : widget.holidayName,
      subtitle: widget.holidayDates,
      actions: [
        if (_students.isNotEmpty)
          IconButton(
            tooltip: locale.t('Chuja', 'Filter'),
            onPressed: () => _openFilterSheet(locale),
            icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
          ),
      ],
      body: ColoredBox(color: palette.page, child: body),
    );
  }
}

/// Cleans a document title by stripping file extensions (.pdf, .docx, etc.)
/// and replacing underscores with spaces so raw filenames never clutter cards.
String cleanDocumentTitle(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '—';
  s = s.replaceFirst(
    RegExp(r'\.(pdf|docx?|xlsx?|pptx?|png|jpe?g|webp)$', caseSensitive: false),
    '',
  );
  s = s.replaceAll(RegExp(r'[_]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return s.isEmpty ? '—' : s;
}

/// Clean expandable subject card shared by Past Papers (and available anywhere).
class ParentSubjectAccordionCard extends StatelessWidget {
  final String initials;
  final String subjectName;
  final String subjectCode;
  final String teacherName;
  final int count;
  final bool expanded;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final String emptyText;
  final VoidCallback onTap;
  final List<Widget> children;

  const ParentSubjectAccordionCard({
    super.key,
    required this.initials,
    required this.subjectName,
    required this.subjectCode,
    required this.teacherName,
    required this.count,
    required this.expanded,
    required this.loading,
    this.error,
    this.onRetry,
    required this.emptyText,
    required this.onTap,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final hasItems = count > 0;
    final blushBg = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.14)
        : const Color(0xFFFFF5F5);
    final blushBorder = palette.isDark
        ? AppColors.primary.withValues(alpha: 0.3)
        : const Color(0xFFF2D0D0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
              side: BorderSide(
                color: expanded
                    ? AppColors.primary.withValues(alpha: 0.45)
                    : palette.border,
                width: expanded ? 1.1 : 0.9,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: hasItems
                            ? const Color(0xFF198754).withValues(alpha: 0.12)
                            : blushBg,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: hasItems
                              ? const Color(0xFF198754).withValues(alpha: 0.3)
                              : blushBorder,
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: hasItems ? const Color(0xFF198754) : ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            subjectName.isEmpty ? '—' : subjectName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          if (teacherName.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(
                                  Icons.person_outline_rounded,
                                  size: 13,
                                  color: palette.muted,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    teacherName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: palette.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: palette.muted,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: loading
                        ? Container(
                            padding: const EdgeInsets.symmetric(vertical: 22),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: palette.border,
                                width: 0.8,
                              ),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.3,
                                  color: Color(0xFF198754),
                                ),
                              ),
                            ),
                          )
                        : error != null
                        ? Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: palette.border,
                                width: 0.8,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    color: AppColors.error,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (onRetry != null)
                                  TextButton(
                                    onPressed: onRetry,
                                    child: Text(
                                      locale.t('Jaribu tena', 'Try again'),
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : children.isEmpty
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: palette.border,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              emptyText,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: palette.muted,
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children,
                          ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Clean shared card used for both Home Packages and Past Papers.
/// Never displays raw `.pdf` filenames; cleanly arranges subject, title,
/// class, teacher, optional date/context, and View / Download buttons.
class ParentResourceCard extends StatelessWidget {
  final String initials;
  final String subject;
  final String title;
  final String classLabel;
  final String teacher;
  final String extraMeta;
  final IconData extraMetaIcon;
  final bool viewing;
  final bool downloading;
  final VoidCallback onView;
  final VoidCallback onDownload;

  const ParentResourceCard({
    super.key,
    required this.initials,
    required this.subject,
    required this.title,
    required this.classLabel,
    required this.teacher,
    this.extraMeta = '',
    this.extraMetaIcon = Icons.calendar_today_outlined,
    required this.viewing,
    required this.downloading,
    required this.onView,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;

    final badgeText = initials.isNotEmpty
        ? initials.toUpperCase()
        : (subject.isNotEmpty
              ? subject.substring(0, subject.length >= 2 ? 2 : 1).toUpperCase()
              : 'DOC');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 0.9),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1565C0).withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1565C0),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.isEmpty ? '—' : title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: ink,
                            height: 1.25,
                          ),
                        ),
                        if (subject.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              subject,
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (classLabel.isNotEmpty ||
                  teacher.isNotEmpty ||
                  extraMeta.isNotEmpty) ...[
                const SizedBox(height: 11),
                Divider(height: 1, color: palette.divider),
                const SizedBox(height: 10),
                if (classLabel.isNotEmpty)
                  _MetaRow(
                    icon: Icons.school_outlined,
                    text: classLabel,
                    color: palette.muted,
                  ),
                if (teacher.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: classLabel.isNotEmpty ? 5 : 0),
                    child: _MetaRow(
                      icon: Icons.person_outline_rounded,
                      text: teacher,
                      color: palette.muted,
                    ),
                  ),
                if (extraMeta.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(
                      top: (classLabel.isNotEmpty || teacher.isNotEmpty) ? 5 : 0,
                    ),
                    child: _MetaRow(
                      icon: extraMetaIcon,
                      text: extraMeta,
                      color: palette.muted,
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: viewing ? null : onView,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF198754),
                        side: BorderSide(
                          color: const Color(0xFF198754).withValues(alpha: 0.45),
                        ),
                        backgroundColor: const Color(
                          0xFF198754,
                        ).withValues(alpha: 0.08),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: viewing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF198754),
                              ),
                            )
                          : const Icon(Icons.visibility_rounded, size: 16),
                      label: Text(
                        locale.t('Angalia', 'View'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: downloading ? null : onDownload,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: downloading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.download_rounded, size: 16),
                      label: Text(
                        locale.t('Pakua', 'Download'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _MetaRow({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared handler for viewing inline (PDF/image viewer) or saving to device.
Future<void> handleParentFileResponse(
  BuildContext context, {
  required dynamic res,
  required bool inline,
  required String fallbackTitle,
  String fallbackFilename = '',
}) async {
  final locale = context.read<LocaleProvider>();
  final bytes = Uint8List.fromList(res.bodyBytes as List<int>);
  final headers = (res.headers as Map).cast<String, String>();

  if (bytes.isEmpty) {
    showAppToast(
      context,
      locale.t('Faili ni tupu', 'File is empty'),
      error: true,
    );
    return;
  }

  final contentType = (headers['content-type'] ?? '').toLowerCase();
  final looksJson =
      contentType.contains('json') ||
      (bytes.isNotEmpty && (bytes[0] == 0x7B || bytes[0] == 0x5B));
  final isPdfHeader =
      bytes.length >= 4 &&
      bytes[0] == 0x25 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x44 &&
      bytes[3] == 0x46;

  if (looksJson && !isPdfHeader) {
    var msg = '';
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) {
        msg = '${decoded['message'] ?? decoded['error'] ?? ''}'.trim();
      }
    } catch (_) {}
    showAppToast(
      context,
      msg.isNotEmpty
          ? msg
          : locale.t('Faili halikupatikana', 'File could not be retrieved'),
      error: true,
    );
    return;
  }

  final disp = headers['content-disposition'] ?? '';
  final headerName = RegExp(
    r'filename\*?=(?:UTF-8'
    "''"
    r')?"?([^";]+)',
  ).firstMatch(disp)?[1];

  String filename;
  if (headerName != null && headerName.trim().isNotEmpty) {
    filename = Uri.decodeFull(
      headerName.trim(),
    ).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  } else if (fallbackFilename.trim().isNotEmpty) {
    filename = fallbackFilename.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  } else {
    final safe = fallbackTitle
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    filename = safe.isEmpty ? 'Document' : safe;
    if (!filename.contains('.')) {
      filename = isPdfHeader ? '$filename.pdf' : filename;
    }
  }

  final isPdf =
      isPdfHeader ||
      contentType.contains('pdf') ||
      filename.toLowerCase().endsWith('.pdf');
  final lower = filename.toLowerCase();
  final isImage =
      !isPdf &&
      (contentType.startsWith('image/') ||
          lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif'));

  if (inline) {
    if (isPdf || isImage) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ParentFileViewerScreen(
            title: fallbackTitle.isEmpty ? filename : fallbackTitle,
            filename: filename,
            bytes: bytes,
            isPdf: isPdf,
          ),
        ),
      );
      return;
    }
    final temp = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}$filename',
    );
    await temp.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(temp.path);
    if (!context.mounted) return;
    if (result.type != ResultType.done) {
      showAppToast(
        context,
        result.message.isNotEmpty
            ? result.message
            : locale.t(
                'Hakuna programu ya kufungua faili hii',
                'No app available to open this file',
              ),
        error: true,
      );
    }
  } else {
    try {
      final ext = filename.contains('.') ? filename.split('.').last : 'pdf';
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: locale.t('Hifadhi faili', 'Save file'),
        fileName: filename,
        type: FileType.custom,
        allowedExtensions: [ext],
        bytes: bytes,
      );
      if (!context.mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        showAppToast(
          context,
          locale.t('Faili limehifadhiwa', 'File saved successfully'),
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      final temp = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}$filename',
      );
      await temp.writeAsBytes(bytes, flush: true);
      final opened = await OpenFilex.open(temp.path);
      if (!context.mounted) return;
      if (opened.type != ResultType.done) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(temp.path, name: filename)]),
        );
      }
    }
  }
}

class ParentFileViewerScreen extends StatefulWidget {
  final String title;
  final String filename;
  final Uint8List bytes;
  final bool isPdf;

  const ParentFileViewerScreen({
    super.key,
    required this.title,
    required this.filename,
    required this.bytes,
    required this.isPdf,
  });

  @override
  State<ParentFileViewerScreen> createState() => _ParentFileViewerScreenState();
}

class _ParentFileViewerScreenState extends State<ParentFileViewerScreen> {
  PdfControllerPinch? _pdfController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.isPdf) {
      _pdfController = PdfControllerPinch(
        document: PdfDocument.openData(widget.bytes),
      );
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  Future<File> _writeTempFile() async {
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}${widget.filename}',
    );
    await file.writeAsBytes(widget.bytes, flush: true);
    return file;
  }

  Future<void> _saveToDevice(LocaleProvider locale) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final ext = widget.filename.contains('.')
          ? widget.filename.split('.').last
          : 'pdf';
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: locale.t('Hifadhi faili', 'Save file'),
        fileName: widget.filename,
        type: FileType.custom,
        allowedExtensions: [ext],
        bytes: widget.bytes,
      );
      if (!mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        showAppToast(
          context,
          locale.t('Faili limehifadhiwa', 'File saved successfully'),
        );
      }
    } catch (_) {
      if (!mounted) return;
      final file = await _writeTempFile();
      final res = await OpenFilex.open(file.path);
      if (!mounted) return;
      if (res.type != ResultType.done) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path, name: widget.filename)]),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _shareFile() async {
    final file = await _writeTempFile();
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, name: widget.filename)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: widget.title,
      actions: [
        IconButton(
          tooltip: locale.t('Hifadhi', 'Save'),
          onPressed: _saving ? null : () => _saveToDevice(locale),
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.download_rounded, color: Colors.white),
        ),
        IconButton(
          tooltip: locale.t('Shiriki', 'Share'),
          onPressed: _shareFile,
          icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
        ),
      ],
      body: widget.isPdf && _pdfController != null
          ? PdfViewPinch(controller: _pdfController!)
          : InteractiveViewer(
              minScale: 0.8,
              maxScale: 5,
              child: Center(
                child: Image.memory(widget.bytes, fit: BoxFit.contain),
              ),
            ),
    );
  }
}
