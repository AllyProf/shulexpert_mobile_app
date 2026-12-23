import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

/// Built-in alarm tones teachers can pick for a session reminder.
enum AlarmTone {
  systemDefault('default', 'Default alarm', 'Kengele ya kawaida', null),
  bright('alarm_bright', 'Bright', 'Yenye nguvu', 'assets/sounds/alarm_bright.wav'),
  soft('alarm_soft', 'Soft', 'Lain', 'assets/sounds/alarm_soft.wav'),
  pulse('alarm_pulse', 'Pulse', 'Miwili', 'assets/sounds/alarm_pulse.wav');

  final String id;
  final String labelEn;
  final String labelSw;
  /// Asset path for preview; null = system default alarm.
  final String? asset;

  const AlarmTone(this.id, this.labelEn, this.labelSw, this.asset);

  String label(bool swahili) => swahili ? labelSw : labelEn;

  /// Android `res/raw` name (no extension) for scheduled notifications.
  String? get rawSound => asset == null ? null : id;

  static AlarmTone fromId(String? id) {
    for (final t in AlarmTone.values) {
      if (t.id == id) return t;
    }
    return AlarmTone.systemDefault;
  }

  static final _player = FlutterRingtonePlayer();

  static Future<void> stopPreview() => _player.stop();

  Future<void> preview() async {
    await _player.stop();
    if (asset == null) {
      await _player.playAlarm(volume: 1, looping: false, asAlarm: true);
      return;
    }
    await _player.play(
      fromAsset: asset,
      volume: 1,
      looping: false,
      asAlarm: true,
    );
  }
}
