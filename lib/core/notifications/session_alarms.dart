import 'dart:convert';

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'alarm_tones.dart';
import 'local_notifications.dart';

/// Lead time before session start for a scheduled alarm.
enum SessionAlarmLead {
  atStart(0),
  min5(5),
  min10(10),
  min15(15),
  min30(30);

  final int minutes;
  const SessionAlarmLead(this.minutes);
}

class SessionAlarm {
  final int sessionId;
  final String date;
  final DateTime fireAt;
  final DateTime sessionStart;
  final int leadMinutes;
  final String subject;
  final String klass;
  final String toneId;

  const SessionAlarm({
    required this.sessionId,
    required this.date,
    required this.fireAt,
    required this.sessionStart,
    required this.leadMinutes,
    required this.subject,
    required this.klass,
    this.toneId = 'default',
  });

  AlarmTone get tone => AlarmTone.fromId(toneId);

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'date': date,
        'fireAt': fireAt.toIso8601String(),
        'sessionStart': sessionStart.toIso8601String(),
        'leadMinutes': leadMinutes,
        'subject': subject,
        'klass': klass,
        'toneId': toneId,
      };

  factory SessionAlarm.fromJson(Map<String, dynamic> j) => SessionAlarm(
        sessionId: j['sessionId'] as int,
        date: '${j['date'] ?? ''}',
        fireAt: DateTime.parse('${j['fireAt']}'),
        sessionStart: DateTime.parse('${j['sessionStart']}'),
        leadMinutes: j['leadMinutes'] as int? ?? 0,
        subject: '${j['subject'] ?? ''}',
        klass: '${j['klass'] ?? ''}',
        toneId: '${j['toneId'] ?? 'default'}',
      );

  String get key => '$sessionId|$date';
}

/// Persist + schedule per-session alarms (exact local notifications).
class SessionAlarms {
  SessionAlarms._();

  static const _prefsKey = 'teacher_session_alarms_v1';
  static const _tonePrefsKey = 'teacher_session_alarm_tone_v1';
  static bool _tzReady = false;

  static Future<void> ensureTimezone() async {
    if (_tzReady) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('Africa/Dar_es_Salaam'));
      } catch (_) {}
    }
    _tzReady = true;
  }

  static int notificationIdFor(int sessionId, String date) {
    final h = Object.hash(sessionId, date);
    return (h.abs() % 2000000000) + 1000;
  }

  static Future<AlarmTone> preferredTone() async {
    final prefs = await SharedPreferences.getInstance();
    return AlarmTone.fromId(prefs.getString(_tonePrefsKey));
  }

  static Future<void> setPreferredTone(AlarmTone tone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tonePrefsKey, tone.id);
  }

  static Future<Map<String, SessionAlarm>> _loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String, SessionAlarm>{};
      final now = DateTime.now();
      for (final e in map.entries) {
        final a = SessionAlarm.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        );
        if (a.fireAt.isAfter(now.subtract(const Duration(minutes: 1)))) {
          out[e.key] = a;
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveAll(Map<String, SessionAlarm> all) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({for (final e in all.entries) e.key: e.value.toJson()}),
    );
  }

  static Future<SessionAlarm?> get({
    required int sessionId,
    required String date,
  }) async {
    final all = await _loadAll();
    return all['$sessionId|$date'];
  }

  static Future<Set<String>> activeKeys() async {
    final all = await _loadAll();
    return all.keys.toSet();
  }

  static Future<SessionAlarm> schedule({
    required int sessionId,
    required String date,
    required DateTime sessionStart,
    required SessionAlarmLead lead,
    required String subject,
    required String klass,
    required bool swahili,
    AlarmTone tone = AlarmTone.systemDefault,
  }) async {
    await ensureTimezone();
    await LocalNotifications.init();
    await setPreferredTone(tone);

    final fireAt = sessionStart.subtract(Duration(minutes: lead.minutes));
    if (!fireAt.isAfter(DateTime.now())) {
      throw StateError(
        swahili
            ? 'Muda wa kengele umepita'
            : 'Alarm time is already in the past',
      );
    }

    final title = swahili ? 'Kengele ya kipindi' : 'Session alarm';
    final body = [
      if (subject.isNotEmpty) subject,
      if (klass.isNotEmpty) klass,
      '${sessionStart.hour.toString().padLeft(2, '0')}:${sessionStart.minute.toString().padLeft(2, '0')}',
      if (lead.minutes == 0)
        (swahili ? 'Inaanza sasa' : 'Starting now')
      else
        (swahili
            ? 'Baada ya dakika ${lead.minutes}'
            : 'In ${lead.minutes} min'),
    ].join(' · ');

    final id = notificationIdFor(sessionId, date);
    await LocalNotifications.schedule(
      id: id,
      title: title,
      body: body,
      when: fireAt,
      tone: tone,
    );

    final alarm = SessionAlarm(
      sessionId: sessionId,
      date: date,
      fireAt: fireAt,
      sessionStart: sessionStart,
      leadMinutes: lead.minutes,
      subject: subject,
      klass: klass,
      toneId: tone.id,
    );
    final all = await _loadAll();
    all[alarm.key] = alarm;
    await _saveAll(all);
    return alarm;
  }

  static Future<void> cancel({
    required int sessionId,
    required String date,
  }) async {
    await LocalNotifications.cancel(notificationIdFor(sessionId, date));
    final all = await _loadAll();
    all.remove('$sessionId|$date');
    await _saveAll(all);
  }
}
