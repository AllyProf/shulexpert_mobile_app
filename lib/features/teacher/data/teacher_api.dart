import 'package:http/http.dart' as http;

import '../../../core/api/api_client.dart';
import '../../../core/api/api_config.dart';

/// Teacher mobile API (`/api/v1/teacher/*`). Validation and permissions are
/// enforced by the server; the app only sends the business fields.
class TeacherApi {
  final ApiClient client;

  /// Route prefix for the shared endpoints (generic pages, store requisitions,
  /// suggestions / incidents). Teachers use `/teacher`; Matron / Patron staff
  /// use `/staff` — same screens, different backend namespace.
  final String Function() basePath;

  TeacherApi(this.client, {String Function()? basePath})
    : basePath = basePath ?? (() => '/teacher');

  Map<String, String> _q(Map<String, Object?> raw) => {
    for (final e in raw.entries)
      if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
  };

  // ---- generic access to any /teacher/* endpoint -------------------------
  /// Resolves a capabilities `api_prefix` / action path onto `/api/v1`.
  String resolveApiPath(String path) {
    var p = path.trim();
    if (p.startsWith('/api/v1')) p = p.substring(7);
    if (p.isEmpty) return '${basePath()}/dashboard';
    if (!p.startsWith('/')) p = '/$p';
    const owned = [
      '/teacher/',
      '/staff/',
      '/transport',
      '/hostel',
      '/watchman',
      '/auth',
      '/parent',
      '/board',
      '/announcements',
      '/pocket-money',
    ];
    for (final root in owned) {
      if (p == root || p.startsWith(root)) return p;
    }
    return '${basePath()}$p';
  }

  Future<Map<String, dynamic>> page(
    String path, {
    Map<String, Object?> query = const {},
  }) => client.get(resolveApiPath(path), query: _q(query));

  Future<Map<String, dynamic>> send(
    String path, [
    Map<String, dynamic>? body,
  ]) => client.post('${basePath()}$path', body: body ?? <String, dynamic>{});

  Future<Map<String, dynamic>> update(
    String path, [
    Map<String, dynamic>? body,
  ]) => client.put('${basePath()}$path', body: body ?? <String, dynamic>{});

  Future<Map<String, dynamic>> upload(
    String path, {
    Map<String, Object?> fields = const {},
    List<http.MultipartFile> files = const [],
  }) => client.postMultipart(
    '${basePath()}$path',
    fields: _q(fields),
    files: files,
  );

  Future<Map<String, dynamic>> remove(String path) =>
      client.delete('${basePath()}$path');

  /// Authenticated file download (PDF / Excel / attachments).
  Future<http.Response> download(
    String path, {
    Map<String, Object?> query = const {},
  }) {
    final uri = Uri.parse('${ApiConfig.baseUrl}${basePath()}$path')
        .replace(queryParameters: _q(query).isEmpty ? null : _q(query));
    return client.getBytes(uri.toString());
  }

  /// Authenticated binary download via POST (bulk PDF, etc.).
  Future<http.Response> downloadPost(
    String path, [
    Map<String, dynamic>? body,
  ]) => client.postBytes('${basePath()}$path', body: body);

  // ---- account -----------------------------------------------------------
  Future<Map<String, dynamic>> capabilities() =>
      client.get('/teacher/capabilities');
  Future<Map<String, dynamic>> assignments() =>
      client.get('/teacher/assignments');
  Future<Map<String, dynamic>> dashboard() => client.get('/teacher/dashboard');
  Future<Map<String, dynamic>> profile() => client.get('/teacher/profile');

  /// Mark one dashboard / rejection notification as read.
  Future<Map<String, dynamic>> markNotificationRead({
    required dynamic id,
    String? source,
  }) => client.post(
    '/teacher/notifications/read',
    body: {
      'id': id,
      'notificationID': id,
      if (source != null && source.isNotEmpty) 'source': source,
    },
  );

  Future<Map<String, dynamic>> markAllNotificationsRead() =>
      client.post('/teacher/notifications/read-all', body: {'source': 'all'});

  // ---- sessions & attendance --------------------------------------------
  Future<Map<String, dynamic>> sessions({int week = 0}) =>
      client.get('/teacher/sessions', query: _q({'week': week}));

  Future<Map<String, dynamic>> sessionStudents(int sessionId, String date) =>
      client.get(
        '/teacher/sessions/students',
        query: _q({'session_timetableID': sessionId, 'attendance_date': date}),
      );

  Future<Map<String, dynamic>> sessionAttendance(int sessionId, String date) =>
      client.get(
        '/teacher/sessions/attendance',
        query: _q({'session_timetableID': sessionId, 'attendance_date': date}),
      );

  Future<Map<String, dynamic>> saveSessionAttendance({
    required int sessionId,
    required String date,
    required List<Map<String, dynamic>> attendance,
    required bool isUpdate,
  }) => client.post(
    '/teacher/sessions/attendance',
    body: {
      'session_timetableID': sessionId,
      'attendance_date': date,
      'attendance': attendance,
      'is_update': isUpdate,
    },
  );

  /// Gate before opening a lesson plan from My Sessions.
  Future<Map<String, dynamic>> sessionAttendanceStats({
    required int sessionId,
    required String date,
  }) => client.get(
    '/teacher/sessions/attendance-stats',
    query: _q({
      'session_timetableID': sessionId,
      'date': date,
      'lesson_date': date,
    }),
  );

