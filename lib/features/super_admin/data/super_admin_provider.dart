import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/widgets/in_app_notifier.dart';
import 'super_admin_api.dart';

class SuperAdminProvider extends ChangeNotifier {
  final SuperAdminApi api;

  SuperAdminProvider(this.api);

  int unreadInquiries = 0;
  int pendingRequests = 0;
  int openTickets = 0;
  List<Map<String, dynamic>> notificationItems = const [];
  bool loaded = false;
  Timer? _poller;

  void setUnread(int value) {
    unreadInquiries = value;
    notifyListeners();
  }

  void setPending(int value) {
    pendingRequests = value;
    notifyListeners();
  }

  void setOpenTickets(int value) {
    openTickets = value;
    notifyListeners();
  }

  Future<void> refreshUnread({bool silent = true}) async {
    await refreshBadges(silent: silent);
  }

  Future<void> refreshBadges({bool silent = true}) async {
    try {
      final res = await api.notifications();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final next = _asInt(data['unread'] ?? res['unread']) ?? unreadInquiries;
      final grew = loaded && next > unreadInquiries;
      unreadInquiries = next;
      final items = data['items'] ?? res['items'];
      if (items is List) {
        notificationItems = items
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
      }
      loaded = true;
      notifyListeners();
      if (grew && !silent) {
        InAppNotifier.show(
          title: 'New inquiry',
          message: 'You have $next unread customer inquiries.',
          route: '/super-admin/inquiries',
        );
      }
    } catch (_) {}
    try {
      final res = await api.registrationNotifications();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      pendingRequests =
          _asInt(data['pending'] ?? res['pending']) ?? pendingRequests;
      notifyListeners();
    } catch (_) {}
    try {
      final res = await api.supportTicketNotifications();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      openTickets = _asInt(data['open'] ?? res['open'] ?? data['queue']) ??
          openTickets;
      notifyListeners();
    } catch (_) {}
  }

  void startAutoRefresh() {
    _poller?.cancel();
    _poller = Timer.periodic(const Duration(seconds: 45), (_) {
      refreshBadges();
    });
  }

  void stopAutoRefresh() {
    _poller?.cancel();
    _poller = null;
  }

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v');
  }
}
