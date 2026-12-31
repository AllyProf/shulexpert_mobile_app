/// Short phrases such as "2 min ago" or "dakika 2 zilizopita".
String relativeTime(Object? raw, {required bool swahili, DateTime? now}) {
  final clock = now ?? DateTime.now();
  final parsed = parseServerTime(raw, now: clock);
  if (parsed == null) {
    final text = '${raw ?? ''}'.trim();
    return text;
  }
  var seconds = clock.difference(parsed).inSeconds;
  if (seconds < 0) seconds = 0;

  if (seconds < 45) return swahili ? 'Sasa hivi' : 'Just now';

  final minutes = (seconds / 60).round();
  if (minutes < 60) {
    return swahili ? 'Dakika $minutes zilizopita' : '$minutes min ago';
  }

  final hours = (minutes / 60).round();
  if (hours < 24) {
    if (swahili) {
      return hours == 1 ? 'Saa 1 iliyopita' : 'Saa $hours zilizopita';
    }
    return hours == 1 ? '1 hour ago' : '$hours hours ago';
  }

  final days = (hours / 24).round();
  if (days < 7) {
    if (swahili) {
      return days == 1 ? 'Siku 1 iliyopita' : 'Siku $days zilizopita';
    }
    return days == 1 ? '1 day ago' : '$days days ago';
  }

  final weeks = (days / 7).round();
  if (days < 30) {
    if (swahili) {
      return weeks == 1 ? 'Wiki 1 iliyopita' : 'Wiki $weeks zilizopita';
    }
    return weeks == 1 ? '1 week ago' : '$weeks weeks ago';
  }

  final months = (days / 30).round();
  if (days < 365) {
    if (swahili) {
      return months == 1 ? 'Mwezi 1 uliopita' : 'Miezi $months iliyopita';
    }
    return months == 1 ? '1 month ago' : '$months months ago';
  }

  final years = (days / 365).round();
  if (swahili) {
    return years == 1 ? 'Mwaka 1 uliopita' : 'Miaka $years iliyopita';
  }
  return years == 1 ? '1 year ago' : '$years years ago';
}

/// Calendar day for scheduled events, such as "12 Jan 2027".
String shortDate(Object? raw, {required bool swahili}) {
  final parsed = parseServerTime(raw);
  if (parsed == null) return '${raw ?? ''}'.trim();
  const en = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  const sw = [
    'Jan',
    'Feb',
    'Mac',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final month = (swahili ? sw : en)[parsed.month - 1];
  return '${parsed.day} $month ${parsed.year}';
}

DateTime? parseServerTime(Object? raw, {DateTime? now}) {
  if (raw == null) return null;
  if (raw is DateTime) return raw.toLocal();
  if (raw is num) {
    final n = raw.toInt();
    if (n <= 0) return null;
    final ms = n > 9999999999 ? n : n * 1000;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
  }
  final text = '$raw'.trim();
  if (text.isEmpty) return null;
  final iso = DateTime.tryParse(text.replaceFirst(' ', 'T'));
  if (iso != null) return iso.toLocal();
  final age = _phraseAge(text.toLowerCase());
  return age == null ? null : (now ?? DateTime.now()).subtract(age);
}

/// True when [raw] is a rounded phrase such as "2 hours ago".
bool isApproximateTime(Object? raw) =>
    raw is String && _phraseAge(raw.trim().toLowerCase()) != null;

final _englishAge = RegExp(
  r'^(\d+|an?|one|a few)\s+(second|sec|minute|min|hour|hr|day|week|month|year)s?\s+ago$',
);
final _swahiliAge = RegExp(
  r'^(?:tokea\s+)?(sekunde|dakika|saa|masaa|siku|masiku|wiki|mwezi|miezi|mwaka|miaka)\s+(\d+|moja|mmoja|limoja)(?:\s+\S+)?$',
);

Duration? _phraseAge(String text) {
  if (text == 'just now' ||
      text == 'sasa hivi' ||
      text == 'tokea hivi punde' ||
      text == 'hivi punde') {
    return Duration.zero;
  }
  String unit;
  String count;
  final en = _englishAge.firstMatch(text);
  if (en != null) {
    count = en[1]!;
    unit = en[2]!;
  } else {
    final sw = _swahiliAge.firstMatch(text);
    if (sw == null) return null;
    unit = sw[1]!;
    count = sw[2]!;
  }
  final n = int.tryParse(count) ?? 1;
  return switch (unit) {
    'second' || 'sec' || 'sekunde' => Duration(seconds: n),
    'minute' || 'min' || 'dakika' => Duration(minutes: n),
    'hour' || 'hr' || 'saa' || 'masaa' => Duration(hours: n),
    'day' || 'siku' || 'masiku' => Duration(days: n),
    'week' || 'wiki' => Duration(days: 7 * n),
    'month' || 'mwezi' || 'miezi' => Duration(days: 30 * n),
    _ => Duration(days: 365 * n),
  };
}

/// First usable timestamp on a result card or alert.
DateTime? itemTime(Map<String, dynamic> item, {DateTime? now}) {
  for (final key in const [
    'published_at',
    'created_at_raw',
    'created_at',
    'date',
  ]) {
    final parsed = parseServerTime(item[key], now: now);
    if (parsed != null) return parsed;
  }
  return null;
}

/// Newest first. Ties and items without a time keep their original order,
/// with undated items at the end.
List<Map<String, dynamic>> sortNewestFirst(
  List<Map<String, dynamic>> items, {
  DateTime? Function(Map<String, dynamic> item)? timeOf,
}) {
  final now = DateTime.now();
  final keyed = [
    for (var i = 0; i < items.length; i++)
      (i, timeOf != null ? timeOf(items[i]) : itemTime(items[i], now: now)),
  ];
  keyed.sort((a, b) {
    final da = a.$2;
    final db = b.$2;
    if (da != null && db != null) {
      final byTime = db.compareTo(da);
      if (byTime != 0) return byTime;
    } else if (da != null) {
      return -1;
    } else if (db != null) {
      return 1;
    }
    return a.$1.compareTo(b.$1);
  });
  return [for (final k in keyed) items[k.$1]];
}
