import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'alarm_tones.dart';

class NotebookAlarmException implements Exception {
  final String message;
  const NotebookAlarmException(this.message);
  @override
  String toString() => message;
}

/// Thin wrapper around system tray notifications (Android shade style).
class LocalNotifications {
  LocalNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static final Set<String> _channelsReady = {};

  static const _channelId = 'shulexpert_sessions';
  static const _channelName = 'Session alerts';
  static const _channelDesc = 'Upcoming and live class sessions';

  /// Backend `FCM_ANDROID_CHANNEL` default.
  static const pushChannelId = 'shule_alerts';
  static const _pushChannelName = 'ShuleXpert alerts';
  static const _pushChannelDesc = 'School push notifications';

  static void Function(String? payload)? onNotificationTap;

  static String _alarmChannelId(AlarmTone tone) =>
      'shulexpert_session_alarms_${tone.id}';

  static Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      const InitializationSettings(
        android: android,
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        onNotificationTap?.call(response.payload);
      },
    );
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.high,
      ),
    );
    await ensurePushChannel();
    for (final tone in AlarmTone.values) {
      await _ensureAlarmChannel(tone);
    }
    _ready = true;
  }

  static Future<void> ensurePushChannel() async {
    if (_channelsReady.contains(pushChannelId)) return;
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        pushChannelId,
        _pushChannelName,
        description: _pushChannelDesc,
        importance: Importance.high,
      ),
    );
    _channelsReady.add(pushChannelId);
  }

  /// Payload from a cold-start notification tap (if any).
  static Future<Map<String, dynamic>?> consumeLaunchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    final payload = details?.notificationResponse?.payload;
    if (payload == null || payload.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry('$k', v));
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _ensureAlarmChannel(AlarmTone tone) async {
    final id = _alarmChannelId(tone);
    if (_channelsReady.contains(id)) return;
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(
      AndroidNotificationChannel(
        id,
        'Session alarms · ${tone.labelEn}',
        description: 'Alarms you set for teaching sessions',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: tone.rawSound == null
            ? null
            : RawResourceAndroidNotificationSound(tone.rawSound!),
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    _channelsReady.add(id);
  }

  static NotificationDetails _details({
    required String channelId,
    required String channelName,
    required String channelDesc,
    required Importance importance,
    required Priority priority,
    required String title,
    required String body,
    bool alarm = false,
    AlarmTone tone = AlarmTone.systemDefault,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: importance,
        priority: priority,
        category: alarm
            ? AndroidNotificationCategory.alarm
            : AndroidNotificationCategory.reminder,
        fullScreenIntent: alarm,
        playSound: true,
        enableVibration: true,
        sound: alarm && tone.rawSound != null
            ? RawResourceAndroidNotificationSound(tone.rawSound!)
            : null,
        // Do not set summaryText — Android shows it next to the app label and
        // caused "ShuleXpert ShuleXpert" in the notification shade.
        styleInformation: BigTextStyleInformation(body, contentTitle: title),
        audioAttributesUsage: alarm
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
      ),
    );
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? channelId,
  }) async {
    await init();
    final idChannel = channelId ?? _channelId;
    final isPush = idChannel == pushChannelId;
    await _plugin.show(
      id,
      title,
      body,
      _details(
        channelId: idChannel,
        channelName: isPush ? _pushChannelName : _channelName,
        channelDesc: isPush ? _pushChannelDesc : _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        title: title,
        body: body,
      ),
      payload: payload,
    );
  }

  static Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    AlarmTone tone = AlarmTone.systemDefault,
  }) async {
    await init();
    await _ensureAlarmChannel(tone);
    final channelId = _alarmChannelId(tone);
    final scheduled = tz.TZDateTime.from(when, tz.local);
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduled,
      _details(
        channelId: channelId,
        channelName: 'Session alarms · ${tone.labelEn}',
        channelDesc: 'Alarms you set for teaching sessions',
        importance: Importance.max,
        priority: Priority.max,
        title: title,
        body: body,
        alarm: true,
        tone: tone,
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> scheduleNotebook({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String owner,
    required String noteId,
    bool urgent = false,
    bool daily = false,
    AlarmTone tone = AlarmTone.systemDefault,
  }) async {
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final enabled = await android.requestNotificationsPermission();
      if (enabled == false) {
        throw const NotebookAlarmException(
          'Allow notifications to set an alarm for this note.',
        );
      }
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final enabled = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      if (enabled == false) {
        throw const NotebookAlarmException(
          'Allow notifications to set an alarm for this note.',
        );
      }
    }

    final channelId = 'shulexpert_notebook_alarms_${tone.id}';
    final sound = tone.rawSound == null
        ? null
        : RawResourceAndroidNotificationSound(tone.rawSound!);
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        channelId,
        'Notebook alarms · ${tone.labelEn}',
        description: 'Alarms you set for your notes',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: sound,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    final exact = android == null
        ? true
        : (await android.canScheduleExactNotifications() ?? false);
    final heading = urgent ? 'Urgent: $title' : title;
    await _plugin.zonedSchedule(
      id,
      heading,
      body,
      tz.TZDateTime.from(when, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          'Notebook alarms · ${tone.labelEn}',
          channelDescription: 'Alarms you set for your notes',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          playSound: true,
          enableVibration: true,
          sound: sound,
          color: urgent ? const Color(0xFFD32F2F) : null,
          visibility: NotificationVisibility.private,
          styleInformation: BigTextStyleInformation(
            body,
            contentTitle: heading,
          ),
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: daily ? DateTimeComponents.time : null,
      payload: jsonEncode({
        'screen': 'notebook',
        'owner': owner,
        'noteId': noteId,
      }),
    );
  }

  static Future<void> cancel(int id) async {
    await init();
    await _plugin.cancel(id);
  }
}
