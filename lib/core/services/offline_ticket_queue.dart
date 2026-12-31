import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_busy.dart';
import '../../features/super_admin/data/super_admin_api.dart';

/// Queues support-ticket replies while offline, then sends when back online.
class OfflineTicketQueue {
  static const _key = 'offline_ticket_queue_v1';
  static final instance = OfflineTicketQueue._();
  OfflineTicketQueue._();

  Future<List<Map<String, dynamic>>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(items));
  }

  Future<void> enqueueReply({
    required int ticketId,
    required String message,
    bool isInternal = false,
    String status = '',
  }) async {
    final items = await _load();
    items.add({
      'ticketId': ticketId,
      'message': message,
      'isInternal': isInternal,
      'status': status,
      'queued_at': DateTime.now().toIso8601String(),
    });
    await _save(items);
  }

  Future<int> pendingCount() async => (await _load()).length;

  Future<int> flush(SuperAdminApi api) => AppBusy.silent(() => _flush(api));

  Future<int> _flush(SuperAdminApi api) async {
    final items = await _load();
    if (items.isEmpty) return 0;
    final remaining = <Map<String, dynamic>>[];
    var ok = 0;
    for (final item in items) {
      try {
        await api.replySupportTicket(
          int.parse('${item['ticketId']}'),
          message: '${item['message'] ?? ''}',
          isInternal: item['isInternal'] == true,
          status: '${item['status'] ?? ''}',
        );
        ok++;
      } catch (_) {
        remaining.add(item);
      }
    }
    await _save(remaining);
    return ok;
  }
}