  /// Prefill for Assign Task modal (locked date/time, can_assign gate).
  Future<Map<String, dynamic>> sessionTaskForm({
    required int sessionId,
    required String date,
  }) => client.get(
        '/teacher/sessions/tasks/form',
        query: _q({
          'session_timetableID': sessionId,
          'task_date': date,
        }),
      );

  Future<Map<String, dynamic>> assignSessionTask({
    required int sessionId,
    required String date,
    required String topic,
    required String taskDescription,
    String? subtopic,
  }) => client.post(
    '/teacher/sessions/tasks',
    body: {
      'session_timetableID': sessionId,
      'task_date': date,
      'topic': topic,
      'task_description': taskDescription,
      if (subtopic != null && subtopic.isNotEmpty) 'subtopic': subtopic,
    },
  );

  /// Resubmit a rejected task (`status=rejected` / `can_edit=true`).
  /// Primary: `POST /tasks/{id}/resubmit` (alias: `/sessions/tasks/{id}`).
  Future<Map<String, dynamic>> resubmitSessionTask({
    required int taskId,
    required String topic,
    required String taskDescription,
    String? subtopic,
  }) => client.post(
        '/teacher/tasks/$taskId/resubmit',
        body: {
          'topic': topic,
          'task_description': taskDescription,
          if (subtopic != null && subtopic.isNotEmpty) 'subtopic': subtopic,
        },
      );

  // ---- My Tasks (session tasks list) ------------------------------------
  Future<Map<String, dynamic>> myTasksHub({String? status, String? date}) =>
      client.get(
        '/teacher/tasks/hub',
        query: _q({'status': status, 'date': date}),
      );

  Future<Map<String, dynamic>> myTasksList({String? status, String? date}) =>
      client.get(
        '/teacher/tasks',
        query: _q({'status': status, 'date': date}),
      );

  Future<Map<String, dynamic>> myTaskDetail(int taskId) =>
      client.get('/teacher/tasks/$taskId');

  Future<Map<String, dynamic>> myTaskEditForm(int taskId) =>
      client.get('/teacher/tasks/$taskId/edit');

  Future<Map<String, dynamic>> timetable() =>
      client.get('/teacher/timetable');

  // ---- GPS system attendance (`/teacher` or `/staff`) -------------------
  Future<Map<String, dynamic>> systemAttendanceHub({String? deviceKey}) =>
      page('/system-attendance', query: {'device_key': deviceKey});

  Future<Map<String, dynamic>> systemAttendanceCheckIn(
    Map<String, dynamic> body,
  ) => send('/system-attendance/check-in', body);

  Future<Map<String, dynamic>> systemAttendanceCheckOut(
    Map<String, dynamic> body,
  ) => send('/system-attendance/check-out', body);

  Future<Map<String, dynamic>> systemAttendanceSync(
    List<Map<String, dynamic>> records,
  ) => send('/system-attendance/sync', {'records': records});

  Future<Map<String, dynamic>> systemAttendanceHistory({
    String filterType = 'month',
    String? date,
    int? month,
    int? year,
    String? from,
    String? to,
  }) => page(
    '/system-attendance/history',
    query: {
      'filter_type': filterType,
      'date': date,
      'month': month,
      'year': year,
      'from': from,
      'to': to,
    },
  );

  // ---- home packages ----------------------------------------------------
  Future<Map<String, dynamic>> homePackageSubjects() =>
      client.get('/teacher/home-packages/subjects');

  Future<Map<String, dynamic>> homePackageHolidays(int classSubjectId) =>
      client.get(
        '/teacher/home-packages/holidays',
        query: _q({'class_subjectID': classSubjectId}),
      );

  Future<Map<String, dynamic>> homePackages(
    int classSubjectId, {
    int? holidayId,
  }) => client.get(
    '/teacher/home-packages',
    query: _q({
      'class_subjectID': classSubjectId,
      'holidayID': holidayId,
    }),
  );

  Future<Map<String, dynamic>> uploadHomePackage({
    required int classSubjectId,
    required int holidayId,
    String? title,
    required http.MultipartFile file,
  }) => upload(
    '/home-packages',
    fields: {
      'class_subjectID': classSubjectId,
      'holidayID': holidayId,
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    },
    files: [file],
  );

  Future<Map<String, dynamic>> updateHomePackage({
    required int homePackageId,
    int? classSubjectId,
    int? holidayId,
    String? title,
    http.MultipartFile? file,
  }) => upload(
    '/home-packages/$homePackageId',
    fields: {
      if (classSubjectId != null) 'class_subjectID': classSubjectId,
      if (holidayId != null) 'holidayID': holidayId,
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    },
    files: file == null ? const [] : [file],
  );

  Future<Map<String, dynamic>> deleteHomePackage(int homePackageId) =>
      remove('/home-packages/$homePackageId');

  // ---- subject notes / past papers --------------------------------------
  /// [kind] is `note` or `past_paper`. Past Papers use `/past-papers/*` only.
  String _noteBase(String kind) =>
      kind == 'past_paper' ? '/past-papers' : '/subject-notes';

  Future<Map<String, dynamic>> subjectNoteSubjects({String kind = 'note'}) =>
      client.get('/teacher${_noteBase(kind)}/subjects');

  Future<Map<String, dynamic>> subjectNotes(
    int classSubjectId, {
    String kind = 'note',
  }) => client.get(
    '/teacher${_noteBase(kind)}',
    query: _q({'class_subjectID': classSubjectId}),
  );

