import 'package:flutter_test/flutter_test.dart';
import 'package:shule_xpert/core/api/api_exception.dart';
import 'package:shule_xpert/features/auth/data/login_problem.dart';
import 'package:shule_xpert/features/parent/data/parent_alerts.dart';

void main() {
  LoginProblem from(int code, String message) =>
      LoginProblem.from(ApiException(message, statusCode: code));

  group('login problems', () {
    test('accounts that may not use the app are explained', () {
      expect(from(400, 'Invalid user type.').kind, LoginProblemKind.noAccess);
      expect(
        from(403, 'This staff account is not active.').kind,
        LoginProblemKind.inactive,
      );
      expect(from(404, 'x').kind, LoginProblemKind.notLinked);
      expect(from(400, 'Invalid user type.').isAccessDenied, isTrue);
      expect(LoginProblem.noAccess('admin').message, contains('website'));
    });

    test('suspension keeps the school reason', () {
      final p = from(403, 'Huduma imesitishwa sababu: Unpaid invoice');
      expect(p.kind, LoginProblemKind.suspended);
      expect(p.message, contains('Unpaid invoice'));
      expect(
        from(403, 'Huduma imesitishwa sababu: No reason provided.').message,
        isNot(contains('Reason')),
      );
    });

    test('wrong password, too many tries and no network stay short', () {
      final wrong = from(401, 'Incorrect username or password!');
      expect(wrong.kind, LoginProblemKind.wrongDetails);
      expect(wrong.isAccessDenied, isFalse);
      expect(
        from(429, 'Too many login attempts. Try again in 42 seconds.').message,
        contains('42'),
      );
      final offline = LoginProblem.from(
        const ApiException('Can’t connect right now.'),
      );
      expect(offline.isAccessDenied, isFalse);
      expect(offline.message, contains('connect'));
    });
  });

  group('school updates card', () {
    final now = DateTime(2026, 12, 30, 12);
    final note = {
      'id': 5,
      'source': 'note',
      'title': 'New note',
      'created_at': '2026-12-30 08:00:00',
    };
    final news = {
      'announcementID': 9,
      'title': 'School opens Monday',
      'message': 'See you',
      'posted_at': '2026-12-30 10:00:00',
      'is_new': true,
    };

    List<Map<String, dynamic>> run({
      List<Map<String, dynamic>> unread = const [],
      List<Map<String, dynamic>> announcements = const [],
      Set<String> hidden = const {},
    }) => schoolUpdates(
      unreadNotifications: unread,
      announcements: announcements,
      hidden: hidden,
      now: now,
    );

    test('nothing new means no card', () {
      expect(run(), isEmpty);
      expect(
        run(
          announcements: [
            {...news, 'is_new': false},
          ],
        ),
        isEmpty,
      );
    });

    test('announcements and notifications are mixed, newest first', () {
      final updates = run(unread: [note], announcements: [news]);
      expect(updates.map((u) => u['title']), [
        'School opens Monday',
        'New note',
      ]);
    });

    test('a hidden update stays away but a newer one shows', () {
      final hidden = {updateKey(note)};
      expect(run(unread: [note], hidden: hidden), isEmpty);
      expect(
        run(unread: [note], announcements: [news], hidden: hidden),
        hasLength(1),
      );
    });

    test('old unread items are not shown as new', () {
      expect(
        run(
          unread: [
            {...note, 'created_at': '2026-04-14 22:41:17'},
          ],
        ),
        isEmpty,
      );
    });
  });
}
