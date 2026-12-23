import 'package:flutter/material.dart';

import '../widgets/in_app_notifier.dart';
import 'local_notifications.dart';

/// Fires once per session phase (upcoming / live) so teachers get a shade-style
/// heads-up plus a system notification.
class SessionAlerts {
  SessionAlerts._();

  static final Set<String> _fired = {};

  static Future<void> maybeNotify({
    required int? sessionId,
    required DateTime start,
    DateTime? end,
    required String subject,
    required String klass,
    required bool swahili,
  }) async {
    if (sessionId == null) return;
    final now = DateTime.now();
    final effectiveEnd = end ?? start.add(const Duration(minutes: 40));
    if (!effectiveEnd.isAfter(now)) return;

    final live = !start.isAfter(now) && effectiveEnd.isAfter(now);
    final soon =
        start.isAfter(now) && start.difference(now) <= const Duration(minutes: 10);

    if (!live && !soon) return;

    final phase = live ? 'live' : 'soon';
    final key = '$sessionId:$phase';
    if (_fired.contains(key)) return;
    _fired.add(key);

    final title = live
        ? (swahili ? 'Kipindi kinaendelea' : 'Session live now')
        : (swahili ? 'Kipindi kinakuja' : 'Upcoming session');
    String hm(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final range = '${hm(start)}-${hm(effectiveEnd)}';
    final body = [
      if (subject.isNotEmpty) subject,
      if (klass.isNotEmpty) klass,
      range,
    ].join(' · ');

    InAppNotifier.show(
      title: title,
      message: body,
      route: '/teacher/sessions',
      icon: live ? Icons.play_circle_fill_rounded : Icons.schedule_rounded,
    );

    await LocalNotifications.show(
      id: sessionId.abs() % 100000 + (live ? 1 : 0),
      title: title,
      body: body.isEmpty ? 'ShuleXpert' : body,
    );
  }

  static void reset() => _fired.clear();
}
