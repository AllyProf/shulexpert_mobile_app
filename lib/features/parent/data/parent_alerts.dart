import '../../../core/utils/relative_time.dart';

/// One alert per event. The dashboard repeats "New Result Available" once
/// for every subject, and those rows are not always released to parents.
List<Map<String, dynamic>> tidyParentAlerts(
  List<Map<String, dynamic>> alerts, {
  required List<Map<String, dynamic>> publishedCards,
  bool hideUnreleased = true,
}) {
  final now = DateTime.now();
  final index = _CardIndex(publishedCards);
  final seen = <String>{};
  final kept = <Map<String, dynamic>>[];
  for (final original in alerts) {
    var alert = _withFixedTime(original, now);
    if (_isResultAlert(alert)) {
      final card = index.match(alert);
      if (hideUnreleased && card == null) continue;
      if (card != null) alert = _linkedTo(alert, card);
    }
    final key = _alertKey(alert);
    if (!seen.add(key)) continue;
    kept.add(alert);
  }
  return _sorted(kept, now);
}

/// Home list: the parent's notifications plus live dashboard alerts such as
/// attendance, which the notification feed does not carry.
List<Map<String, dynamic>> mergeHomeAlerts(
  List<Map<String, dynamic>> notifications,
  List<Map<String, dynamic>> dashboardAlerts,
) {
  if (notifications.isEmpty) return dashboardAlerts;
  final live = dashboardAlerts.where((a) => _isLive(a) && !_isResultAlert(a));
  if (live.isEmpty) return notifications;
  return _sorted([...notifications, ...live], DateTime.now());
}

