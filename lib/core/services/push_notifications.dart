import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../notifications/local_notifications.dart';
import 'gps_device_key_store.dart';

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
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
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
    _openData(message.data);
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
        return {
          for (final e in decoded.entries) '${e.key}': '${e.value}',
        };
      }
    } catch (_) {}
    return const {};
  }

  /// Maps app [UserRole] storage keys / labels to API `app_role`.
  static String appRoleFor(String roleName) {
    switch (roleName.trim().toLowerCase()) {
      case 'teacher':
        return 'teacher';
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
    final platform =
        defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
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
        body: {
          'token': token,
          'disable_notifications': true,
        },
      );
      debugPrint('FCM: notifications disabled for token');
    } catch (e) {
      debugPrint('FCM: disable notifications failed: $e');
      try {
        await _client?.delete(
          '/device-token',
          body: {
            'token': token,
            'disable_notifications': true,
          },
        );
      } catch (_) {}
    }
  }

  /// Logout helper: intentionally a no-op. Documents that FCM must survive
  /// session clear (no unregister, no FirebaseMessaging.deleteToken).
  Future<void> preserveTokenAcrossLogout() async {
    debugPrint('FCM: token preserved across logout');
  }

  /// Resolve `data.screen` / `data.event` to an in-app route.
  static String? routeForPayload(Map<String, String> data) {
    final screen = (data['screen'] ?? '').toLowerCase();
    final event = (data['event'] ?? '').toLowerCase();
    final key = screen.isNotEmpty ? screen : event;
    final examId = (data['examID'] ?? data['exam_id'] ?? '').trim();
    final studentId = (data['studentID'] ?? data['student_id'] ?? '').trim();

    switch (key) {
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
        if (studentId.isNotEmpty) return '/pocket-money';
        return null;
    }
  }
}
