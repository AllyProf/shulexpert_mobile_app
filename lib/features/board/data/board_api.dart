import 'package:http/http.dart' as http;

import '../../../core/api/api_client.dart';

/// Board member mobile API (`/api/v1/board/*`).
class BoardApi {
  final ApiClient client;

  BoardApi(this.client);

  Future<Map<String, dynamic>> profile() => client.get('/board/profile');
  Future<Map<String, dynamic>> dashboard() => client.get('/board/dashboard');

  // Messages
  Future<Map<String, dynamic>> messages() => client.get('/board/messages');
  Future<Map<String, dynamic>> message(int id) =>
      client.get('/board/messages/$id');
  Future<Map<String, dynamic>> compose(Map<String, dynamic> body) =>
      client.post('/board/messages/compose', body: body);
  Future<Map<String, dynamic>> reply(int messageId, String body) => client.post(
    '/board/messages/reply',
    body: {'messageID': messageId, 'body': body},
  );
  Future<Map<String, dynamic>> markMessageRead(int id) =>
      client.post('/board/messages/mark-read', body: {'messageID': id});

  // Members
  Future<Map<String, dynamic>> members() => client.get('/board/members');
  Future<Map<String, dynamic>> sendSms(Map<String, dynamic> body) =>
      client.post('/board/members/message', body: body);

  // Committees
  Future<Map<String, dynamic>> committees() => client.get('/board/committees');
  Future<Map<String, dynamic>> createCommittee(Map<String, dynamic> body) =>
      client.post('/board/committees', body: body);

  // Meetings
  Future<Map<String, dynamic>> meetings() => client.get('/board/meetings');
  Future<Map<String, dynamic>> meeting(int id) =>
      client.get('/board/meetings/$id');
  Future<Map<String, dynamic>> createMeeting(Map<String, dynamic> body) =>
      client.post('/board/meetings', body: body);
  Future<Map<String, dynamic>> commentMeeting(int meetingId, String body) =>
      client.post(
        '/board/meetings/comment',
        body: {'meetingID': meetingId, 'body': body},
      );

  // Minutes / resolutions / action items
  Future<Map<String, dynamic>> minutes() => client.get('/board/minutes');
  Future<Map<String, dynamic>> createMinutes(Map<String, dynamic> body) =>
      client.post('/board/minutes', body: body);
  Future<Map<String, dynamic>> resolutions() =>
      client.get('/board/resolutions');
  Future<Map<String, dynamic>> createResolution(Map<String, dynamic> body) =>
      client.post('/board/resolutions', body: body);
  Future<Map<String, dynamic>> actionItems() =>
      client.get('/board/action-items');
  Future<Map<String, dynamic>> createActionItem(Map<String, dynamic> body) =>
      client.post('/board/action-items', body: body);
  Future<Map<String, dynamic>> updateActionStatus(int id, String status) =>
      client.post(
        '/board/action-items/status',
        body: {'actionItemID': id, 'status': status},
      );

  // Documents
  Future<Map<String, dynamic>> documents() => client.get('/board/documents');
  Future<Map<String, dynamic>> uploadDocument({
    required Map<String, String> fields,
    required http.MultipartFile file,
  }) => client.postMultipart('/board/documents', fields: fields, files: [file]);
  Future<http.Response> download(String url) => client.getBytes(url);
}
