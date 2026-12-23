import '../../../core/api/api_client.dart';

/// Watchman mobile API (`/api/v1/watchman/*`).
class WatchmanApi {
  final ApiClient client;

  WatchmanApi(this.client);

  Map<String, String> _q(Map<String, Object?> raw) => {
    for (final e in raw.entries)
      if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
  };

  Future<Map<String, dynamic>> profile() => client.get('/watchman/profile');

  Future<Map<String, dynamic>> visitorsHub() =>
      client.get('/watchman/visitors');

  Future<Map<String, dynamic>> visitorsToday() =>
      client.get('/watchman/visitors/today');

  Future<Map<String, dynamic>> searchVisitors(String q) =>
      client.get('/watchman/visitors/search', query: _q({'q': q}));

  Future<Map<String, dynamic>> saveVisitors(List<Map<String, dynamic>> rows) =>
      client.post('/watchman/visitors', body: {'visitors': rows});

  Future<Map<String, dynamic>> signIn({
    required int visitorId,
    String? officeVisited,
  }) => client.post(
    '/watchman/visitors/sign-in',
    body: {
      'visitorID': visitorId,
      if (officeVisited != null && officeVisited.trim().isNotEmpty)
        'office_visited': officeVisited.trim(),
    },
  );

  Future<Map<String, dynamic>> signOut({required int visitorId}) =>
      client.post(
        '/watchman/visitors/sign-out',
        body: {'visitorID': visitorId},
      );
}