  Future<Map<String, dynamic>> uploadSubjectNote({
    required int classSubjectId,
    required String title,
    required http.MultipartFile file,
    String kind = 'note',
    bool applyToAll = false,
  }) => upload(
    _noteBase(kind),
    fields: {
      'class_subjectID': classSubjectId,
      'title': title.trim(),
      if (applyToAll) 'apply_to_all': '1',
    },
    files: [file],
  );

  /// Multi upload (`titles[i]` + `files[i]`), same as web “add another”.
  Future<Map<String, dynamic>> uploadSubjectNotesMulti({
    required int classSubjectId,
    required List<String> titles,
    required List<({String path, String filename})> files,
    String kind = 'note',
    bool applyToAll = false,
  }) async {
    assert(titles.length == files.length && titles.isNotEmpty);
    final mps = <http.MultipartFile>[
      for (var i = 0; i < files.length; i++)
        await http.MultipartFile.fromPath(
          'files[$i]',
          files[i].path,
          filename: files[i].filename,
        ),
    ];
    return upload(
      _noteBase(kind),
      fields: {
        'class_subjectID': classSubjectId,
        for (var i = 0; i < titles.length; i++)
          'titles[$i]': titles[i].trim(),
        if (applyToAll) 'apply_to_all': '1',
      },
      files: mps,
    );
  }

  Future<Map<String, dynamic>> updateSubjectNote({
    required int noteId,
    required String title,
    http.MultipartFile? file,
    String kind = 'note',
  }) => upload(
    '${_noteBase(kind)}/$noteId',
    fields: {'title': title.trim()},
    files: file == null ? const [] : [file],
  );

  Future<Map<String, dynamic>> deleteSubjectNote(
    int noteId, {
    String kind = 'note',
  }) => remove('${_noteBase(kind)}/$noteId');

  // ---- subject students (read-only) -------------------------------------
  Future<Map<String, dynamic>> subjectStudentSubjects() =>
      client.get('/teacher/subject-students/subjects');

  Future<Map<String, dynamic>> subjectStudents(
    int classSubjectId, {
    bool allSubclasses = false,
  }) => client.get(
    '/teacher/subject-students',
    query: _q({
      'class_subjectID': classSubjectId,
      if (allSubclasses) 'all_subclasses': 1,
    }),
  );

  // ---- subject results (My Subjects → Add / Edit / View) ----------------
  Future<Map<String, dynamic>> subjectResultsSubjects() =>
      client.get('/teacher/subject-results/subjects');

  Future<Map<String, dynamic>> subjectResultsEditSubjects() =>
      client.get('/teacher/subject-results/edit/subjects');

  Future<Map<String, dynamic>> subjectResultsViewSubjects() =>
      client.get('/teacher/subject-results/view/subjects');

  Future<Map<String, dynamic>> subjectResultsHub(int classSubjectId) =>
      client.get(
        '/teacher/subject-results/hub',
        query: _q({'class_subjectID': classSubjectId}),
      );

  Future<Map<String, dynamic>> subjectResultsEditHub(int classSubjectId) =>
      client.get(
        '/teacher/subject-results/edit/hub',
        query: _q({'class_subjectID': classSubjectId}),
      );

  Future<Map<String, dynamic>> subjectResultsViewHub(int classSubjectId) =>
      client.get(
        '/teacher/subject-results/view/hub',
        query: _q({'class_subjectID': classSubjectId}),
      );

  /// Existing marks for Edit Result (required before editing).
  Future<Map<String, dynamic>> subjectResultsEditMarks({
    required int classSubjectId,
    required int examId,
    int? componentId,
    Object? testWeek,
  }) => client.get(
    '/teacher/subject-results/edit/marks',
    query: _q({
      'class_subjectID': classSubjectId,
      'examID': examId,
      if (componentId != null) 'componentID': componentId,
      if (testWeek != null) 'test_week': testWeek,
    }),
  );

  /// Read-only marks for View Results.
  Future<Map<String, dynamic>> subjectResultsViewMarks({
    required int classSubjectId,
    required int examId,
    int? componentId,
    Object? testWeek,
    bool allSubclasses = false,
  }) => client.get(
    '/teacher/subject-results/view/marks',
    query: _q({
      'class_subjectID': classSubjectId,
      'examID': examId,
      if (componentId != null) 'componentID': componentId,
      if (testWeek != null) 'test_week': testWeek,
      if (allSubclasses) 'all_subclasses': 1,
    }),
  );

  /// Preferred save for My Subjects (supports duo `componentID`, `test_week`).
  Future<Map<String, dynamic>> saveSubjectResults({
    required int classSubjectId,
    required int examId,
    required List<Map<String, dynamic>> results,
    int? componentId,
    Object? testWeek,
    bool allSubclasses = false,
  }) => client.post(
    '/teacher/subject-results/save',
    body: {
      'class_subjectID': classSubjectId,
      'examID': examId,
      'componentID': componentId,
      'test_week': testWeek,
      'all_subclasses': allSubclasses ? 1 : 0,
      'results': results,
    },
  );

  // ---- subjects & results -----------------------------------------------
  Future<Map<String, dynamic>> subjects() => client.get('/teacher/subjects');

  Future<Map<String, dynamic>> examinations(
    int classSubjectId, {
    bool forView = true,
  }) => client.get(
    '/teacher/subjects/$classSubjectId/examinations',
    query: _q({'for_view': forView ? 1 : null}),
  );

