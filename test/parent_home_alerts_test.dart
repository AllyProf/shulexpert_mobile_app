import 'package:flutter_test/flutter_test.dart';
import 'package:shule_xpert/core/utils/relative_time.dart';
import 'package:shule_xpert/features/parent/data/parent_alerts.dart';

void main() {
  final now = DateTime(2026, 12, 29, 10, 21);

  test('relative time uses short phrases', () {
    expect(
      relativeTime(
        now.subtract(const Duration(minutes: 2)),
        swahili: false,
        now: now,
      ),
      '2 min ago',
    );
    expect(
      relativeTime(
        now.subtract(const Duration(hours: 2)),
        swahili: false,
        now: now,
      ),
      '2 hours ago',
    );
    expect(
      relativeTime(
        now.subtract(const Duration(days: 1)),
        swahili: false,
        now: now,
      ),
      '1 day ago',
    );
    expect(
      relativeTime('2026-04-14 22:41:17', swahili: true, now: now),
      'Miezi 9 iliyopita',
    );
  });

  test('repeated unreleased result alerts are hidden', () {
    final alerts = [
      for (var i = 0; i < 3; i++)
        {
          'type': 'result',
          'title': 'New Result Available',
          'message': 'Suleiman Mboya - Annual Exam',
          'created_at': '2026-04-14 22:41:17',
        },
      {
        'type': 'attendance',
        'title': 'Attendance Alert',
        'message': 'Asha was Absent',
        'created_at': '2026-12-29 08:00:00',
      },
    ];
    final tidy = tidyParentAlerts(alerts, publishedCards: const []);
    expect(tidy, hasLength(1));
    expect(tidy.single['title'], 'Attendance Alert');
  });

  test('released result alerts collapse to one row', () {
    final alerts = [
      for (var i = 0; i < 3; i++)
        {
          'type': 'result',
          'title': 'New Result Available',
          'message': 'Suleiman Mboya - Annual Exam',
          'created_at': '2026-04-14 22:41:17',
        },
    ];
    final tidy = tidyParentAlerts(
      alerts,
      publishedCards: [
        {
          'studentID': 6006,
          'examID': 86,
          'student_name': 'Suleiman Mboya',
          'exam_name': 'Annual Exam',
        },
      ],
    );
    expect(tidy, hasLength(1));
  });

  test('publish time comes from the parent notification', () {
    final cards = stampPublishTimes(
      [
        {
          'studentID': 7202,
          'examID': 25,
          'published_at': '2025-12-08 22:02:06',
        },
      ],
      [
        {
          'studentID': 7202,
          'examID': 25,
          'created_at_raw':
              DateTime(2026, 12, 29, 10, 43).millisecondsSinceEpoch ~/ 1000,
        },
      ],
    );
    expect(
      relativeTime(
        cards.single['published_at'],
        swahili: false,
        now: DateTime(2026, 12, 29, 10, 48),
      ),
      '5 min ago',
    );
  });

  test('server phrases are understood in both languages', () {
    expect(
      parseServerTime('5 minutes ago', now: now),
      now.subtract(const Duration(minutes: 5)),
    );
    expect(
      parseServerTime('tokea masaa 3', now: now),
      now.subtract(const Duration(hours: 3)),
    );
    expect(
      parseServerTime('tokea siku moja', now: now),
      now.subtract(const Duration(days: 1)),
    );
    expect(
      relativeTime('2 months ago', swahili: false, now: now),
      '2 months ago',
    );
    expect(
      relativeTime('tokea wiki 2', swahili: true, now: now),
      'Wiki 2 zilizopita',
    );
  });

  test('notifications without ids or timestamps still set publish time', () {
    final cards = <Map<String, dynamic>>[
      for (var i = 0; i < 60; i++)
        {
          'studentID': i + 1,
          'examID': 25,
          'student_name': 'Child $i',
          'exam_name': 'Annual Exam',
          'term': 'second_term',
          'year': 2026,
          'open': {'student': i + 1, 'exam': 25},
        },
    ];
    final notes = tidyParentAlerts([
      {
        'id': 1,
        'source': 'result',
        'type': 'exam',
        'title': 'Matokeo ya mtihani',
        'message': 'Matokeo ya Annual Exam yamechapishwa kwa Child 42 (Muhula second_term · 2026)',
        'student_name': 'Child 42',
        'created_at': '5 minutes ago',
      },
    ], publishedCards: cards);
    expect(notes.single['open'], {'student': 43, 'exam': 25});
    final stamped = stampPublishTimes(cards, notes);
    expect(stamped.first['studentID'], 43);
    expect(
      relativeTime(stamped.first['published_at'], swahili: false),
      '5 min ago',
    );
    expect(stamped[1]['studentID'], 1);
    expect(stamped.last['studentID'], 60);
  });

  test('report, attendance and upcoming exam alerts are kept', () {
    final notes = tidyParentAlerts([
      {
        'id': 2,
        'source': 'result',
        'type': 'report',
        'screen': 'reports',
        'title': 'Student report',
        'message': 'The term report has been published for Asha',
        'created_at': '1 hour ago',
      },
    ], publishedCards: const []);
    expect(notes, hasLength(1));
    final live = tidyParentAlerts([
      {
        'id': 'live_0',
        'type': 'exam',
        'source': 'exam',
        'screen': 'exams',
        'title': 'Upcoming Exam',
        'message': 'Midterm - Maths',
        'created_at': DateTime.now()
            .add(const Duration(days: 5))
            .toIso8601String(),
      },
      {
        'id': 'live_1',
        'type': 'attendance',
        'source': 'attendance',
        'title': 'Attendance Alert',
        'message': 'Asha was Absent',
        'created_at': DateTime.now()
            .subtract(const Duration(hours: 2))
            .toIso8601String(),
      },
    ], publishedCards: const []);
    expect(mergeHomeAlerts(notes, live).map((a) => a['id']), [
      2,
      'live_1',
      'live_0',
    ]);
  });
}
