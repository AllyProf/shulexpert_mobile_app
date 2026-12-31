import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/utils/relative_time.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/auth_provider.dart';
import '../data/academic_years.dart';
import '../data/parent_alerts.dart';
import '../data/parent_api.dart';
import '../data/parent_provider.dart';

class ParentResultsScreen extends StatefulWidget {
  final bool report;
  final Map<String, dynamic>? initialOpen;

  const ParentResultsScreen({super.key, this.report = false, this.initialOpen});

  @override
  State<ParentResultsScreen> createState() => _ParentResultsScreenState();
}

class _ParentResultsScreenState extends State<ParentResultsScreen> {
  Map<String, dynamic>? _child;
  Map<String, dynamic>? _year;
  String? _termId;
  String? _termLabel;
  Map<String, dynamic>? _exam;

  List<Map<String, dynamic>> _students = const [];
  List<Map<String, dynamic>> _years = const [];
  List<Map<String, dynamic>> _exams = const [];
  List<Map<String, dynamic>> _resultCards = const [];
  List<Map<String, dynamic>> _colourKey = const [];
  List<Map<String, dynamic>> _rows = const [];
  String? _pdfEndpoint;

  String? _expandedCardKey;
  bool _showingFiltered = false;

  bool _loadingHub = true;
  bool _loadingYears = false;
  bool _loadingExams = false;
  bool _loadingResults = false;
  bool _downloadingPdf = false;
  String? _error;
  bool _hasLoaded = false;

  static const _termPrefKey = 'parent_results_last_term';

  String _childName(Map<String, dynamic>? c) {
    if (c == null) return '';
    final full = '${c['full_name'] ?? ''}'.trim();
    if (full.isNotEmpty) return full;
    return [
      '${c['first_name'] ?? ''}'.trim(),
      '${c['last_name'] ?? ''}'.trim(),
    ].where((e) => e.isNotEmpty).join(' ');
  }

  String _childClass(Map<String, dynamic>? c) {
    if (c == null) return '';
    final label = '${c['class_label'] ?? ''}'.trim();
    if (label.isNotEmpty) return label;
    final sub = '${c['subclass'] ?? ''}'.trim();
    if (sub.isNotEmpty) return sub;
    return '${c['class'] ?? ''}'.trim();
  }

  String _termLabelFor(LocaleProvider locale, String term) {
    switch (term) {
      case 'first_term':
        return locale.t('Muhula wa kwanza', 'First term');
      case 'second_term':
        return locale.t('Muhula wa pili', 'Second term');
      case 'third_term':
        return locale.t('Muhula wa tatu', 'Third term');
      default:
        return term;
    }
  }

  String _subjectTitle(Map<dynamic, dynamic> s, LocaleProvider locale) {
    final nested = s['subject'];
    if (nested is Map) {
      final n = '${nested['subject_name'] ?? nested['name'] ?? ''}'.trim();
      if (n.isNotEmpty) return n;
    }
    final direct = '${s['subject_name'] ?? s['name'] ?? ''}'.trim();
    return direct.isNotEmpty ? direct : locale.t('Somo', 'Subject');
  }

  Map<dynamic, dynamic> _openOf(Map<String, dynamic> card) =>
      card['open'] is Map ? card['open'] as Map : const {};

  String _studentIdOf(Map<String, dynamic> card) =>
      '${_openOf(card)['student'] ?? card['studentID'] ?? ''}';

  String _cardKey(Map<String, dynamic> card) {
    final open = _openOf(card);
    return '${_studentIdOf(card)}_${open['exam'] ?? card['examID']}_${open['term'] ?? card['term']}_${open['academic_yearID'] ?? card['academic_yearID'] ?? card['year']}';
  }

  /// Published list title — prefer class/form + exam (e.g. Form One · Terminal Demo).
  String _publishedExamTitle(Map<String, dynamic> card, LocaleProvider locale) {
    final exam =
        '${card['exam_name'] ?? card['exam_label'] ?? card['title'] ?? card['name'] ?? ''}'
            .trim();
    final cls =
        '${card['class_name'] ?? card['class_label'] ?? card['form_name'] ?? card['form'] ?? ''}'
            .trim();
    if (exam.isEmpty) {
      return locale.t('Mtihani', 'Exam');
    }
    if (cls.isEmpty || exam.toLowerCase().contains(cls.toLowerCase())) {
      return exam;
    }
    return '$cls · $exam';
  }

  DateTime? _parseStamp(Map<String, dynamic> m) {
    for (final key in const [
      'published_at',
      'publishedAt',
      'result_published_at',
      'results_published_at',
      'published_date',
      'created_at',
      'updated_at',
      'exam_date',
      'date',
    ]) {
      final t = parseServerTime(m[key]);
      if (t != null) return t;
    }
    return null;
  }

  int _termRank(String term) {
    switch (term) {
      case 'third_term':
        return 3;
      case 'second_term':
        return 2;
      case 'first_term':
        return 1;
      default:
        return 0;
    }
  }