  Future<Map<String, dynamic>> results(
    int classSubjectId, {
    int? examId,
    int? componentId,
  }) => client.get(
    examId == null
        ? '/teacher/subjects/$classSubjectId/results'
        : '/teacher/subjects/$classSubjectId/results/$examId',
    query: _q({
      if (componentId != null) 'componentID': componentId,
    }),
  );

  Future<Map<String, dynamic>> saveResults({
    required int classSubjectId,
    required int examId,
    required List<Map<String, dynamic>> results,
    int? componentId,
    Object? testWeek,
  }) => client.post(
    '/teacher/results/save',
    body: {
      'class_subjectID': classSubjectId,
      'class_subject_id': classSubjectId,
      'examID': examId,
      'exam_id': examId,
      'componentID': componentId,
      'test_week': testWeek,
      'results': results,
    },
  );

  // ---- exams module ------------------------------------------------------
  Future<Map<String, dynamic>> examsIndex() => client.get('/teacher/exams');

  Future<Map<String, dynamic>> addResultsHub() =>
      client.get('/teacher/add-results');

  Future<Map<String, dynamic>> resolveClassSubject({
    required int classId,
    required int subjectId,
    Object? subclassId,
  }) => client.get(
    '/teacher/add-results/class-subject',
    query: _q({
      'classID': classId,
      'subjectID': subjectId,
      'subclassID': subclassId,
    }),
  );

  Future<Map<String, dynamic>> superviseExams({
    String category = 'all',
    int? year,
  }) => client.get(
    '/teacher/exams/supervise',
    query: _q({'category': category, 'year': year}),
  );

  Future<Map<String, dynamic>> superviseStudents(Map<String, Object?> query) =>
      client.get('/teacher/exams/supervise/students', query: _q(query));

  Future<Map<String, dynamic>> superviseTakeAttendance(
    Map<String, Object?> query,
  ) => client.get('/teacher/exams/supervise/take-attendance', query: _q(query));

  Future<Map<String, dynamic>> saveExamAttendance({
    required int examId,
    required int subjectId,
    required String date,
    required List<Map<String, dynamic>> attendance,
  }) => client.post(
    '/teacher/exams/$examId/attendance',
    body: {'subjectID': subjectId, 'date': date, 'attendance': attendance},
  );

  Future<Map<String, dynamic>> examPapers() =>
      client.get('/teacher/exam-papers');

  Future<Map<String, dynamic>> examPapersMine() =>
      client.get('/teacher/exam-papers/mine');

  Future<Map<String, dynamic>> updateExamPaper(
    int examPaperId, {
    required Map<String, Object?> fields,
    List<http.MultipartFile> files = const [],
  }) =>
      upload('/exam-papers/$examPaperId/update', fields: fields, files: files);

  Future<Map<String, dynamic>> resubmitExamPaper(int examPaperId) =>
      send('/exam-papers/$examPaperId/resubmit');

  Future<Map<String, dynamic>> examPaperApprovals({
    Map<String, Object?> query = const {},
  }) => client.get('/teacher/exam-paper-approvals', query: _q(query));

  Future<Map<String, dynamic>> submitPaperApproval({
    required int examPaperId,
    required String action,
    required int logId,
    String? comment,
    String? rejectionReason,
  }) => client.post(
    '/teacher/exam-paper-approvals/$examPaperId',
    body: {
      'action': action,
      'paper_approval_log_id': logId,
      'paper_approval_logID': logId,
      if (comment != null && comment.isNotEmpty) 'approval_comment': comment,
      if (rejectionReason != null && rejectionReason.isNotEmpty)
        'rejection_reason': rejectionReason,
    },
  );

  Future<Map<String, dynamic>> reviewExamPaper(int examPaperId) =>
      client.get('/teacher/exam-paper-approvals/$examPaperId/review');

  // ---- result approvals (Academic / marks — NOT paper approvals) ---------
  Future<Map<String, dynamic>> resultApprovals() =>
      client.get('/teacher/result-approvals');

  Future<Map<String, dynamic>> resultApprovalHub(
    int examId, {
    Map<String, Object?> query = const {},
  }) => client.get(
    '/teacher/result-approvals/$examId',
    query: _q(query),
  );

  Future<Map<String, dynamic>> resultApprovalChain(int examId) =>
      client.get('/teacher/result-approvals/$examId/chain');

  Future<Map<String, dynamic>> resultApprovalFiltered(
    int examId, {
    Map<String, Object?> query = const {},
  }) => client.get(
    '/teacher/result-approvals/$examId/filtered',
    query: _q(query),
  );

  Future<Map<String, dynamic>> resultApprovalClassTeacher(int examId) =>
      client.get('/teacher/result-approvals/$examId/class-teacher');

  Future<Map<String, dynamic>> resultApprovalCoordinator(int examId) =>
      client.get('/teacher/result-approvals/$examId/coordinator');

  Future<Map<String, dynamic>> submitResultApproval({
    required int examId,
    required String action,
    String? comment,
    String? rejectionReason,
    int? subclassId,
    int? mainClassId,
  }) => client.post(
    '/teacher/result-approvals/$examId/submit',
    body: {
      'action': action,
      if (comment != null && comment.isNotEmpty) 'approval_comment': comment,
      if (rejectionReason != null && rejectionReason.isNotEmpty)
        'rejection_reason': rejectionReason,
      if (subclassId != null) 'subclass_id': subclassId,
      if (mainClassId != null) 'main_class_id': mainClassId,
    },
  );

