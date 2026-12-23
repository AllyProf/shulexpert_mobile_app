import '../../../core/api/api_client.dart';

/// Hostel Dashboard Mobile API (`/api/v1/hostel/*`) for Matron / Patron
/// and Teacher hostel supervisors.
class HostelApi {
  final ApiClient client;

  HostelApi(this.client);

  Map<String, String> _q(Map<String, Object?> raw) => {
    for (final e in raw.entries)
      if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
  };

  /// `GET /api/v1/hostel/dashboard`
  Future<Map<String, dynamic>> dashboard({
    int? blockId,
    String? date,
    String? session,
  }) => client.get(
    '/hostel/dashboard',
    query: _q({'block': blockId, 'date': date, 'session': session}),
  );

  /// `GET /api/v1/hostel/report`
  Future<Map<String, dynamic>> report({
    int? blockId,
    String? date,
    String? session,
  }) => client.get(
    '/hostel/report',
    query: _q({'block': blockId, 'date': date, 'session': session}),
  );

  /// `POST /api/v1/hostel/rollcall`
  Future<Map<String, dynamic>> saveRollCall({
    required int blockId,
    required String attendanceDate,
    required String session,
    required List<Map<String, dynamic>> entries,
  }) => client.post(
    '/hostel/rollcall',
    body: {
      'blockID': blockId,
      'attendance_date': attendanceDate,
      'session': session,
      'entries': entries,
    },
  );

  /// `POST /api/v1/hostel/sick`
  Future<Map<String, dynamic>> reportSick({
    required int blockId,
    required int studentId,
    required String symptoms,
    required String severity,
    String status = 'Sick',
    String? details,
    String? actionTaken,
  }) => client.post(
    '/hostel/sick',
    body: {
      'blockID': blockId,
      'studentID': studentId,
      'symptoms': symptoms.trim(),
      'severity': severity,
      'status': status,
      if (details != null && details.trim().isNotEmpty)
        'details': details.trim(),
      if (actionTaken != null && actionTaken.trim().isNotEmpty)
        'action_taken': actionTaken.trim(),
    },
  );

  /// `POST /api/v1/hostel/sick/{sickReportID}`
  Future<Map<String, dynamic>> updateSickReport({
    required int sickReportId,
    required String status,
    String? notes,
  }) => client.post(
    '/hostel/sick/$sickReportId',
    body: {
      'status': status,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    },
  );
}