  int _newestPublishedFirst(Map<String, dynamic> a, Map<String, dynamic> b) {
    final da = _parseStamp(a);
    final db = _parseStamp(b);
    if (da != null || db != null) {
      return (db ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
        da ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    final ya = int.tryParse('${a['academic_yearID'] ?? a['year'] ?? 0}') ?? 0;
    final yb = int.tryParse('${b['academic_yearID'] ?? b['year'] ?? 0}') ?? 0;
    if (ya != yb) return yb.compareTo(ya);
    final ta = _termRank('${a['term'] ?? ''}');
    final tb = _termRank('${b['term'] ?? ''}');
    if (ta != tb) return tb.compareTo(ta);
    final ia =
        int.tryParse('${a['examID'] ?? a['exam_id'] ?? a['id'] ?? 0}') ?? 0;
    final ib =
        int.tryParse('${b['examID'] ?? b['exam_id'] ?? b['id'] ?? 0}') ?? 0;
    return ib.compareTo(ia);
  }

  List<Map<String, dynamic>> _newestFirst(List<Map<String, dynamic>> items) {
    final copy = [...items];
    final sid = '${_child?['studentID'] ?? ''}';
    copy.sort((a, b) {
      final byRecency = _newestPublishedFirst(a, b);
      if (byRecency != 0) return byRecency;
      if (sid.isEmpty) return 0;
      final aMine = _studentIdOf(a) == sid ? 0 : 1;
      final bMine = _studentIdOf(b) == sid ? 0 : 1;
      return aMine.compareTo(bMine);
    });
    return copy;
  }

  Map<String, dynamic>? _latestPublishedCard(List<Map<String, dynamic>> cards) {
    if (cards.isEmpty) return null;
    final sid = '${_child?['studentID'] ?? ''}';
    final mine = sid.isEmpty
        ? cards
        : cards.where((c) => _studentIdOf(c) == sid).toList();
    final pool = mine.isNotEmpty ? mine : cards;
    return _newestFirst(pool).first;
  }

  /// Opens a home-screen card only when that exam is released to the parent.
  Map<String, dynamic>? _publishedSeed(Map<String, dynamic>? seed) {
    if (seed == null || seed.isEmpty || _resultCards.isEmpty) return null;
    final open = seed['open'] is Map ? seed['open'] as Map : seed;
    final exam = '${open['exam'] ?? seed['exam'] ?? seed['examID'] ?? ''}'
        .trim();
    final student =
        '${open['student'] ?? seed['student'] ?? seed['studentID'] ?? ''}'
            .trim();
    if (exam.isEmpty) return null;
    for (final card in _resultCards) {
      final sameExam = '${card['examID'] ?? ''}' == exam;
      final sameStudent =
          student.isEmpty || '${card['studentID'] ?? ''}' == student;
      if (sameExam && sameStudent) return card;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      context.read<ParentProvider>().markResultsRead();
      final auth = context.read<AuthProvider>();
      if (auth.children.isNotEmpty) {
        final selected = auth.children.firstWhere(
          (c) => '${c['studentID']}' == '${auth.selectedStudentId}',
          orElse: () => auth.children.first,
        );
        setState(() {
          _students = auth.children;
          _child = selected;
        });
      }
      await _restoreTerm();
      await _loadHub();
    });
  }

  Future<void> _restoreTerm() async {
    final locale = context.read<LocaleProvider>();
    final labels = {
      'first_term': locale.t('Muhula wa kwanza', 'First term'),
      'second_term': locale.t('Muhula wa pili', 'Second term'),
      'third_term': locale.t('Muhula wa tatu', 'Third term'),
    };
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_termPrefKey);
    if (saved == null || saved.isEmpty || !labels.containsKey(saved)) return;
    if (!mounted) return;
    setState(() {
      _termId = saved;
      _termLabel = labels[saved];
    });
  }