  Future<Map<String, dynamic>> dismissResultRejection({
    int? examId,
  }) => client.post(
    '/teacher/result-approvals/dismiss-rejection',
    body: {
      if (examId != null) 'examID': examId,
      if (examId != null) 'exam_id': examId,
    },
  );

  Future<Map<String, dynamic>> examAttendanceHub() =>
      client.get('/teacher/exam-attendance');

  Future<Map<String, dynamic>> examAttendanceDetails(int id) =>
      client.get('/teacher/exam-attendance/$id');

  Future<Map<String, dynamic>> saveInvigilatorAttendance({
    required int examId,
    required int subjectId,
    required List<Map<String, dynamic>> attendance,
  }) => client.post(
    '/teacher/exam-attendance/save',
    body: {'examID': examId, 'subjectID': subjectId, 'attendance': attendance},
  );

  // ---- logbook -----------------------------------------------------------
  Future<Map<String, dynamic>> logbook() => client.get('/teacher/logbook');

  Future<Map<String, dynamic>> logbookEntries(
    int classSubjectId, {
    int? year,
  }) =>
      client.get('/teacher/logbook/$classSubjectId', query: _q({'year': year}));

  Future<Map<String, dynamic>> addLogbookEntry(Map<String, dynamic> body) =>
      client.post('/teacher/logbook/entry', body: body);

  // ---- my permissions (HR) ----------------------------------------------
  Future<Map<String, dynamic>> permissionsHub() =>
      client.get('/teacher/permissions/hub');

  /// Clean JSON lists — use these (not GET /permissions?tab=…).
  Future<Map<String, dynamic>> permissionsList({
    required String status, // pending | approved | rejected
    String filterType = 'all',
    String? dateFrom,
    String? dateTo,
    String? filterMonth,
    String? filterMonthYear,
    String? filterYear,
  }) {
    final path = switch (status) {
      'approved' => '/teacher/permissions/approved',
      'rejected' => '/teacher/permissions/rejected',
      _ => '/teacher/permissions/pending',
    };
    return client.get(
      path,
      query: _q({
        'filter_type': filterType,
        if (dateFrom != null) 'date_from': dateFrom,
        if (dateTo != null) 'date_to': dateTo,
        if (filterMonth != null) 'filter_month': filterMonth,
        if (filterMonthYear != null) 'filter_month_year': filterMonthYear,
        if (filterYear != null) 'filter_year': filterYear,
      }),
    );
  }

  @Deprecated('Use permissionsList(status: …) instead of tab bridge')
  Future<Map<String, dynamic>> permissions({String tab = 'pending'}) =>
      permissionsList(status: tab == 'request' ? 'pending' : tab);

  /// Create / resubmit permission. Prefer multipart when `attachmentPath` set.
  Future<Map<String, dynamic>> requestPermission({
    required Map<String, String> fields,
    String? attachmentPath,
  }) async {
    if (attachmentPath != null && attachmentPath.isNotEmpty) {
      return upload(
        '/permissions',
        fields: fields,
        files: [
          await http.MultipartFile.fromPath('attachment', attachmentPath),
        ],
      );
    }
    return client.post('/teacher/permissions', body: fields);
  }

  // ---- my class (class teacher / coordinator) ----------------------------
  Future<Map<String, dynamic>> myClass({bool coordinator = false}) =>
      client.get(
        '/teacher/my-class',
        query: _q({if (coordinator) 'coordinator': true}),
      );

  Future<Map<String, dynamic>> myClassManage({
    int? subclassId,
    int? classId,
    bool coordinator = false,
  }) {
    if (coordinator && classId != null) {
      return client.get(
        '/teacher/my-class/manage',
        query: _q({'classID': classId, 'coordinator': true}),
      );
    }
    return client.get('/teacher/my-class/manage/$subclassId');
  }

  Future<Map<String, dynamic>> myClassQuickRegister(
    Map<String, dynamic> body,
  ) => client.post('/teacher/my-class/quick-register', body: body);

  Future<http.Response> myClassQuickTemplate(int subclassId) => download(
        '/my-class/quick-template',
        query: {'subclass_id': subclassId},
      );

  Future<Map<String, dynamic>> myClassQuickImport({
    required int subclassId,
    required String filePath,
  }) async =>
      upload(
        '/my-class/quick-import',
        fields: {'subclass_id': '$subclassId'},
        files: [await http.MultipartFile.fromPath('file', filePath)],
      );

  Future<Map<String, dynamic>> myClassEnrollCandidates(int subclassId) =>
      client.get(
        '/teacher/my-class/enroll/candidates',
        query: _q({'subclassID': subclassId}),
      );

  Future<Map<String, dynamic>> myClassEnroll(Map<String, dynamic> body) =>
      client.post('/teacher/my-class/enroll', body: body);

  Future<Map<String, dynamic>> myClassEnrolled(int subclassId) => client.get(
        '/teacher/my-class/enroll/enrolled',
        query: _q({'subclassID': subclassId}),
      );

  Future<Map<String, dynamic>> myClassEnrollRemove(
    Map<String, dynamic> body,
  ) =>
      client.post('/teacher/my-class/enroll/remove', body: body);

  /// Class Students hub — stats + Active/Other tab meta + preview.
  Future<Map<String, dynamic>> myClassStudentsHub({
    int? subclassId,
    int? classId,
    bool coordinator = false,
  }) =>
      client.get(
        '/teacher/my-class/students/hub',
        query: _q({
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
        }),
      );

