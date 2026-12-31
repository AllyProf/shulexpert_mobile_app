import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';

class AiApi {
  final ApiClient client;
  AiApi(this.client);

  /// Whether this person may use the AI. Null until the server has answered.
  final enabled = ValueNotifier<bool?>(null);

  void _setEnabled(Object? value) {
    if (value is bool) enabled.value = value;
  }

  /// Updates [enabled]. Keeps the last answer when the server is not reached.
  Future<void> checkEnabled() async {
    try {
      final res = await client.get('/ai/status');
      _setEnabled((res['data'] as Map?)?['enabled']);
    } catch (_) {
      // Checked again soon.
    }
  }

  Future<Map<String, dynamic>> bootstrap() async {
    final res = await client.get('/ai/bootstrap');
    final data = Map<String, dynamic>.from(res['data'] as Map? ?? {});
    _setEnabled(data['enabled']);
    return data;
  }

  Future<List<Map<String, dynamic>>> conversations() async {
    final res = await client.get('/ai/conversations');
    final data = res['data'];
    if (data is! List) return [];
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> createConversation({String? locale}) async {
    final res = await client.post(
      '/ai/conversations',
      body: {'locale': ?locale},
    );
    return Map<String, dynamic>.from(res['data'] as Map? ?? {});
  }

  Future<List<Map<String, dynamic>>> messages(int conversationId) async {
    final res = await client.get('/ai/conversations/$conversationId/messages');
    final data = res['data'];
    if (data is! List) return [];
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> deleteConversation(int conversationId) async {
    await client.delete('/ai/conversations/$conversationId');
  }

  Future<Map<String, dynamic>> chat({
    required String message,
    int? conversationId,
    String? locale,
    String? requestId,
    Future<void>? abort,
  }) async {
    try {
      final res = await client.post(
        '/ai/chat',
        timeout: const Duration(seconds: 100),
        abort: abort,
        body: {
          'message': message,
          'conversation_id': ?conversationId,
          'locale': ?locale,
          'request_id': ?requestId,
        },
      );
      return Map<String, dynamic>.from(res['data'] as Map? ?? {});
    } on ApiException catch (e) {
      if (e.code == disabledCode) enabled.value = false;
      rethrow;
    }
  }

  /// The error code when the Super Admin turned the AI off.
  static const disabledCode = 'ai_disabled';

  /// Stops the answer to [requestId] and returns the messages left today.
  Future<Object?> stop(String requestId) async {
    final res = await client.post('/ai/stop', body: {'request_id': requestId});
    return (res['data'] as Map?)?['usage'];
  }

  /// 1 = good answer, -1 = wrong answer, 0 = no rating.
  Future<void> rate(int messageId, int rating) =>
      client.post('/ai/messages/$messageId/rating', body: {'rating': rating});
}
