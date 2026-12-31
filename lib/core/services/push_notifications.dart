import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../notifications/local_notifications.dart';
import 'gps_device_key_store.dart';
import 'system_alerts.dart';

/// Top-level background handler (must be a top-level / static function).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Keep lightweight — UI / navigation happens when the user opens the app.
  debugPrint(
    'FCM background: ${message.messageId} event=${message.data['event']}',
  );
}

/// Firebase Cloud Messaging + backend device-token registration.
class PushNotifications {
  static final instance = PushNotifications._();
  PushNotifications._();

  static const _prefsTokenKey = 'fcm_device_token';
  static const _prefsRoleKey = 'fcm_app_role';

  bool _ready = false;
  bool _tokenRefreshBound = false;
  ApiClient? _client;
  void Function(Map<String, String> data)? onOpen;

  /// Wire the authenticated [ApiClient] once Provider is up.
  void attachApiClient(ApiClient client) {
    _client = client;
  }

  Future<void> init() async {
    if (_ready) return;
    await LocalNotifications.init();

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // Android notification channel used by backend `FCM_ANDROID_CHANNEL`.
    await LocalNotifications.ensurePushChannel();

    FirebaseMessaging.onMessage.listen(_onForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpened);
    LocalNotifications.onNotificationTap = _onLocalTap;

    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      _scheduleOpen(initial.data);
    }
    final launch = await LocalNotifications.consumeLaunchPayload();
    if (launch != null) {
      _scheduleOpen(launch);
    }