  /// Class Students list (`tab=active|other`, `enrollment_status=…`).
  Future<Map<String, dynamic>> myClassStudents({
    int? subclassId,
    int? classId,
    bool coordinator = false,
    String tab = 'active',
    String enrollmentStatus = 'all',
    String? gender,
    int? subclassFilter,
  }) =>
      client.get(
        '/teacher/my-class/students',
        query: _q({
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
          'tab': tab,
          'enrollment_status': enrollmentStatus,
          if (gender != null && gender.isNotEmpty) 'gender': gender,
          if (subclassFilter != null) 'subclassFilter': subclassFilter,
        }),
      );

  Future<Map<String, dynamic>> myClassStudentDetail(int studentId) =>
      client.get('/teacher/my-class/students/detail/$studentId');

  Future<Map<String, dynamic>> myClassStudentEdit(int studentId) =>
      client.get('/teacher/my-class/students/edit/$studentId');

  /// Academic hub (`path` empty) or widget under student detail.
  /// Examples: `''`, `'class'`, `'terms'`, `'exams'`, `'subclasses'`.
  Future<Map<String, dynamic>> myClassStudentAcademic(
    int studentId, {
    String path = '',
    Map<String, Object?> query = const {},
  }) {
    final suffix = path.trim().isEmpty ? '' : '/${path.trim()}';
    return client.get(
      '/teacher/my-class/students/detail/$studentId/academic$suffix',
      query: _q(query),
    );
  }

  Future<http.Response> myClassStudentAcademicDownload(
    int studentId,
    String path, {
    Map<String, Object?> query = const {},
  }) =>
      download(
        '/my-class/students/detail/$studentId/academic/$path',
        query: query,
      );

  /// Prefer multipart when `photo` is present; otherwise JSON body is fine.
  Future<Map<String, dynamic>> myClassUpdateStudent(
    Map<String, Object?> fields, {
    List<http.MultipartFile> files = const [],
  }) {
    if (files.isEmpty) {
      return client.post(
        '/teacher/my-class/students/update',
        body: {
          for (final e in fields.entries)
            if (e.value != null) e.key: e.value,
        },
      );
    }
    return upload(
      '/my-class/students/update',
      fields: fields,
      files: files,
    );
  }

  Future<Map<String, dynamic>> myClassDeleteStudent(int studentId) =>
      client.delete('/teacher/my-class/students/$studentId');

  Future<Map<String, dynamic>> myClassStudentFingerprint(int studentId) =>
      client.post(
        '/teacher/my-class/students/fingerprint',
        body: {'student_id': studentId},
      );

  Future<http.Response> myClassStudentsExportPdf({
    int? subclassId,
    int? classId,
    bool coordinator = false,
    String status = 'Active',
    String? gender,
    String? health,
    int? subclassFilter,
  }) =>
      download(
        '/my-class/students/export/pdf',
        query: {
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
          if (status.isNotEmpty) 'status': status,
          if (gender != null && gender.isNotEmpty) 'gender': gender,
          if (health != null && health.isNotEmpty) 'health': health,
          if (subclassFilter != null) 'subclassFilter': subclassFilter,
        },
      );

  Future<http.Response> myClassStudentsExportExcel({
    int? subclassId,
    int? classId,
    bool coordinator = false,
    String status = 'Active',
    String? gender,
    String? health,
    int? subclassFilter,
  }) =>
      download(
        '/my-class/students/export/excel',
        query: {
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
          if (status.isNotEmpty) 'status': status,
          if (gender != null && gender.isNotEmpty) 'gender': gender,
          if (health != null && health.isNotEmpty) 'health': health,
          if (subclassFilter != null) 'subclassFilter': subclassFilter,
        },
      );

  Future<Map<String, dynamic>> myClassParentsHub({
    int? subclassId,
    int? classId,
    bool coordinator = false,
  }) =>
      client.get(
        '/teacher/my-class/parents/hub',
        query: _q({
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
        }),
      );

  Future<Map<String, dynamic>> myClassParents({
    int? subclassId,
    int? classId,
    bool coordinator = false,
  }) =>
      client.get(
        '/teacher/my-class/parents',
        query: _q({
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
        }),
      );

  Future<Map<String, dynamic>> myClassParentDetail(int parentId) =>
      client.get('/teacher/my-class/parents/detail/$parentId');

  Future<Map<String, dynamic>> myClassParentEdit(int parentId) =>
      client.get('/teacher/my-class/parents/edit/$parentId');

  /// Prefer multipart when uploading `photo`; otherwise JSON is fine.
  Future<Map<String, dynamic>> myClassUpdateParent(
    Map<String, Object?> fields, {
    List<http.MultipartFile> files = const [],
  }) {
    if (files.isEmpty) {
      return client.post(
        '/teacher/my-class/parents/update',
        body: {
          for (final e in fields.entries)
            if (e.value != null) e.key: e.value,
        },
      );
    }
    return upload(
      '/my-class/parents/update',
      fields: fields,
      files: files,
    );
  }

  Future<Map<String, dynamic>> myClassDeleteParent(int parentId) =>
      client.delete('/teacher/my-class/parents/$parentId');

  /// JSON payload for client-side parents PDF (`school`, `subclassName`, `parents`).
  Future<Map<String, dynamic>> myClassParentsExportPdf({
    int? subclassId,
    int? classId,
    bool coordinator = false,
  }) =>
      client.get(
        '/teacher/my-class/parents/export/pdf',
        query: _q({
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (coordinator) 'coordinator': true,
        }),
      );

