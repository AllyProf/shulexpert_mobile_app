import '../../../core/api/api_client.dart';

/// Transport Officer Mobile API (`/api/v1/transport/*`).
/// Mirrors dashboard, students & passes, boarding, live GPS tracking,
/// trips & manifests, and transport reports.
class TransportApi {
  final ApiClient client;

  TransportApi(this.client);

  Map<String, String> _q(Map<String, Object?> raw) => {
    for (final e in raw.entries)
      if (e.value != null && '${e.value}'.trim().isNotEmpty)
        e.key: '${e.value}'.trim(),
  };

  /// `GET /api/v1/transport/dashboard`
  Future<Map<String, dynamic>> dashboard() =>
      client.get('/transport/dashboard');

  /// `GET /api/v1/transport/students`
  Future<Map<String, dynamic>> students({
    int? routeId,
    String? status,
    String? passStatus,
  }) => client.get(
    '/transport/students',
    query: _q({
      'route_id': routeId,
      'status': status,
      'pass_status': passStatus,
    }),
  );

  /// `POST /api/v1/transport/students`
  Future<Map<String, dynamic>> registerStudent(Map<String, dynamic> body) =>
      client.post('/transport/students', body: body);

  /// `POST /api/v1/transport/students/{id}/pass/issue`
  Future<Map<String, dynamic>> issuePass(int id) =>
      client.post('/transport/students/$id/pass/issue');

  /// `POST /api/v1/transport/students/{id}/pass/activate`
  Future<Map<String, dynamic>> activatePass(int id) =>
      client.post('/transport/students/$id/pass/activate');

  /// `POST /api/v1/transport/students/{id}/pass/revoke`
  Future<Map<String, dynamic>> revokePass(int id) =>
      client.post('/transport/students/$id/pass/revoke');

  /// `GET /api/v1/transport/boarding`
  Future<Map<String, dynamic>> boardingLogs({
    String? date,
    String? direction,
    String? eventType,
    int? routeId,
    int? vehicleId,
    String? q,
  }) => client.get(
    '/transport/boarding',
    query: _q({
      'date': date,
      'direction': direction,
      'event_type': eventType,
      'route_id': routeId,
      'vehicle_id': vehicleId,
      'q': q,
    }),
  );

  /// `GET /api/v1/transport/boarding/vehicles`
  Future<Map<String, dynamic>> vehicles() =>
      client.get('/transport/boarding/vehicles');

  /// `GET /api/v1/transport/boarding/search`
  Future<Map<String, dynamic>> searchStudents(String query) =>
      client.get('/transport/boarding/search', query: _q({'q': query}));

  /// `GET /api/v1/transport/boarding/on-bus`
  Future<Map<String, dynamic>> onBus({
    String? date,
    String? direction,
    int? vehicleId,
    int? routeId,
  }) => client.get(
    '/transport/boarding/on-bus',
    query: _q({
      'date': date,
      'direction': direction,
      'vehicle_id': vehicleId,
      'route_id': routeId,
    }),
  );

  /// `POST /api/v1/transport/boarding`
  Future<Map<String, dynamic>> logBoarding(Map<String, dynamic> body) =>
      client.post('/transport/boarding', body: body);

  /// `POST /api/v1/transport/boarding/verify-pass`
  Future<Map<String, dynamic>> verifyPass({
    required String passCode,
    int? tripId,
  }) => client.post(
    '/transport/boarding/verify-pass',
    body: {
      'pass_code': passCode,
      'transport_trip_id': ?tripId,
    },
  );

  /// `POST /api/v1/transport/boarding/scan`
  Future<Map<String, dynamic>> scanBoarding({
    required String code,
    int? vehicleId,
    String? direction,
    String? eventType,
    int? tripId,
    String? notes,
  }) => client.post(
    '/transport/boarding/scan',
    body: {
      'qr': code,
      'qr_payload': code,
      'pass_code': code,
      'code': code,
      'source': 'qr',
      'transport_vehicle_id': ?vehicleId,
      'vehicle_id': ?vehicleId,
      'transport_trip_id': ?tripId,
      'trip_id': ?tripId,
      if (direction != null && direction.isNotEmpty) 'direction': direction,
      if (eventType != null && eventType.isNotEmpty) 'event_type': eventType,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    },
  );

  /// `GET /api/v1/transport/tracking/live`
  Future<Map<String, dynamic>> liveTracking({int? vehicleId}) => client.get(
    '/transport/tracking/live',
    query: _q({'vehicle_id': vehicleId}),
  );

  /// `POST /api/v1/transport/tracking/location`
  Future<Map<String, dynamic>> pushLocation({
    required int vehicleId,
    required double lat,
    required double lng,
    double? speedKmh,
    double? heading,
    double? accuracyM,
  }) => client.post(
    '/transport/tracking/location',
    body: {
      'vehicle_id': vehicleId,
      'transport_vehicle_id': vehicleId,
      'latitude': lat,
      'lat': lat,
      'longitude': lng,
      'lng': lng,
      'speed_kmh': ?speedKmh,
      'heading': ?heading,
      'accuracy_m': ?accuracyM,
    },
  );

  /// `GET /api/v1/transport/trips`
  Future<Map<String, dynamic>> trips({
    String? date,
    int? vehicleId,
    int? routeId,
  }) => client.get(
    '/transport/trips',
    query: _q({
      'date': date,
      'vehicle_id': vehicleId,
      'route_id': routeId,
    }),
  );

  /// `POST /api/v1/transport/trips`
  Future<Map<String, dynamic>> createTrip(Map<String, dynamic> body) =>
      client.post('/transport/trips', body: body);

  /// `GET /api/v1/transport/trips/{id}`
  Future<Map<String, dynamic>> tripDetail(int id) =>
      client.get('/transport/trips/$id');

  /// `POST /api/v1/transport/trips/{id}/open`
  Future<Map<String, dynamic>> openTrip(int id) =>
      client.post('/transport/trips/$id/open');

  /// `GET /api/v1/transport/trips/{id}/eligible-students`
  Future<Map<String, dynamic>> eligibleStudents(
    int tripId, {
    String filter = 'paid',
  }) => client.get(
    '/transport/trips/$tripId/eligible-students',
    query: _q({'filter': filter}),
  );

  /// `POST /api/v1/transport/trips/{id}/board-bulk`
  Future<Map<String, dynamic>> boardBulk(
    int tripId, {
    List<int>? registrationIds,
    bool allPaid = false,
  }) => client.post(
    '/transport/trips/$tripId/board-bulk',
    body: allPaid
        ? {'all_paid': true}
        : {'registration_ids': registrationIds ?? const <int>[]},
  );

  /// `POST /api/v1/transport/trips/{id}/land`
  Future<Map<String, dynamic>> landStudent(
    int tripId, {
    int? studentId,
    int? registrationId,
    String? notes,
  }) => client.post(
    '/transport/trips/$tripId/land',
    body: {
      'studentID': ?studentId,
      'registration_id': ?registrationId,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    },
  );

  /// `POST /api/v1/transport/trips/{id}/complete`
  Future<Map<String, dynamic>> completeTrip(int id, {bool force = false}) =>
      client.post(
        '/transport/trips/$id/complete',
        body: force ? {'force': true} : null,
      );

  /// `GET /api/v1/transport/reports`
  Future<Map<String, dynamic>> reports({
    String? dateFrom,
    String? dateTo,
    int? routeId,
  }) => client.get(
    '/transport/reports',
    query: _q({
      'date_from': dateFrom,
      'date_to': dateTo,
      'route_id': routeId,
    }),
  );
}
