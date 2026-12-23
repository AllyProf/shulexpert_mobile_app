import 'package:http/http.dart' as http;

import '../../../core/api/api_client.dart';
import '../../../core/api/api_config.dart';

class ParentApi {
  final ApiClient client;

  ParentApi(this.client);

  Future<Map<String, dynamic>> dashboard() => client.get('/parent/dashboard');

  Future<Map<String, dynamic>> children() => client.get('/parent/children');

  Future<Map<String, dynamic>> profile() => client.get('/parent/profile');

  Future<Map<String, dynamic>> notifications({int limit = 100}) =>
      client.get('/parent/notifications', query: {'limit': '$limit'});

  Future<Map<String, dynamic>> services() => client.get('/parent/services');

  Future<Map<String, dynamic>> markNotificationsRead(
    Map<String, dynamic> body,
  ) {
    return client.post('/parent/notifications/read', body: body);
  }

  Future<Map<String, dynamic>> resultsHub({int? studentId}) {
    return client.get(
      '/parent/results/hub',
      query: studentId == null ? null : {'student': '$studentId'},
    );
  }

  Future<Map<String, dynamic>> results({
    required String studentId,
    required String term,
    required String type,
    String? year,
    String? academicYearId,
    String? examId,
  }) {
    final query = <String, String>{
      'student': studentId,
      'term': term,
      'type': type,
    };
    if (academicYearId != null && academicYearId.isNotEmpty) {
      query['academic_yearID'] = academicYearId;
    }
    if (year != null && year.isNotEmpty) query['year'] = year;
    if (examId != null && examId.isNotEmpty) query['exam'] = examId;
    return client.get('/parent/results', query: query);
  }