  /// Compat binary PDF when server still returns a file.
  Future<http.Response> myClassParentsPdf({
    int? subclassId,
    int? classId,
    bool coordinator = false,
  }) {
    if (subclassId != null && !coordinator) {
      return download('/my-class/parents/pdf/$subclassId');
    }
    return download(
      '/my-class/parents/export/pdf',
      query: {
        if (subclassId != null) 'subclassID': subclassId,
        if (classId != null) 'classID': classId,
        if (coordinator) 'coordinator': true,
      },
    );
  }

  /// View Results hub. Prefer `payload` (base64) when provided; plain filters also work.
  Future<Map<String, dynamic>> myClassResults({
    String? payload,
    int? subclassId,
    int? classId,
    int? examId,
    int? year,
    bool coordinator = false,
    Map<String, Object?> extra = const {},
  }) =>
      client.get(
        '/teacher/my-class/results',
        query: _q({
          if (payload != null && payload.isNotEmpty) 'payload': payload,
          if (subclassId != null) 'subclassID': subclassId,
          if (classId != null) 'classID': classId,
          if (examId != null) 'examID': examId,
          if (year != null) 'year': year,
          if (coordinator) 'coordinator': true,
          ...extra,
        }),
      );

  Future<http.Response> myClassResultsPdf({
    String? payload,
    Map<String, Object?> query = const {},
  }) =>
      download(
        '/my-class/results/pdf',
        query: {
          if (payload != null && payload.isNotEmpty) 'payload': payload,
          ...query,
        },
      );

  Future<Map<String, dynamic>> myClassAttendanceOverview(int subclassId) =>
      client.get(
        '/teacher/my-class/attendance/overview',
        query: _q({'subclassID': subclassId}),
      );

  Future<Map<String, dynamic>> myClassAttendance(int subclassId) => client.get(
        '/teacher/my-class/attendance',
        query: _q({'subclassID': subclassId}),
      );

  Future<Map<String, dynamic>> myClassSaveAttendance(
    Map<String, dynamic> body,
  ) =>
      client.post('/teacher/my-class/attendance', body: body);

  Future<Map<String, dynamic>> myClassUpdateAttendance(
    Map<String, dynamic> body,
  ) =>
      client.post('/teacher/my-class/attendance/update', body: body);

  Future<Map<String, dynamic>> myClassDeleteAttendance(int attendanceId) =>
      client.delete('/teacher/my-class/attendance/$attendanceId');

  Future<Map<String, dynamic>> myClassAttendanceManage(int classId) =>
      client.get(
        '/teacher/my-class/attendance/manage',
        query: _q({'classID': classId, 'coordinator': true}),
      );

  Future<Map<String, dynamic>> myClassFingerprintSaved(
    Map<String, Object?> query,
  ) =>
      client.get('/teacher/my-class/fingerprint/saved', query: _q(query));

  Future<Map<String, dynamic>> myClassFingerprintReport(
    Map<String, Object?> query,
  ) =>
      client.get('/teacher/my-class/fingerprint/report', query: _q(query));

  Future<http.Response> myClassFingerprintReportPdf(
    Map<String, Object?> query,
  ) =>
      download('/my-class/fingerprint/report-pdf', query: query);

  Future<Map<String, dynamic>> myClassAttendanceSmsHub(
    Map<String, Object?> query,
  ) =>
      client.get(
        '/teacher/my-class/attendance-sms/hub',
        query: _q(query),
      );

  Future<Map<String, dynamic>> myClassAttendanceSmsScheduleInfo(
    Map<String, Object?> query,
  ) =>
      client.get(
        '/teacher/my-class/attendance-sms/schedule-info',
        query: _q(query),
      );

  Future<Map<String, dynamic>> myClassAttendanceSmsRecipients(
    Map<String, Object?> query,
  ) =>
      client.get(
        '/teacher/my-class/attendance-sms/recipients',
        query: _q(query),
      );

  Future<Map<String, dynamic>> myClassAttendanceSmsSend(
    Map<String, dynamic> body,
  ) =>
      client.post('/teacher/my-class/attendance-sms/send', body: body);

  Future<Map<String, dynamic>> myClassSubjects(int subclassId) =>
      client.get('/teacher/my-class/subjects/$subclassId');

  Future<Map<String, dynamic>> myClassSubjectElectors(int classSubjectId) =>
      client.get('/teacher/my-class/subjects/electors/$classSubjectId');

  Future<Map<String, dynamic>> myClassSubjectElection(
    Map<String, dynamic> body,
  ) =>
      client.post('/teacher/my-class/subjects/election', body: body);

  Future<Map<String, dynamic>> myClassSubjectDeselect(
    Map<String, dynamic> body,
  ) =>
      client.post('/teacher/my-class/subjects/deselect', body: body);

  Future<Map<String, dynamic>> uploadSignature(String filePath) async => upload(
        '/signature',
        files: [await http.MultipartFile.fromPath('signature', filePath)],
      );

  Future<Map<String, dynamic>> deleteSignature() =>
      client.post('/teacher/signature/delete');

  // ---- feedback (incidents / suggestions) --------------------------------
  String _feedbackBase(String type) =>
      type == 'suggestion' ? '/suggestions' : '/incidents';

  Future<Map<String, dynamic>> feedbackHub(String type) =>
      client.get('${basePath()}${_feedbackBase(type)}/hub');