  Future<void> _rememberTerm(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_termPrefKey, id);
  }

  List<Map<String, dynamic>> _asCardList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  Future<void> _loadHub() async {
    final studentId = int.tryParse('${_child?['studentID'] ?? ''}');
    setState(() {
      _loadingHub = true;
      _loadingYears = true;
      _error = null;
    });
    try {
      final api = context.read<ParentApi>();
      // Exam results: load family hub (no student filter) so every child's
      // published exams appear. Reports stay scoped to the selected child.
      final res = widget.report
          ? await api.reportsHub(studentId: studentId)
          : await api.resultsHub();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final hubStudents = data['students'] is List
          ? (data['students'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      final hubYears = data['academic_years'] is List
          ? (data['academic_years'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      final hubExams = data['exams'] is List
          ? (data['exams'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      final rawCards = widget.report
          ? (data['report_cards'] ?? data['result_cards'])
          : data['result_cards'];
      // Without a student filter the hub already covers every child, so a
      // child with no cards here simply has no published results.
      if (!mounted) return;
      final hubCards = widget.report
          ? _asCardList(rawCards)
          : stampPublishTimes(
              _asCardList(rawCards),
              context.read<ParentProvider>().notifications,
            );
      final selectedId = '${data['selected_studentID'] ?? ''}';
      Map<String, dynamic>? nextChild = _child;
      if (hubStudents.isNotEmpty) {
        nextChild = hubStudents.firstWhere(
          (c) =>
              '${c['studentID']}' ==
              (selectedId.isNotEmpty ? selectedId : '${_child?['studentID']}'),
          orElse: () => hubStudents.first,
        );
      }
      setState(() {
        if (hubStudents.isNotEmpty) _students = hubStudents;
        _child = nextChild;
        _years = hubYears;
        _year = selectedAcademicYear(hubYears);
        _exams = _newestFirst(hubExams);
        _resultCards = _newestFirst(hubCards);
        _loadingHub = false;
        _loadingYears = false;
      });
      if (hubYears.isEmpty) {
        await _loadYears();
      }
      final seed = widget.initialOpen;
      final publishedSeed = _publishedSeed(seed);
      if (publishedSeed != null && mounted) {
        await _openResultCard(publishedSeed, context.read<LocaleProvider>());
      } else if (!widget.report && mounted && _resultCards.isNotEmpty) {
        final latest = _latestPublishedCard(_resultCards);
        if (latest != null) {
          await _openResultCard(latest, context.read<LocaleProvider>());
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHub = false);
      await _loadYears();
    }
  }

  Future<void> _loadYears() async {
    final studentId = int.tryParse('${_child?['studentID'] ?? ''}');
    setState(() {
      _loadingYears = true;
      _error = null;
    });
    try {
      final years = await loadAcademicYears(
        context.read<ParentApi>(),
        studentId: studentId,
      );
      if (!mounted) return;
      setState(() {
        _years = years;
        _year = selectedAcademicYear(years);
        _loadingYears = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingYears = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _loadExams() async {
    if (widget.report || _termId == null) return;
    setState(() {
      _loadingExams = true;
      _exam = null;
      _exams = const [];
    });
    try {
      final yearId = _year == null ? null : academicYearId(_year!);
      final calendarYear = _year == null ? '' : academicYearCalendar(_year!);
      final res = await context.read<ParentApi>().exams(
        term: _termId!,
        academicYearId: yearId,
        year: yearId == null && calendarYear.isNotEmpty ? calendarYear : null,
      );
      final list =
          res['exams'] ??
          ((res['data'] is Map) ? (res['data'] as Map)['exams'] : null);
      if (!mounted) return;
      final exams = list is List
          ? list.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
          : const <Map<String, dynamic>>[];
      final ordered = _newestFirst(exams);
      if (!mounted) return;
      setState(() {
        _exams = ordered;
        _exam = ordered.isEmpty ? null : ordered.first;
        _loadingExams = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingExams = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _toggleResultCard(
    Map<String, dynamic> card,
    LocaleProvider locale,
  ) async {
    final key = _cardKey(card);
    if (_expandedCardKey == key) {
      setState(() => _expandedCardKey = null);
      return;
    }
    await _openResultCard(card, locale);
  }

  Future<void> _openResultCard(
    Map<String, dynamic> card,
    LocaleProvider locale,
  ) async {
    final key = _cardKey(card);
    final open = card['open'] is Map
        ? (card['open'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final studentId = '${open['student'] ?? card['studentID'] ?? ''}';
    final examId = '${open['exam'] ?? card['examID'] ?? ''}';
    final term = '${open['term'] ?? card['term'] ?? 'first_term'}';
    final yearId =
        '${open['academic_yearID'] ?? card['academic_yearID'] ?? ''}';
    final year = '${open['year'] ?? card['year'] ?? ''}';

    final matchedChild = _students.where(
      (c) => '${c['studentID']}' == studentId,
    );
    final matchedYear = _years.where(
      (y) =>
          (yearId.isNotEmpty && '${academicYearId(y)}' == yearId) ||
          (year.isNotEmpty && academicYearCalendar(y) == year),
    );
    setState(() {
      _expandedCardKey = key;
      _showingFiltered = false;
      if (matchedChild.isNotEmpty) _child = matchedChild.first;
      if (matchedYear.isNotEmpty) {
        _year = matchedYear.first;
      } else if (yearId.isNotEmpty || year.isNotEmpty) {
        _year = {
          if (yearId.isNotEmpty)
            'academic_yearID': int.tryParse(yearId) ?? yearId,
          if (year.isNotEmpty) 'calendar_year': year,
          'label': year.isNotEmpty ? year : yearId,
        };
      }
      _termId = term;
      _termLabel = _termLabelFor(locale, term);
      _exam = {
        'examID': int.tryParse(examId) ?? examId,
        'exam_name': '${card['exam_name'] ?? ''}',
        'year': year,
      };
    });
    await _loadResults();
  }

  Future<void> _loadResults() async {
    final studentId = '${_child?['studentID'] ?? ''}';
    final yearId = _year == null ? null : academicYearId(_year!);
    final calendarYear = _year == null ? '' : academicYearCalendar(_year!);
    if (studentId.isEmpty ||
        (yearId == null && calendarYear.isEmpty) ||
        _termId == null) {
      setState(() => _error = 'Select child, year and term');
      return;
    }
    if (!widget.report && _exam == null) {
      setState(() => _error = 'Select an exam');
      return;
    }
    setState(() {
      _loadingResults = true;
      _error = null;
      _hasLoaded = false;
    });
    try {
      final api = context.read<ParentApi>();
      final res = widget.report
          ? await api.reports(
              studentId: studentId,
              academicYearId: yearId,
              year: calendarYear.isEmpty ? null : calendarYear,
              term: _termId!,
            )
          : await api.results(
              studentId: studentId,
              academicYearId: yearId,
              year: calendarYear.isEmpty ? null : calendarYear,
              term: _termId!,
              type: 'exam',
              examId: '${_exam?['examID']}',
            );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final colourKey = data['colour_key'] is List
          ? (data['colour_key'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const <Map<String, dynamic>>[];
      final results = data['results'];
      List<Map<String, dynamic>> rows;
      final topSummary = data['summary'] is Map
          ? (data['summary'] as Map).cast<String, dynamic>()
          : const <String, dynamic>{};
      String? pdfEndpoint =
          '${data['pdf_endpoint'] ?? data['pdf_url'] ?? topSummary['pdf_endpoint'] ?? topSummary['pdf_url'] ?? ''}'
              .trim();
      if (pdfEndpoint.isEmpty) pdfEndpoint = null;

      if (results is List) {
        rows = results
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
        for (final r in rows) {
          final sm = r['summary'];
          final candidate = sm is Map
              ? '${sm['pdf_endpoint'] ?? sm['pdf_url'] ?? ''}'.trim()
              : '${r['pdf_endpoint'] ?? r['pdf_url'] ?? ''}'.trim();
          if (candidate.isNotEmpty) {
            pdfEndpoint = candidate;
            break;
          }
        }
      } else if (data['subjects'] is List) {
        rows = [data];
      } else if (results is Map) {
        final map = results.cast<String, dynamic>();
        final subjects = map['subjects'];
        final candidate = '${map['pdf_endpoint'] ?? map['pdf_url'] ?? ''}'
            .trim();
        if (candidate.isNotEmpty) pdfEndpoint = candidate;
        if (subjects is List) {
          rows = subjects
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
          if (map['total'] != null ||
              map['average'] != null ||
              map['division'] != null ||
              map['position'] != null) {
            rows = [
              {
                '_summary': true,
                'total': map['total'],
                'average': map['average'],
                'division': map['division'] ?? map['grade'],
                'position': map['position'],
                'pdf_url': map['pdf_url'] ?? map['download_url'],
              },
              ...rows,
            ];
          }
        } else {
          rows = [map];
        }
      } else {
        rows = const [];
      }
      if (!mounted) return;
      setState(() {
        _colourKey = colourKey;
        _pdfEndpoint = pdfEndpoint;
        _rows = rows;
        _loadingResults = false;
        _hasLoaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingResults = false;
        _hasLoaded = true;
        _error = friendlyError(e);
        _rows = const [];
        _pdfEndpoint = null;
      });
    }
  }

  Future<void> _downloadPdf(LocaleProvider locale) async {
    if (_downloadingPdf) return;
    final studentId = '${_child?['studentID'] ?? ''}'.trim();
    final examId = widget.report ? null : '${_exam?['examID'] ?? ''}'.trim();
    final rawYear = _year == null ? '' : academicYearCalendar(_year!);
    final yearMatch = RegExp(r'\d{4}').firstMatch(rawYear);
    final yearParam = yearMatch?.group(0) ?? rawYear.trim();
    final endpoint = _pdfEndpoint;

    if ((endpoint == null || endpoint.isEmpty) && studentId.isEmpty) {
      showAppToast(
        context,
        locale.t('Chagua matokeo kwanza', 'Select results first'),
        error: true,
      );
      return;
    }

    setState(() => _downloadingPdf = true);
    showAppToast(context, locale.t('Inapakua PDF…', 'Downloading PDF…'), animate: false);
    try {
      final api = context.read<ParentApi>();
      http.Response res;
      Future<http.Response> fetchFallback() => widget.report
          ? api.reportsPdfByQuery(
              studentId: studentId,
              term: _termId ?? 'first_term',
              year: yearParam.isEmpty ? null : yearParam,
            )
          : api.resultsPdfByQuery(
              studentId: studentId,
              examId: examId,
              type: 'exam',
              term: _termId,
              year: yearParam.isEmpty ? null : yearParam,
            );
      if (endpoint != null && endpoint.isNotEmpty) {
        try {
          res = await api.resultsPdf(endpoint);
        } catch (_) {
          res = await fetchFallback();
        }
      } else {
        res = await fetchFallback();
      }
      if (!mounted) return;
      final bytes = res.bodyBytes;
      if (bytes.isEmpty) {
        showAppToast(
          context,
          locale.t('Faili la PDF ni tupu', 'PDF file is empty'),
          error: true,
        );
        return;
      }

      final isPdf =
          bytes.length >= 4 &&
          bytes[0] == 0x25 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x44 &&
          bytes[3] == 0x46;

      if (!isPdf) {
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
              : locale.t(
                  'Seva haikurudisha faili la PDF',
                  'Server did not return a valid PDF',
                ),
          error: true,
        );
        return;
      }

      final disp = res.headers['content-disposition'] ?? '';
      final headerName = RegExp(
        r'filename\*?=(?:UTF-8'
        "''"
        r')?"?([^";]+)',
      ).firstMatch(disp)?[1];

      final String pdfFilename;
      if (headerName != null && headerName.trim().isNotEmpty) {
        final cleaned = Uri.decodeFull(headerName.trim())
            .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        pdfFilename = cleaned.toLowerCase().endsWith('.pdf')
            ? cleaned
            : '$cleaned.pdf';
      } else {
        final safeExam = ('${_exam?['exam_name'] ?? _termLabel ?? 'Results'}')
            .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
            .replaceAll(RegExp(r'^_|_$'), '');
        final safeName = _childName(_child)
            .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
            .replaceAll(RegExp(r'^_|_$'), '');
        final filename = [
          'Results',
          if (safeName.isNotEmpty) safeName,
          if (safeExam.isNotEmpty) safeExam,
        ].join('_');
        pdfFilename = '$filename.pdf';
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _ResultPdfViewerScreen(
            title:
                '${_exam?['exam_name'] ?? locale.t('Matokeo PDF', 'Results PDF')}',
            filename: pdfFilename,
            bytes: Uint8List.fromList(bytes),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  Future<void> _shareResults(LocaleProvider locale) async {
    if (!_hasLoaded || _rows.isEmpty) {
      showAppToast(
        context,
        locale.t('Pakua matokeo kwanza', 'Load results first'),
        animate: false,
      );
      return;
    }
    final name = _childName(_child);
    final exam = widget.report
        ? (_termLabel ?? '')
        : '${_exam?['exam_name'] ?? ''}';
    final year = _year == null ? '' : academicYearLabel(_year!);
    final buf = StringBuffer()
      ..writeln('ShuleXpert — $name')
      ..writeln(
        [exam, year, _termLabel].where((e) => (e ?? '').isNotEmpty).join(' · '),
      );
    for (final r in _rows.where((r) => r['_summary'] != true)) {
      final subjects = r['subjects'];
      if (subjects is List) {
        for (final s in subjects.whereType<Map>()) {
          buf.writeln(
            '${_subjectTitle(s, locale)}: ${s['marks_display'] ?? s['marks'] ?? s['score'] ?? ''} ${s['grade'] ?? ''}'
                .trim(),
          );
        }
      } else {
        buf.writeln(
          '${_subjectTitle(r, locale)}: ${r['marks_display'] ?? r['marks'] ?? r['average'] ?? ''} ${r['grade'] ?? ''}'
              .trim(),
        );
      }
    }
    await SharePlus.instance.share(ShareParams(text: buf.toString()));
  }

  Future<void> _pickChild(
    LocaleProvider locale, {
    VoidCallback? onUpdated,
  }) async {
    final children = _students.isNotEmpty
        ? _students
        : context.read<AuthProvider>().children;
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua mtoto', 'Choose child'),
      searchHint: locale.t('Tafuta…', 'Search'),
      options: [
        for (final c in children)
          AppPickerOption(
            id: '${c['studentID']}',
            label: _childName(c),
            subtitle: _childClass(c),
          ),
      ],
    );
    if (picked == null) return;
    final child = children.firstWhere((c) => '${c['studentID']}' == picked.id);
    if (!mounted) return;
    await context.read<AuthProvider>().setSelectedChild(child);
    if (!mounted) return;
    setState(() {
      _child = child;
      _year = null;
      _years = const [];
      _exam = null;
      _exams = const [];
      _resultCards = const [];
      _expandedCardKey = null;
      _hasLoaded = false;
      _rows = const [];
    });
    onUpdated?.call();
    await _loadHub();
    onUpdated?.call();
  }

  Future<void> _pickYear(
    LocaleProvider locale, {
    VoidCallback? onUpdated,
  }) async {
    if (_years.isEmpty) await _loadYears();
    if (!mounted) return;
    if (_years.isEmpty) {
      showAppToast(
        context,
        locale.t('Hakuna miaka ya masomo', 'No academic years'),
        error: true,
      );
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua mwaka', 'Choose year'),
      searchHint: locale.t('Tafuta…', 'Search'),
      options: [
        for (final y in _years)
          AppPickerOption(
            id: '${academicYearId(y) ?? academicYearCalendar(y)}',
            label: academicYearLabel(y),
            subtitle: y['is_a_level'] == true ? 'A-Level' : null,
          ),
      ],
    );
    if (picked == null) return;
    final year = _years.firstWhere(
      (y) => '${academicYearId(y) ?? academicYearCalendar(y)}' == picked.id,
      orElse: () => _years.first,
    );
    setState(() {
      _year = year;
      _exam = null;
      _exams = const [];
      _hasLoaded = false;
      _rows = const [];
    });
    onUpdated?.call();
    if (_termId != null && !widget.report) {
      await _loadExams();
      onUpdated?.call();
    }
  }

  Future<void> _pickTerm(
    LocaleProvider locale, {
    VoidCallback? onUpdated,
  }) async {
    final terms = [
      ('first_term', locale.t('Muhula wa kwanza', 'First term')),
      ('second_term', locale.t('Muhula wa pili', 'Second term')),
      ('third_term', locale.t('Muhula wa tatu', 'Third term')),
    ];
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua muhula', 'Choose term'),
      searchHint: locale.t('Tafuta…', 'Search'),
      options: [for (final t in terms) AppPickerOption(id: t.$1, label: t.$2)],
    );
    if (picked == null) return;
    setState(() {
      _termId = picked.id;
      _termLabel = picked.label;
      _exam = null;
      _hasLoaded = false;
      _rows = const [];
    });
    onUpdated?.call();
    await _rememberTerm(picked.id);
    if (!widget.report) {
      await _loadExams();
      onUpdated?.call();
    }
  }

  Future<void> _pickExam(
    LocaleProvider locale, {
    VoidCallback? onUpdated,
  }) async {
    if (_exams.isEmpty) await _loadExams();
    if (!mounted) return;
    if (_exams.isEmpty) {
      showAppToast(
        context,
        locale.t('Hakuna mitihani iliyochapishwa', 'No exams published'),
        error: true,
      );
      return;
    }
    final picked = await pickFromSheet(
      context: context,
      title: locale.t('Chagua mtihani', 'Choose exam'),
      searchHint: locale.t('Tafuta…', 'Search'),
      options: [
        for (final e in _exams)
          AppPickerOption(
            id: '${e['examID']}',
            label: '${e['exam_name'] ?? ''}',
            subtitle: '${e['year'] ?? ''}',
          ),
      ],
    );
    if (picked == null) return;
    final exam = _exams.firstWhere((e) => '${e['examID']}' == picked.id);
    setState(() {
      _exam = exam;
      _hasLoaded = false;
      _rows = const [];
    });
    onUpdated?.call();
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
            void sync() {
              if (sheetCtx.mounted) setSheet(() {});
            }

            final pad = MediaQuery.paddingOf(sheetCtx).bottom;
            return Material(
              color: palette.sheet,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + pad),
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
                            locale.t('Chuja matokeo', 'Filter results'),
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
                      value: _child == null ? null : _childName(_child),
                      placeholder: locale.t('Chagua mtoto', 'Choose child'),
                      onTap: () => _pickChild(locale, onUpdated: sync),
                    ),
                    const SizedBox(height: 12),
                    AppSheetField(
                      label: locale.t('Mwaka wa masomo', 'Academic year'),
                      value: _year == null ? null : academicYearLabel(_year!),
                      placeholder: _loadingYears
                          ? locale.t('Inapakia…', 'Loading…')
                          : locale.t('Chagua mwaka', 'Choose year'),
                      onTap: _loadingYears
                          ? null
                          : () => _pickYear(locale, onUpdated: sync),
                      enabled: !_loadingYears,
                    ),
                    const SizedBox(height: 12),
                    AppSheetField(
                      label: locale.t('Muhula', 'Term'),
                      value: _termLabel,
                      placeholder: locale.t('Chagua muhula', 'Choose term'),
                      onTap: () => _pickTerm(locale, onUpdated: sync),
                    ),
                    if (!widget.report) ...[
                      const SizedBox(height: 12),
                      AppSheetField(
                        label: locale.t('Mtihani', 'Exam'),
                        value: _exam == null ? null : '${_exam?['exam_name']}',
                        placeholder: _loadingExams
                            ? locale.t('Inapakia…', 'Loading…')
                            : locale.t('Chagua mtihani', 'Choose exam'),
                        onTap: _termId == null || _loadingExams
                            ? null
                            : () => _pickExam(locale, onUpdated: sync),
                        enabled: _termId != null && !_loadingExams,
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: _loadingResults
                            ? null
                            : () async {
                                Navigator.pop(sheetCtx);
                                final sid = '${_child?['studentID'] ?? ''}';
                                final eid = '${_exam?['examID'] ?? ''}';
                                final tid = _termId ?? '';
                                final matched = _resultCards.where((c) {
                                  final open = c['open'] is Map
                                      ? (c['open'] as Map)
                                      : const {};
                                  final cSid =
                                      '${open['student'] ?? c['studentID'] ?? ''}';
                                  final cEid =
                                      '${open['exam'] ?? c['examID'] ?? ''}';
                                  final cTerm =
                                      '${open['term'] ?? c['term'] ?? ''}';
                                  return cSid == sid &&
                                      cEid == eid &&
                                      (tid.isEmpty || cTerm == tid);
                                });
                                setState(() {
                                  if (matched.isNotEmpty) {
                                    _expandedCardKey = _cardKey(matched.first);
                                    _showingFiltered = false;
                                  } else {
                                    _expandedCardKey = null;
                                    _showingFiltered = true;
                                  }
                                });
                                await _loadResults();
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          locale.t('Angalia matokeo', 'View results'),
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

  Color _accentForStatus(String key) {
    switch (key.toLowerCase()) {
      case 'pass':
        return const Color(0xFF198754);
      case 'fail':
        return const Color(0xFFDC3545);
      case 'incomplete':
        return const Color(0xFF0B7285);
      default:
        return const Color(0xFF1565C0);
    }
  }

  Color _tintForStatus(String key) {
    switch (key.toLowerCase()) {
      case 'pass':
        return const Color(0xFFD4EDDA);
      case 'fail':
        return const Color(0xFFF8D7DA);
      case 'incomplete':
        return const Color(0xFFD1ECF1);
      default:
        return const Color(0xFFE7F1FF);
    }
  }

  Widget _buildExpandedResultView(LocaleProvider locale) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;

    if (_loadingResults) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border, width: 0.8),
        ),
        child: const Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Color(0xFF2E7D32),
            ),
          ),
        ),
      );
    }
    if (_error != null && _rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border, width: 0.8),
        ),
        child: Text(
          _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            color: AppColors.error,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    if (_rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border, width: 0.8),
        ),
        child: AppEmptyState(
          title: locale.t(
            'Hakuna matokeo yaliyochapishwa',
            'No published results',
          ),
          subtitle: locale.t(
            'Jaribu mwaka au mtihani mwingine.',
            'Try another year or exam.',
          ),
          imageHeight: 140,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border, width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ResultsSummaryPanel(
            rows: _rows,
            colourKey: _colourKey,
            onDownloadPdf: () => _downloadPdf(locale),
            downloadingPdf: _downloadingPdf,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                locale.t('Masomo', 'Subjects'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _downloadingPdf ? null : () => _downloadPdf(locale),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _downloadingPdf
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 16),
                label: Text(
                  locale.t('Pakua PDF', 'Download PDF'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._rows.where((r) => r['_summary'] != true).map((r) {
            final subjects = r['subjects'];
            if (subjects is List) {
              return Column(
                children: [
                  for (final s in subjects.whereType<Map>())
                    _SubjectResultCard(
                      title: _subjectTitle(s, locale),
                      grade: '${s['grade'] ?? s['division'] ?? ''}',
                      marks:
                          '${s['marks_display'] ?? s['marks'] ?? s['score'] ?? s['total'] ?? ''}',
                      meta: '${s['remark'] ?? s['teacher_name'] ?? ''}',
                      accent: _accentForStatus('${s['status_key'] ?? ''}'),
                      badgeBg: _tintForStatus('${s['status_key'] ?? ''}'),
                    ),
                ],
              );
            }
            return _SubjectResultCard(
              title: _subjectTitle(r, locale),
              grade: '${r['grade'] ?? r['division'] ?? ''}',
              marks:
                  '${r['marks_display'] ?? r['marks'] ?? r['average'] ?? r['total'] ?? ''}',
              meta:
                  '${r['remark'] ?? r['teacher_name'] ?? r['class_label'] ?? ''}',
              accent: _accentForStatus('${r['status_key'] ?? ''}'),
              badgeBg: _tintForStatus('${r['status_key'] ?? ''}'),
            );
          }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final activeChild = _childName(_child);
    final activeYear = _year == null ? '' : academicYearLabel(_year!);
    final subtitle = [
      if (activeChild.isNotEmpty) activeChild,
      if (activeYear.isNotEmpty) activeYear,
    ].join(' · ');

    Widget body;
    if (_loadingHub && _resultCards.isEmpty && !_hasLoaded) {
      body = const SkeletonList();
    } else if (widget.report) {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadHub,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _LogbookBannerCard(
              title: _termLabel ?? locale.t('Ripoti ya muhula', 'Term report'),
              subtitle: [
                if (activeChild.isNotEmpty) activeChild,
                if (activeYear.isNotEmpty) activeYear,
              ].join(' · '),
              expanded: _hasLoaded,
              onTap: () => _openFilterSheet(locale),
            ),
            _AnimatedResultReveal(
              open: _hasLoaded || _loadingResults,
              child: _buildExpandedResultView(locale),
            ),
          ],
        ),
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadHub,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (_showingFiltered && (_hasLoaded || _loadingResults)) ...[
              _LogbookBannerCard(
                title:
                    '${_exam?['exam_name'] ?? locale.t('Matokeo', 'Results')}',
                subtitle: [
                  if (activeChild.isNotEmpty) activeChild,
                  ?_termLabel,
                ].join(' · '),
                expanded: true,
                onTap: () => setState(() {
                  _showingFiltered = false;
                  _hasLoaded = false;
                }),
              ),
              _AnimatedResultReveal(
                open: true,
                child: _buildExpandedResultView(locale),
              ),
            ] else if (_resultCards.isNotEmpty) ...[
              Text(
                locale.t('Mitihani iliyochapishwa', 'Published exams'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              const SizedBox(height: 10),
              for (final card in _resultCards)
                Builder(
                  builder: (context) {
                    final key = _cardKey(card);
                    final isOpen = _expandedCardKey == key;
                    final cardTitle = widget.report
                        ? '${card['term_label'] ?? _termLabelFor(locale, '${card['term'] ?? ''}')}'
                        : _publishedExamTitle(card, locale);
                    // Banner: student + term only (no year / average).
                    final cardSub = widget.report
                        ? [
                            '${card['student_name'] ?? ''}'.trim(),
                            '${card['class_name'] ?? ''}'.trim(),
                          ].where((e) => e.isNotEmpty).join(' · ')
                        : [
                            '${card['student_name'] ?? ''}'.trim(),
                            _termLabelFor(locale, '${card['term'] ?? ''}'),
                            relativeTime(
                              card['published_at'] ?? card['created_at'],
                              swahili: locale.isSwahili,
                            ),
                          ].where((e) => e.isNotEmpty).join(' · ');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _LogbookBannerCard(
                            title: cardTitle,
                            subtitle: cardSub,
                            expanded: isOpen,
                            onTap: () => _toggleResultCard(card, locale),
                          ),
                          _AnimatedResultReveal(
                            open: isOpen,
                            child: _buildExpandedResultView(locale),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ] else if (!_showingFiltered) ...[
              AppEmptyState(
                title: locale.t(
                  'Hakuna matokeo yaliyochapishwa',
                  'No published results yet',
                ),
                subtitle: locale.t(
                  'Tumia kichujio juu kuchagua mwaka au mtihani.',
                  'Use the filter icon above to choose year or exam.',
                ),
                actionLabel: locale.t('Chuja matokeo', 'Filter results'),
                onAction: () => _openFilterSheet(locale),
              ),
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: widget.report
          ? locale.t('Ripoti ya mwanafunzi', 'Student report')
          : locale.t('Matokeo ya mitihani', 'Exam results'),
      subtitle: subtitle.isEmpty
          ? locale.t('Gusa kufungua matokeo', 'Tap a card to view results')
          : subtitle,
      actions: [
        IconButton(
          tooltip: locale.t('Chuja', 'Filter'),
          onPressed: () => _openFilterSheet(locale),
          icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
        ),
        if (_hasLoaded && _rows.isNotEmpty)
          IconButton(
            tooltip: locale.t('Shiriki', 'Share'),
            onPressed: () => _shareResults(locale),
            icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
          ),
      ],
      body: body,
    );
  }
}

/// Smooth animated expand/slide/fade reveal beneath the banner card.
class _AnimatedResultReveal extends StatelessWidget {
  final bool open;
  final Widget child;

  const _AnimatedResultReveal({required this.open, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: open
          ? TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeOutCubic,
              builder: (context, t, inner) => Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -12 * (1 - t)),
                  child: Transform.scale(
                    scale: 0.97 + 0.03 * t,
                    alignment: Alignment.topCenter,
                    child: inner,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: child,
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Logbook-style banner card with a crisp green interactive click-to-view pill.
class _LogbookBannerCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool expanded;
  final VoidCallback onTap;

  const _LogbookBannerCard({
    required this.title,
    required this.subtitle,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(
                Icons.assignment_turned_in_rounded,
                size: 19,
                color: Colors.white.withValues(alpha: 0.92),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? '—' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.8),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.visibility_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
                    const SizedBox(width: 3),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered summary stat cards + exact RESULT COLOUR KEY bar.
class _ResultsSummaryPanel extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  final List<Map<String, dynamic>> colourKey;
  final VoidCallback? onDownloadPdf;
  final bool downloadingPdf;

  const _ResultsSummaryPanel({
    required this.rows,
    this.colourKey = const [],
    this.onDownloadPdf,
    this.downloadingPdf = false,
  });

  Widget _statChip(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final palette = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: palette.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;

    Map<String, dynamic>? summary;
    for (final r in rows) {
      if (r['_summary'] == true) {
        summary = r;
        break;
      }
      if (r['summary'] is Map) {
        summary = (r['summary'] as Map).cast<String, dynamic>();
        break;
      }
    }
    summary ??= rows.isNotEmpty ? rows.first : null;
    final total = '${summary?['total_marks'] ?? summary?['total'] ?? ''}'
        .trim();
    final average = '${summary?['average_marks'] ?? summary?['average'] ?? ''}'
        .trim();
    final rawDiv =
        '${summary?['exam_division'] ?? summary?['total_division'] ?? summary?['division'] ?? summary?['total_grade'] ?? summary?['grade'] ?? ''}'
            .trim();
    final division = (rawDiv == '0' || rawDiv == '0.0' || rawDiv == 'null')
        ? ''
        : rawDiv;
    final rawPos = '${summary?['position'] ?? ''}'.trim();
    final position = rawPos == 'null' || rawPos.isEmpty ? '' : rawPos;

    final stats = <(String, String, Color)>[
      if (total.isNotEmpty)
        (locale.t('Jumla', 'Total'), total, const Color(0xFF1565C0)),
      if (average.isNotEmpty)
        (locale.t('Wastani', 'Average'), '$average%', const Color(0xFF198754)),
      if (division.isNotEmpty)
        (locale.t('Divisheni', 'Division'), division, const Color(0xFF6A1B9A)),
      if (position.isNotEmpty)
        (locale.t('Nafasi', 'Position'), position, AppColors.primary),
    ];

    String labelFor(String key, String fallback) {
      for (final c in colourKey) {
        if ('${c['key'] ?? ''}'.toLowerCase() == key) {
          final lbl = '${c['label'] ?? ''}'.trim();
          if (lbl.isNotEmpty) return lbl;
        }
      }
      return fallback;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stats.isNotEmpty)
          Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _statChip(context, stats[i].$1, stats[i].$2, stats[i].$3),
              ],
            ],
          ),
        const SizedBox(height: 14),
        Text(
          locale.t('UFUNGUO WA RANGI ZA MATOKEO', 'RESULT COLOUR KEY'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: ink,
          ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  color: const Color(0xFFD4EDDA),
                  child: Text(
                    labelFor('pass', 'Pass'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  color: const Color(0xFFF8D7DA),
                  child: Text(
                    labelFor('fail', 'Fail'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  color: const Color(0xFFD1ECF1),
                  child: Text(
                    labelFor('incomplete', 'Incomplete'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubjectResultCard extends StatelessWidget {
  final String title;
  final String grade;
  final String marks;
  final String meta;
  final Color accent;
  final Color badgeBg;

  const _SubjectResultCard({
    required this.title,
    required this.grade,
    required this.marks,
    required this.meta,
    this.accent = const Color(0xFF1565C0),
    this.badgeBg = const Color(0xFFE7F1FF),
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = palette.isDark ? palette.text : Colors.black;
    final cleanMarks = marks.trim();
    final cleanGrade = grade.trim();
    final scoreText = [
      if (cleanMarks.isNotEmpty) cleanMarks,
      if (cleanGrade.isNotEmpty) cleanGrade,
    ].join(' - ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: palette.page,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.border, width: 0.8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.menu_book_rounded, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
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
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: ink,
                      ),
                    ),
                    if (meta.trim().isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (scoreText.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    scoreText,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: palette.isDark ? accent : Colors.black,
                    ),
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

/// Built-in PDF viewer with Save to Device (Android SAF), Open, and Share.
class _ResultPdfViewerScreen extends StatefulWidget {
  final String title;
  final String filename;
  final Uint8List bytes;

  const _ResultPdfViewerScreen({
    required this.title,
    required this.filename,
    required this.bytes,
  });

  @override
  State<_ResultPdfViewerScreen> createState() => _ResultPdfViewerScreenState();
}

class _ResultPdfViewerScreenState extends State<_ResultPdfViewerScreen> {
  late final PdfControllerPinch _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = PdfControllerPinch(
      document: PdfDocument.openData(widget.bytes),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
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
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: locale.t('Hifadhi PDF', 'Save PDF'),
        fileName: widget.filename,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: widget.bytes,
      );
      if (!mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        showAppToast(
          context,
          locale.t('PDF imehifadhiwa', 'PDF saved successfully'),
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

  Future<void> _sharePdf() async {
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
          tooltip: locale.t('Hifadhi PDF', 'Save PDF'),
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
          tooltip: locale.t('Shiriki PDF', 'Share PDF'),
          onPressed: _sharePdf,
          icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
        ),
      ],
      body: PdfViewPinch(controller: _controller),
    );
  }
}