  Future<http.Response> resultsPdf(String pdfEndpoint) {
    var path = pdfEndpoint.trim();
    if (path.toUpperCase().startsWith('GET ')) {
      path = path.substring(4).trim();
    }
    String url;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final parsed = Uri.parse(path);
      final root = Uri.parse(ApiConfig.serverRoot);
      if (parsed.host == 'localhost' ||
          parsed.host == '127.0.0.1' ||
          parsed.host == '0.0.0.0' ||
          parsed.host != root.host) {
        url = parsed
            .replace(scheme: root.scheme, host: root.host, port: root.port)
            .toString();
      } else {
        url = path;
      }
    } else {
      if (!path.startsWith('/')) path = '/$path';
      if (path.startsWith('/api/')) {
        url = '${ApiConfig.serverRoot}$path';
      } else if (path.startsWith('/parent/')) {
        url = '${ApiConfig.baseUrl}$path';
      } else {
        url = '${ApiConfig.baseUrl}/parent$path';
      }
    }
    return client.getBytes(url, timeout: const Duration(seconds: 60));
  }

  Future<http.Response> resultsPdfByQuery({
    required String studentId,
    required String type,
    String? term,
    String? year,
    String? examId,
  }) {
    final query = <String, String>{
      'student': studentId,
      'type': type,
    };
    if (examId != null && examId.isNotEmpty) query['exam'] = examId;
    if (term != null && term.isNotEmpty) query['term'] = term;
    if (year != null && year.isNotEmpty) query['year'] = year;
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}/parent/results/pdf',
    ).replace(queryParameters: query);
    return client.getBytes(
      uri.toString(),
      timeout: const Duration(seconds: 60),
    );
  }

  Future<Map<String, dynamic>> reportsHub({int? studentId}) {
    return client.get(
      '/parent/reports/hub',
      query: studentId == null ? null : {'student': '$studentId'},
    );
  }

  Future<Map<String, dynamic>> reports({
    required String studentId,
    required String term,
    String? year,
    String? academicYearId,
  }) {
    final query = <String, String>{
      'student': studentId,
      'term': term,
    };
    if (academicYearId != null && academicYearId.isNotEmpty) {
      query['academic_yearID'] = academicYearId;
    }
    if (year != null && year.isNotEmpty) query['year'] = year;
    return client.get('/parent/reports', query: query);
  }

  Future<http.Response> reportsPdfByQuery({
    required String studentId,
    required String term,
    String? year,
  }) {
    final query = <String, String>{
      'student': studentId,
      'type': 'report',
      'term': term,
    };
    if (year != null && year.isNotEmpty) query['year'] = year;
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}/parent/reports/pdf',
    ).replace(queryParameters: query);
    return client.getBytes(
      uri.toString(),
      timeout: const Duration(seconds: 60),
    );
  }

  Future<Map<String, dynamic>> academicYears({int? studentId}) {
    return client.get(
      '/parent/academic-years',
      query: studentId == null ? null : {'student': '$studentId'},
    );
  }

  Future<Map<String, dynamic>> exams({
    required String term,
    String? academicYearId,
    String? year,
  }) {
    final query = <String, String>{'term': term};
    if (academicYearId != null) query['academic_yearID'] = academicYearId;
    if (year != null) query['year'] = year;
    return client.get('/parent/exams', query: query);
  }

  Future<Map<String, dynamic>> attendanceOverview({
    required int month,
    required int year,
    String q = '',
  }) {
    return client.get(
      '/parent/attendance/overview',
      query: {'month': '$month', 'year': '$year', if (q.isNotEmpty) 'q': q},
    );
  }

  Future<Map<String, dynamic>> attendanceStudent({
    required int studentId,
    required int month,
    required int year,
  }) {
    return client.get(
      '/parent/attendance/students/$studentId',
      query: {'month': '$month', 'year': '$year'},
    );
  }

  Future<Map<String, dynamic>> fingerprintAttendance({
    required int month,
    required int year,
    String q = '',
  }) {
    return client.get(
      '/parent/fingerprint-attendance',
      query: {'month': '$month', 'year': '$year', if (q.isNotEmpty) 'q': q},
    );
  }

  Future<Map<String, dynamic>> fingerprintStudent({
    required int studentId,
    required int month,
    required int year,
  }) {
    return client.get(
      '/parent/fingerprint-attendance/students/$studentId',
      query: {'month': '$month', 'year': '$year'},
    );
  }

  Future<Map<String, dynamic>> payments({
    String? year,
    String? studentId,
    String? feeType,
    String? search,
  }) {
    return client.get(
      '/parent/payments',
      query: {
        if (year != null) 'year': year,
        if (studentId != null) 'student': studentId,
        if (feeType != null && feeType.isNotEmpty) 'fee_type': feeType,
        if (search != null && search.isNotEmpty) 'search': search,
      },
    );
  }

  Future<Map<String, dynamic>> feesSummary({
    int? academicYearId,
    String? year,
  }) {
    return client.get(
      '/parent/fees-summary',
      query: {
        if (academicYearId != null) 'academic_yearID': '$academicYearId',
        if (academicYearId == null && year != null && year.isNotEmpty)
          'year': year,
      },
    );
  }

  Future<Map<String, dynamic>> requestControlNumber(int studentId) {
    return client.post('/parent/students/$studentId/control-number');
  }

  Future<Map<String, dynamic>> subjects(int studentId) {
    return client.get('/parent/students/$studentId/subjects');
  }

  Future<Map<String, dynamic>> electSubject({
    required int studentId,
    required int classSubjectId,
  }) {
    return client.post(
      '/parent/subjects/elect',
      body: {'studentID': studentId, 'classSubjectID': classSubjectId},
    );
  }

  Future<Map<String, dynamic>> deselectSubject({
    required int studentId,
    required int classSubjectId,
  }) {
    return client.post(
      '/parent/subjects/deselect',
      body: {'studentID': studentId, 'classSubjectID': classSubjectId},
    );
  }

  Future<Map<String, dynamic>> learning({required String kind}) {
    return client.get('/parent/learning', query: {'kind': kind});
  }

  Future<Map<String, dynamic>> learningSubjects({
    required int studentId,
    required String kind,
  }) {
    return client.get(
      '/parent/learning/students/$studentId/subjects',
      query: {'kind': kind},
    );
  }

  Future<Map<String, dynamic>> learningFiles({
    required int studentId,
    required int classSubjectId,
    required String kind,
  }) {
    return client.get(
      '/parent/learning/students/$studentId/subjects/$classSubjectId',
      query: {'kind': kind},
    );
  }

  String _resolveParentFileUrl(String raw, String fallbackUrl) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallbackUrl;
    var path = trimmed;
    if (path.toUpperCase().startsWith('GET ')) {
      path = path.substring(4).trim();
    }
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final parsed = Uri.parse(path);
      final root = Uri.parse(ApiConfig.serverRoot);
      return parsed.host != root.host
          ? parsed
                .replace(scheme: root.scheme, host: root.host, port: root.port)
                .toString()
          : path;
    }
    if (!path.startsWith('/')) path = '/$path';
    if (path.startsWith('/api/')) {
      return '${ApiConfig.serverRoot}$path';
    }
    if (path.startsWith('/parent/')) {
      return '${ApiConfig.baseUrl}$path';
    }
    return '${ApiConfig.baseUrl}/parent$path';
  }

  Future<Map<String, dynamic>> homePackages() =>
      client.get('/parent/home-packages');

  Future<Map<String, dynamic>> homePackageHoliday(int holidayId) {
    return client.get('/parent/home-packages/holidays/$holidayId');
  }

  Future<Map<String, dynamic>> homePackageSubjects({
    required int holidayId,
    required int studentId,
  }) {
    return client.get(
      '/parent/home-packages/holidays/$holidayId/students/$studentId/subjects',
    );
  }

  Future<Map<String, dynamic>> homePackageSubjectFiles({
    required int holidayId,
    required int studentId,
    required int classSubjectId,
  }) {
    return client.get(
      '/parent/home-packages/holidays/$holidayId/students/$studentId/subjects/$classSubjectId',
    );
  }

  Future<http.Response> homePackageFile(
    int homePackageId, {
    bool inline = false,
    String? directUrl,
  }) {
    final fallback =
        '${ApiConfig.baseUrl}/parent/files/home-packages/$homePackageId${inline ? '?inline=1' : ''}';
    final url = _resolveParentFileUrl(directUrl ?? '', fallback);
    return client.getBytes(url, timeout: const Duration(seconds: 60));
  }

  Future<Map<String, dynamic>> pastPapers() =>
      client.get('/parent/past-papers');

  Future<Map<String, dynamic>> pastPaperSubjects(int studentId) {
    return client.get('/parent/past-papers/students/$studentId/subjects');
  }

  Future<Map<String, dynamic>> pastPaperFiles({
    required int studentId,
    required int classSubjectId,
  }) {
    return client.get(
      '/parent/past-papers/students/$studentId/subjects/$classSubjectId',
    );
  }

  Future<http.Response> pastPaperFile(
    int noteId, {
    bool inline = false,
    String? directUrl,
  }) {
    final fallback =
        '${ApiConfig.baseUrl}/parent/files/past-papers/$noteId${inline ? '?inline=1' : ''}';
    final url = _resolveParentFileUrl(directUrl ?? '', fallback);
    return client.getBytes(url, timeout: const Duration(seconds: 60));
  }

  Future<Map<String, dynamic>> notes() => client.get('/parent/notes');

  Future<Map<String, dynamic>> noteSubjects(int studentId) {
    return client.get('/parent/notes/students/$studentId/subjects');
  }

  Future<Map<String, dynamic>> noteFiles({
    required int studentId,
    required int classSubjectId,
  }) {
    return client.get(
      '/parent/notes/students/$studentId/subjects/$classSubjectId',
    );
  }

  Future<http.Response> noteFile(
    int noteId, {
    bool inline = false,
    String? directUrl,
  }) {
    final fallback =
        '${ApiConfig.baseUrl}/parent/files/notes/$noteId${inline ? '?inline=1' : ''}';
    final url = _resolveParentFileUrl(directUrl ?? '', fallback);
    return client.getBytes(url, timeout: const Duration(seconds: 60));
  }

  Future<Map<String, dynamic>> permissions({
    String? status,
    String filterType = 'all',
  }) {
    return client.get(
      '/parent/permissions',
      query: {'filter_type': filterType, if (status != null) 'status': status},
    );
  }

  Future<Map<String, dynamic>> submitPermission({
    required Map<String, String> fields,
    List<http.MultipartFile> files = const [],
  }) {
    return client.postMultipart(
      '/parent/permissions',
      fields: fields,
      files: files,
    );
  }

  Future<Map<String, dynamic>> markPermissionsRead(String status) {
    return client.post('/parent/permissions/read', body: {'status': status});
  }

  Future<Map<String, dynamic>> announcements() =>
      client.get('/parent/announcements');

  Future<Map<String, dynamic>> announcement(int id) =>
      client.get('/parent/announcements/$id');

  Future<Map<String, dynamic>> markAnnouncementsRead({List<int>? ids}) {
    return client.post(
      '/parent/announcements/read',
      body: {'ids': ids ?? const <int>[]},
    );
  }

  Future<Map<String, dynamic>> pocketMoney() =>
      client.get('/parent/pocket-money');

  Future<Map<String, dynamic>> pocketMoneyStudent(
    int studentId, {
    String type = 'all',
    int page = 1,
  }) {
    return client.get(
      '/parent/pocket-money/students/$studentId',
      query: {
        if (type.isNotEmpty) 'type': type,
        if (page > 1) 'page': '$page',
      },
    );
  }
}