    _ready = true;
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    _refreshSystemAlerts(message.data);
    final n = message.notification;
    final title = n?.title ?? '${message.data['title'] ?? 'ShuleXpert'}';
    final body = n?.body ?? '${message.data['body'] ?? ''}';
    if (title.trim().isEmpty && body.trim().isEmpty) return;
    await LocalNotifications.show(
      id: message.hashCode & 0x7fffffff,
      title: title.isEmpty ? 'ShuleXpert' : title,
      body: body.isEmpty ? ' ' : body,
      payload: jsonEncode(message.data),
      channelId: LocalNotifications.pushChannelId,
    );
  }

  void _onMessageOpened(RemoteMessage message) {
    _refreshSystemAlerts(message.data);
    _openData(message.data);
  }

  void _refreshSystemAlerts(Map<String, dynamic> data) {
    final screen = '${data['screen'] ?? ''}'.toLowerCase();
    final event = '${data['event'] ?? ''}'.toLowerCase();
    if (screen == 'system_alerts' || event.startsWith('system_alert')) {
      SystemAlerts.instance.refresh();
    }
  }

  void _onLocalTap(String? payload) {
    final data = _decodePayload(payload);
    if (data.isNotEmpty) _openData(data);
  }

  void _scheduleOpen(Map<String, dynamic> raw) {
    final data = <String, String>{
      for (final e in raw.entries) e.key: '${e.value}',
    };
    // Router may not be ready yet during cold start.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      _openData(data);
    });
  }

  void _openData(Map<String, dynamic> raw) {
    final data = <String, String>{
      for (final e in raw.entries) e.key: '${e.value}'.trim(),
    };
    onOpen?.call(data);
  }

  Map<String, String> _decodePayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        return {for (final e in decoded.entries) '${e.key}': '${e.value}'};
      }
    } catch (_) {}
    return const {};
  }

  /// Maps app [UserRole] storage keys / labels to API `app_role`.
  static String appRoleFor(String roleName) {
    switch (roleName.trim().toLowerCase()) {
      case 'teacher':
        return 'teacher';
      case 'superadmin':
      case 'super_admin':
        return 'superadmin';
      case 'board':
        return 'board';
      case 'hostel':
        return 'hostel';
      case 'transport':
        return 'transport';
      case 'watchman':
      case 'staff':
      case 'academic':
        return 'staff';
      case 'parent':
      default:
        return 'parent';
    }
  }

  Future<String?> currentToken() async {
    try {
      // Backend FCM (legacy / HTTP v1) expects the classic device token.
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsTokenKey, token);
        return token;
      }
    } catch (e) {
      debugPrint('FCM getToken failed: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefsTokenKey);
  }

  /// After login / session restore: get FCM token and POST /device-token.
  Future<void> registerWithBackend({
    required String appRole,
    int? schoolId,
    String? deviceName,
  }) async {
    await init();
    final token = await currentToken();
    if (token == null || token.isEmpty) {
      debugPrint('FCM: no token available to register');
      return;
    }
    final client = _client;
    if (client == null) {
      debugPrint('FCM: ApiClient not attached yet');
      return;
    }
    final name = (deviceName == null || deviceName.trim().isEmpty)
        ? await GpsDeviceKeyStore.instance.deviceName()
        : deviceName.trim();
    final role = appRoleFor(appRole);
    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    try {
      await client.post(
        '/device-token',
        body: {
          'token': token,
          'platform': platform,
          'device_name': name,
          'app_role': role,
          'schoolID': ?schoolId,
        },
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsTokenKey, token);
      await prefs.setString(_prefsRoleKey, role);
      debugPrint('FCM: device token registered ($role)');
    } catch (e) {
      debugPrint('FCM: register failed: $e');
    }

    // Keep server in sync if FCM rotates the token.
    if (!_tokenRefreshBound) {
      _tokenRefreshBound = true;
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsTokenKey, newToken);
        final savedRole = prefs.getString(_prefsRoleKey) ?? role;
        try {
          await _client?.post(
            '/device-token',
            body: {
              'token': newToken,
              'platform': platform,
              'device_name': name,
              'app_role': savedRole,
              'schoolID': ?schoolId,
            },
          );
        } catch (_) {}
      });
    }
  }

  /// Stop pushes only when the user explicitly disables notifications in
  /// settings. Passes `disable_notifications: true` so the server removes the
  /// token. **Do not call from logout** — logout keeps the FCM token so pushes
  /// still arrive when the app is closed / logged out.
  Future<void> disableNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_prefsTokenKey) ?? await currentToken();
    if (token == null || token.isEmpty) return;
    final client = _client;
    if (client == null) return;
    try {
      await client.post(
        '/device-token/unregister',
        body: {'token': token, 'disable_notifications': true},
      );
      debugPrint('FCM: notifications disabled for token');
    } catch (e) {
      debugPrint('FCM: disable notifications failed: $e');
      try {
        await _client?.delete(
          '/device-token',
          body: {'token': token, 'disable_notifications': true},
        );
      } catch (_) {}
    }
  }

  /// Logout helper: intentionally a no-op. Documents that FCM must survive
  /// session clear (no unregister, no FirebaseMessaging.deleteToken).
  Future<void> preserveTokenAcrossLogout() async {
    debugPrint('FCM: token preserved across logout');
  }

  static String _schoolTicketRoute(Map<String, String> data) {
    final tid = (data['ticket_id'] ?? data['ticketID'] ?? '').trim();
    if (tid.isEmpty) return '/support-tickets';
    return Uri(
      path: '/support-tickets',
      queryParameters: {'ticket_id': tid},
    ).toString();
  }

  /// Resolve `data.screen` / `data.event` to an in-app route.
  static String? routeForPayload(Map<String, String> data) {
    final screen = (data['screen'] ?? '').toLowerCase();
    final event = (data['event'] ?? '').toLowerCase();
    final key = screen.isNotEmpty ? screen : event;
    final examId = (data['examID'] ?? data['exam_id'] ?? '').trim();
    final studentId = (data['studentID'] ?? data['student_id'] ?? '').trim();

    switch (key) {
      case 'notebook':
        return '/notebook';
      case 'superadmin_customer_inquiries':
      case 'customer_inquiry':
      case 'customer_inquiries':
        final inquiryId = (data['inquiry_id'] ?? data['inquiryID'] ?? '')
            .trim();
        if (inquiryId.isNotEmpty) {
          return '/super-admin/inquiries/$inquiryId';
        }
        return '/super-admin/inquiries';
      case 'superadmin_school_requests':
      case 'school_registration':
      case 'school_registration_verified':
      case 'school_registration_rejected':
      case 'otp_phone_released':
      case 'school_requests':
        final rid = (data['registration_id'] ?? data['request_id'] ?? '')
            .trim();
        if (rid.isNotEmpty) {
          return '/super-admin/school-requests/$rid';
        }
        return '/super-admin/school-requests';
      case 'superadmin_user_password':
      case 'user_credentials_sent':
        return '/super-admin/user-password';
      case 'superadmin_schools':
      case 'superadmin_school_view':
      case 'superadmin_school_edit':
      case 'superadmin_school_register':
        final sid = (data['schoolID'] ?? data['school_id'] ?? '').trim();
        if (key == 'superadmin_school_register') {
          return '/super-admin/schools/register';
        }
        if (sid.isNotEmpty) {
          if (key == 'superadmin_school_edit') {
            return '/super-admin/schools/$sid/edit';
          }
          return '/super-admin/schools/$sid';
        }
        return '/super-admin/schools';
      case 'superadmin_system_alerts':
        final schoolId = (data['schoolID'] ?? data['school_id'] ?? '').trim();
        final alertId = (data['alert_id'] ?? data['alertID'] ?? '').trim();
        final userType = (data['target_user_type'] ?? data['user_type'] ?? '')
            .trim();
        final q = <String, String>{
          if (schoolId.isNotEmpty) 'schoolID': schoolId,
          if (userType.isNotEmpty) 'user_type': userType,
          if (alertId.isNotEmpty) 'alert_id': alertId,
        };
        if (q.isEmpty) return '/super-admin/system-alerts';
        return Uri(
          path: '/super-admin/system-alerts',
          queryParameters: q,
        ).toString();
      // School roles open /system-alerts; the router sends super admin on to
      // /super-admin/system-alerts with the same query.
      case 'system_alerts':
      case 'system_alert_created':
      case 'system_alert_updated':
        final aid = (data['alert_id'] ?? data['alertID'] ?? '').trim();
        final sid = (data['schoolID'] ?? data['school_id'] ?? '').trim();
        final ut = (data['target_user_type'] ?? data['user_type'] ?? '').trim();
        final q = <String, String>{
          if (aid.isNotEmpty) 'alert_id': aid,
          if (sid.isNotEmpty) 'schoolID': sid,
          if (ut.isNotEmpty) 'user_type': ut,
        };
        return Uri(
          path: '/system-alerts',
          queryParameters: q.isEmpty ? null : q,
        ).toString();
      case 'superadmin_system_logs':
      case 'ip_blocked':
      case 'ip_unblocked':
        final ip = (data['ip_address'] ?? data['ip'] ?? '').trim();
        if (ip.isNotEmpty) {
          return Uri(
            path: '/super-admin/logs/visitor',
            queryParameters: {'ip': ip, 'ip_address': ip},
          ).toString();
        }
        return '/super-admin/logs';
      case 'support_tickets':
      case 'support_ticket_status':
        return _schoolTicketRoute(data);
      case 'superadmin_support_tickets':
      case 'superadmin_support_ticket_view':
        final saTid = (data['ticket_id'] ?? data['ticketID'] ?? '').trim();
        if (saTid.isNotEmpty) return '/super-admin/tickets/$saTid';
        return '/super-admin/tickets';
      case 'support_ticket':
      case 'support_ticket_reply':
        final fromSa = (data['from_super_admin'] ?? '').trim();
        if (fromSa == '1' || fromSa.toLowerCase() == 'true') {
          return _schoolTicketRoute(data);
        }
        final tid = (data['ticket_id'] ?? data['ticketID'] ?? '').trim();
        if (tid.isNotEmpty) return '/super-admin/tickets/$tid';
        return '/super-admin/tickets';
      case 'superadmin_sms_config':
      case 'superadmin_sms_config_edit':
      case 'sms_config_saved':
        final sid = (data['schoolID'] ?? data['school_id'] ?? '').trim();
        if (sid.isNotEmpty) return '/super-admin/sms-config/$sid';
        return '/super-admin/sms-config';
      case 'results':
      case 'result_published':
        return '/parent-results';
      case 'report':
      case 'report_published':
        return '/parent-report';
      case 'home_package':
      case 'home_packages':
      case 'home_package_released':
        return '/parent-home-packages';
      case 'notes':
      case 'note':
      case 'note_uploaded':
        return '/parent-notes';
      case 'past_paper':
      case 'past_papers':
      case 'past_paper_uploaded':
        return '/parent-past-papers';
      case 'attendance':
      case 'attendance_alert':
        return '/attendance';
      case 'exams':
      case 'exam_reminder':
        return '/parent-subjects';
      case 'fees':
      case 'fee':
      case 'fee_control_number':
      case 'fee_debt_reminder':
        return '/fees';
      case 'payments':
        return '/parent-payments';
      case 'permission':
      case 'permissions':
      case 'permission_decision':
        return '/parent-permissions';
      case 'notices':
        return '/notices';
      case 'announcement':
      case 'announcements':
        return '/announcements';
      case 'pocket_money':
      case 'pocket_money_deposit':
      case 'pocket_money_issued':
      case 'pocket_money_assigned':
        return '/pocket-money';
      case 'transport':
      case 'transport_trip_started':
      case 'transport_child_boarded':
      case 'transport_child_landed':
      case 'transport_trip_completed':
      case 'transport_force_completed':
        return '/transport/trips';
      case 'sessions':
      case 'session':
      case 'session_started':
        return '/teacher/sessions';
      case 'timetable':
      case 'session_timetable_updated':
        return '/teacher/m/timetable';
      case 'exam_timetable_created':
      case 'exam_supervise_assigned':
      case 'exam_slot_due':
      case 'exam_duty_today':
        return '/teacher/exams';
      case 'add_results':
      case 'result_entry_assigned':
        return '/teacher/exams/add-results';
      case 'duty_book':
      case 'duty_assigned':
        return '/teacher/m/duty-book';
      case 'result_approval_needed':
        if (examId.isNotEmpty) {
          return '/teacher/exams/result-approvals/$examId';
        }
        return '/teacher/exams/result-approvals';
      case 'result_approved':
      case 'result_rejected':
      case 'result_step_approved':
        return '/teacher/exams/result-approvals';
      case 'exam_paper_submitted':
      case 'exam_paper_next_approver':
      case 'exam_paper_decision':
        return '/teacher/exams/papers';
      case 'sgpm':
      case 'sgpm_assignment':
      case 'sgpm_submission':
      case 'sgpm_approval':
      case 'sgpm_general':
        return '/staff/sgpm';
      case 'goals':
      case 'goals_direct':
      case 'goal_assigned':
        return '/teacher/m/goals';
      case 'goals_review':
      case 'goal_submission':
        return '/teacher/m/goals';
      case 'goals_assigned':
      case 'goal_approval':
        return '/teacher/m/goals';
      case 'store':
      case 'store_requested':
      case 'store_rejected':
      case 'store_issued':
      case 'store_returned':
      case 'store_incident':
        return '/teacher/m/store-requisitions';
      case 'calendar':
      case 'calendar_holiday_created':
      case 'calendar_event_created':
      case 'calendar_holiday_due':
      case 'calendar_event_due':
        return '/teacher/m/calendar';
      case 'board':
      case 'board_meeting':
      case 'board_meeting_scheduled':
      case 'meetings':
        return '/board/meetings';
      case 'hostel':
      case 'hostel_alert':
        return '/hostel';
      default:
        if (key.contains('pocket')) return '/pocket-money';
        if (key.contains('transport')) return '/transport/trips';
        if (key.contains('board')) return '/board/meetings';
        if (key.contains('hostel')) return '/hostel';
        if (key.contains('fee')) return '/fees';
        if (key.contains('result_entry') || key.contains('add_results')) {
          return '/teacher/exams/add-results';
        }
        if (key.contains('duty')) return '/teacher/m/duty-book';
        if (key.contains('result')) return '/parent-results';
        if (key.contains('exam')) return '/teacher/exams';
        if (key.contains('goal')) return '/teacher/m/goals';
        if (key.contains('store')) return '/teacher/m/store-requisitions';
        if (key.contains('calendar')) return '/teacher/m/calendar';
        if (key.contains('inquiry')) return '/super-admin/inquiries';
        if (key.contains('school_request') ||
            key.contains('registration') ||
            key.contains('otp')) {
          return '/super-admin/school-requests';
        }
        if (key.contains('password') || key.contains('credential')) {
          return '/super-admin/user-password';
        }
        if (key.contains('alert')) return '/system-alerts';
        if (key.contains('ticket')) {
          if (key.contains('superadmin')) return '/super-admin/tickets';
          return _schoolTicketRoute(data);
        }
        if (key.contains('sms_config') || key.contains('sms-config')) {
          return '/super-admin/sms-config';
        }
        if (key.contains('log') ||
            key.contains('ip_block') ||
            key.contains('visitor')) {
          final ip = (data['ip_address'] ?? data['ip'] ?? '').trim();
          if (ip.isNotEmpty) {
            return Uri(
              path: '/super-admin/logs/visitor',
              queryParameters: {'ip': ip},
            ).toString();
          }
          return '/super-admin/logs';
        }
        if (studentId.isNotEmpty) return '/pocket-money';
        return null;
    }
  }
}
