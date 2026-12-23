import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;

import '../../../core/api/api_exception.dart';
import '../../../core/widgets/in_app_notifier.dart';
import 'board_api.dart';

/// Capabilities + unread-message badge for the signed-in board member.
class BoardProvider extends ChangeNotifier {
  final BoardApi api;

  BoardProvider(this.api);

  Map<String, dynamic> member = const {};
  Map<String, dynamic> school = const {};
  Map<String, dynamic> capabilities = const {};
  int unreadMessages = 0;
  bool loaded = false;
  String? error;
  Timer? _poller;

  bool can(String flag) => capabilities[flag] == true;

  /// True when any of [flags] is granted (supports nested maps too).
  bool canAny(Iterable<String> flags) {
    for (final f in flags) {
      if (can(f)) return true;
    }
    for (final v in capabilities.values) {
      if (v is Map) {
        for (final f in flags) {
          if (v[f] == true) return true;
        }
      }
    }
    return false;
  }

  bool get canViewSgpm => canAny(const [
        'can_view_sgpm',
        'has_sgpm_access',
        'can_view_sgpm_tasks',
        'sgpm',
      ]);

  bool get canViewScorecard => canAny(const [
        'can_view_scorecard',
        'can_view_performance',
        'has_scorecard_access',
        'has_performance_access',
        'scorecard',
        'performance',
      ]);

  Future<void> loadProfile() async {
    try {
      final res = await api.profile();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      member = (data['member'] as Map?)?.cast<String, dynamic>() ?? const {};
      school = (data['school'] as Map?)?.cast<String, dynamic>() ?? const {};
      capabilities =
          (data['capabilities'] as Map?)?.cast<String, dynamic>() ?? const {};
      unreadMessages = _asInt(data['unread_messages']) ?? 0;
      loaded = true;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    notifyListeners();
  }

  /// Refreshes the unread-messages badge only.
  Future<void> refreshUnread() async {
    try {
      final res = await api.messages();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final next = _asInt(data['unread']) ?? unreadMessages;
      final grew = loaded && next > unreadMessages;
      unreadMessages = next;
      notifyListeners();
      if (grew) _announce(data);
    } catch (_) {}
  }

  void _announce(Map<String, dynamic> data) {
    final inbox = data['inbox'];
    if (inbox is! List) return;
    for (final m in inbox) {
      if (m is Map && m['is_read'] == false) {
        final sender = (m['sender'] is Map)
            ? (m['sender'] as Map)['full_name']
            : null;
        InAppNotifier.show(
          title: '${m['subject'] ?? 'New message'}',
          message: sender == null ? '' : 'From $sender',
          route: '/board/messages/${m['messageID']}',
          icon: Icons.mail_rounded,
        );
        return;
      }
    }
  }

  void setUnread(int value) {
    if (value == unreadMessages) return;
    unreadMessages = value;
    notifyListeners();
  }

  void startAutoRefresh({Duration every = const Duration(seconds: 45)}) {
    _poller?.cancel();
    _poller = Timer.periodic(every, (_) => refreshUnread());
  }

  void stopAutoRefresh() {
    _poller?.cancel();
    _poller = null;
  }

  void reset() {
    stopAutoRefresh();
    member = const {};
    school = const {};
    capabilities = const {};
    unreadMessages = 0;
    loaded = false;
    notifyListeners();
  }

  @override
  void dispose() {
    stopAutoRefresh();
    super.dispose();
  }

  int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v');
  }
}