/// What the home "School updates" card may show: unread notifications plus
/// unread announcements, newest first. Old unread items are not news; they
/// stay in the alerts list.
List<Map<String, dynamic>> schoolUpdates({
  required List<Map<String, dynamic>> unreadNotifications,
  required List<Map<String, dynamic>> announcements,
  Set<String> hidden = const {},
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  final oldest = clock.subtract(const Duration(days: 30));
  final items = [
    ...unreadNotifications,
    for (final a in announcements)
      if (a['is_new'] == true)
        {
          'id': a['announcementID'] ?? a['id'],
          'source': 'announcement',
          'screen': 'announcements',
          'title': a['title'],
          'message': a['message'],
          'created_at': a['posted_at'],
        },
  ];
  return _sorted([
    for (final item in items)
      if (!hidden.contains(updateKey(item)) &&
          !(itemTime(item, now: clock)?.isBefore(oldest) ?? false))
        item,
  ], clock);
}

String updateKey(Map<String, dynamic> n) =>
    '${n['source'] ?? n['type'] ?? ''}:${n['id']}';

bool isUpcomingExamAlert(Map<String, dynamic> alert) =>
    '${alert['screen'] ?? ''}' == 'exams' ||
    '${alert['title'] ?? ''}'.toLowerCase().contains('upcoming exam');

bool _isLive(Map<String, dynamic> alert) =>
    '${alert['id'] ?? ''}'.startsWith('live_');

bool _isReport(Map<String, dynamic> alert) {
  final open = alert['open'] is Map ? alert['open'] as Map : const {};
  return '${alert['type'] ?? ''}' == 'report' ||
      '${alert['screen'] ?? ''}' == 'reports' ||
      '${open['type'] ?? ''}' == 'report';
}

/// Exam-result alerts only. Term reports have no exam card, and the server
/// deletes those notifications when a report is unpublished.
bool _isResultAlert(Map<String, dynamic> alert) {
  if (_isReport(alert) || isUpcomingExamAlert(alert)) return false;
  final kind =
      '${alert['type'] ?? ''} ${alert['source'] ?? ''} ${alert['screen'] ?? ''}'
          .toLowerCase()
          .trim();
  if (kind.contains('note') ||
      kind.contains('paper') ||
      kind.contains('package') ||
      kind.contains('attendance')) {
    return false;
  }
  final hay = '$kind ${alert['title'] ?? ''}'.toLowerCase();
  return hay.contains('result') ||
      hay.contains('exam') ||
      hay.contains('matokeo');
}

List<Map<String, dynamic>> _sorted(
  List<Map<String, dynamic>> items,
  DateTime now,
) {
  return sortNewestFirst(
    items,
    timeOf: (item) {
      final time = itemTime(item, now: now);
      if (time == null || !isUpcomingExamAlert(item)) return time;
      // Scheduled exams follow the last day's news, soonest first.
      final ahead = time.isAfter(now) ? time.difference(now) : Duration.zero;
      return now.subtract(const Duration(days: 1)).subtract(ahead ~/ 1000);
    },
  );
}

/// Pins phrases like "5 minutes ago" to a timestamp at load time.
Map<String, dynamic> _withFixedTime(Map<String, dynamic> alert, DateTime now) {
  if (parseServerTime(alert['created_at_raw']) != null) return alert;
  final phrase = alert['created_at'];
  if (!isApproximateTime(phrase)) return alert;
  return {
    ...alert,
    'created_at_raw': parseServerTime(phrase, now: now)!.millisecondsSinceEpoch,
  };
}

String _text(Object? v) => '${v ?? ''}'.trim();
String _norm(Object? v) =>
    _text(v).toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String _cardKey(Map<String, dynamic> card) =>
    '${_text(card['studentID'])}|${_text(card['examID'] ?? card['exam'])}';

Map<String, dynamic> _linkedTo(
  Map<String, dynamic> alert,
  Map<String, dynamic> card,
) {
  final open = card['open'];
  return {
    ...alert,
    'studentID': card['studentID'],
    'examID': card['examID'] ?? card['exam'],
    if (open is Map) 'open': open,
  };
}

final _extra = RegExp(r'\s*\(([^()]*)\)\s*$');
final _termOrYear = RegExp(r'^(term|muhula|·|\d{4}$)');
final _english = RegExp(r'^results for (.+) have been published for (.+)$');
final _swahili = RegExp(r'^matokeo ya (.+) yamechapishwa kwa (.+)$');

class _CardIndex {
  _CardIndex(List<Map<String, dynamic>> cards) {
    for (final card in cards) {
      final key = _cardKey(card);
      if (!key.startsWith('|') && !key.endsWith('|')) _byId[key] = card;
      final name = _norm(card['student_name'] ?? card['subtitle']);
      final exam = _examOf(card);
      if (name.isEmpty || exam.isEmpty) continue;
      (_byName['$name|$exam'] ??= []).add(card);
    }
    _cards = cards;
  }

  late final List<Map<String, dynamic>> _cards;
  final _byId = <String, Map<String, dynamic>>{};
  final _byName = <String, List<Map<String, dynamic>>>{};

  static String _examOf(Map<String, dynamic> card) =>
      _norm(card['exam_name'] ?? card['title']);

  Map<String, dynamic>? match(Map<String, dynamic> alert) {
    if (_cards.isEmpty) return null;
    final open = alert['open'] is Map ? alert['open'] as Map : const {};
    final student = _text(alert['studentID'] ?? open['student']);
    final exam = _text(alert['examID'] ?? open['exam']);
    if (student.isNotEmpty && exam.isNotEmpty) return _byId['$student|$exam'];

    final message = _norm(alert['message']);
    if (message.isEmpty) return null;

    var body = message;
    var extra = '';
    final suffix = _extra.firstMatch(message);
    if (suffix != null &&
        _termOrYear.hasMatch(suffix[1]!) &&
        (_english.hasMatch(message) || _swahili.hasMatch(message))) {
      extra = suffix[1]!;
      body = message.substring(0, suffix.start);
    }

    final parsed = _english.firstMatch(body) ?? _swahili.firstMatch(body);
    if (parsed != null) {
      final name = _norm(alert['student_name']).isNotEmpty
          ? _norm(alert['student_name'])
          : parsed[2]!;
      return _pick(_byName['$name|${parsed[1]}'], extra);
    }

    final split = message.indexOf(' - ');
    if (split > 0) {
      final found =
          _byName['${message.substring(0, split)}|${message.substring(split + 3)}'];
      if (found != null) return _pick(found, extra);
    }

    for (final card in _cards) {
      final name = _norm(card['student_name'] ?? card['subtitle']);
      final examName = _examOf(card);
      if (name.isEmpty || examName.isEmpty) continue;
      if (message.contains(name) && message.contains(examName)) return card;
    }
    return null;
  }

  /// Same exam name in several terms or years: use "(term x · 2026)".
  Map<String, dynamic>? _pick(
    List<Map<String, dynamic>>? options,
    String extra,
  ) {
    if (options == null || options.isEmpty) return null;
    if (options.length == 1 || extra.isEmpty) return options.first;
    int score(Map<String, dynamic> card) {
      final term = _norm(card['term']);
      final year = _norm(card['year']);
      return (term.isNotEmpty && extra.contains(term) ? 1 : 0) +
          (year.isNotEmpty && extra.contains(year) ? 1 : 0);
    }

    var best = options.first;
    for (final card in options.skip(1)) {
      if (score(card) > score(best)) best = card;
    }
    return best;
  }
}

/// Uses the time the school released the result to the parent.
List<Map<String, dynamic>> stampPublishTimes(
  List<Map<String, dynamic>> cards,
  List<Map<String, dynamic>> notifications,
) {
  final now = DateTime.now();
  final index = _CardIndex(cards);
  final times = <String, (DateTime, Object?, bool)>{};
  for (final note in notifications) {
    final hasIds =
        _text(note['studentID']).isNotEmpty && _text(note['examID']).isNotEmpty;
    if (_isReport(note)) continue;
    if (!hasIds && !_isResultAlert(note)) continue;
    final card = index.match(note);
    if (card == null) continue;
    final raw = note['created_at_raw'];
    final stamp = parseServerTime(raw) != null ? raw : note['created_at'];
    final parsed = parseServerTime(stamp, now: now);
    if (parsed == null) continue;
    final key = _cardKey(card);
    final previous = times[key];
    if (previous == null || parsed.isAfter(previous.$1)) {
      final approximate =
          isApproximateTime(note['created_at']) || isApproximateTime(stamp);
      times[key] = (
        parsed,
        isApproximateTime(stamp) ? parsed.millisecondsSinceEpoch : stamp,
        approximate,
      );
    }
  }
  final stamped = <Map<String, dynamic>>[];
  for (final card in cards) {
    final found = times[_cardKey(card)];
    if (found == null) {
      stamped.add({...card});
      continue;
    }
    final existing = parseServerTime(card['published_at']);
    // A rounded phrase must not push back a newer exact time.
    final keep = found.$3 && existing != null && existing.isAfter(found.$1);
    stamped.add({...card, if (!keep) 'published_at': found.$2});
  }
  return sortNewestFirst(stamped);
}

String _alertKey(Map<String, dynamic> alert) {
  final message = '${alert['message'] ?? ''}'.trim().toLowerCase();
  final title = '${alert['title'] ?? ''}'.trim().toLowerCase();
  final ids = '${_text(alert['studentID'])}|${_text(alert['examID'])}';
  final stamp = itemTime(alert);
  final minute = stamp == null
      ? '${alert['created_at'] ?? ''}'
      : '${stamp.year}-${stamp.month}-${stamp.day}-${stamp.hour}-${stamp.minute}';
  return '$title|$message|$ids|$minute';
}