  Future<Map<String, dynamic>> feedbackList(
    String type, {
    String section = 'view',
    String? dateFrom,
    String? dateTo,
    String? status,
  }) =>
      client.get(
        '${basePath()}${_feedbackBase(type)}',
        query: _q({
          'section': section,
          if (dateFrom != null) 'date_from': dateFrom,
          if (dateTo != null) 'date_to': dateTo,
          if (status != null && status.isNotEmpty) 'status': status,
        }),
      );

  Future<Map<String, dynamic>> feedbackDetail(String type, int feedbackId) =>
      client.get('${basePath()}${_feedbackBase(type)}/$feedbackId');

  Future<Map<String, dynamic>> sendTypedFeedback({
    required String type,
    required String message,
  }) =>
      client.post(
        '${basePath()}${_feedbackBase(type)}',
        body: {'message': message},
      );

  /// Compat: generic feedback endpoint (type in body).
  Future<Map<String, dynamic>> sendFeedback({
    required String type,
    required String message,
  }) =>
      client.post(
        '${basePath()}/feedback',
        body: {'type': type, 'message': message},
      );

  // ---- Learning Portal (`/teacher/learning-portal`) --------------------
  Future<Map<String, dynamic>> learningPortal({int? editQuizId}) => page(
        '/learning-portal',
        query: {if (editQuizId != null) 'edit': editQuizId},
      );

  Future<Map<String, dynamic>> learningPortalAlias() =>
      page('/student-portal-materials');

  Future<Map<String, dynamic>> createLearningNote({
    required Map<String, Object?> fields,
    List<http.MultipartFile> files = const [],
  }) =>
      upload('/learning-portal/notes', fields: fields, files: files);

  Future<Map<String, dynamic>> toggleLearningNote(int id) =>
      send('/learning-portal/notes/$id/toggle');

  Future<Map<String, dynamic>> deleteLearningNote(int id) =>
      remove('/learning-portal/notes/$id');

  Future<Map<String, dynamic>> createLearningBook({
    required Map<String, Object?> fields,
    List<http.MultipartFile> files = const [],
  }) =>
      upload('/learning-portal/books', fields: fields, files: files);

  Future<Map<String, dynamic>> toggleLearningBook(int id) =>
      send('/learning-portal/books/$id/toggle');

  Future<Map<String, dynamic>> deleteLearningBook(int id) =>
      remove('/learning-portal/books/$id');

  Future<Map<String, dynamic>> createLearningQuiz(Map<String, dynamic> body) =>
      send('/learning-portal/quizzes', body);

  Future<Map<String, dynamic>> updateLearningQuiz(
    int id,
    Map<String, dynamic> body,
  ) =>
      update('/learning-portal/quizzes/$id', body);

  Future<Map<String, dynamic>> toggleLearningQuiz(int id) =>
      send('/learning-portal/quizzes/$id/toggle');

  Future<Map<String, dynamic>> deleteLearningQuiz(int id) =>
      remove('/learning-portal/quizzes/$id');

  Future<Map<String, dynamic>> learningQuizAttempt({
    required int quizId,
    required int attemptId,
  }) =>
      page('/learning-portal/quizzes/$quizId/attempts/$attemptId');

  Future<Map<String, dynamic>> markLearningAttempt({
    required int quizId,
    required int attemptId,
    required Map<String, dynamic> marks,
    Map<String, dynamic>? feedback,
  }) =>
      send(
        '/learning-portal/quizzes/$quizId/attempts/$attemptId/mark',
        {
          'marks': marks,
          if (feedback != null) 'feedback': feedback,
        },
      );

  Future<http.Response> exportLearningResults({
    int? quizId,
    String format = 'xlsx',
  }) =>
      download(
        quizId == null
            ? '/learning-portal/results/export'
            : '/learning-portal/results/export/$quizId',
        query: {'format': format},
      );

  // ---- Announcements (`/teacher/announcements` or `/staff/announcements`)
  Future<Map<String, dynamic>> announcements() => page('/announcements');

  Future<Map<String, dynamic>> announcement(int id) =>
      page('/announcements/$id');

  Future<Map<String, dynamic>> markAnnouncementsRead({List<int>? ids}) =>
      send('/announcements/read', {
        'ids': ids ?? const <int>[],
      });

  // ---- Pocket money (`/teacher/pocket-money`) --------------------------
  Future<Map<String, dynamic>> pocketMoney() => page('/pocket-money');

  Future<Map<String, dynamic>> pocketMoneyStudents({required String q}) =>
      page('/pocket-money/students', query: {'q': q});

  Future<Map<String, dynamic>> pocketMoneyStudent(
    int studentId, {
    String type = 'all',
    int pageNo = 1,
  }) =>
      page(
        '/pocket-money/students/$studentId',
        query: {
          if (type.isNotEmpty && type != 'all') 'type': type,
          if (pageNo > 1) 'page': pageNo,
        },
      );

  Future<Map<String, dynamic>> pocketMoneyDeposit(
    int studentId, {
    required num amount,
    required String method,
    String? reference,
    String? notes,
  }) =>
      send('/pocket-money/students/$studentId/deposit', {
        'amount': amount,
        'method': method,
        if (reference != null && reference.trim().isNotEmpty)
          'reference': reference.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      });

  Future<Map<String, dynamic>> pocketMoneySpend(
    int studentId, {
    required String type,
    required num amount,
    String? itemDescription,
    String? notes,
  }) =>
      send('/pocket-money/students/$studentId/spend', {
        'type': type,
        'amount': amount,
        if (itemDescription != null && itemDescription.trim().isNotEmpty)
          'item_description': itemDescription.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      });
}
