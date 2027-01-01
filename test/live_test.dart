import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/live_calendar.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/youtube.dart';
import 'sync_test.dart' show course;

void main() {
  const html =
      '''<td data-date="2026-12-30" id="contribution-day-component-1-0" data-level="1"></td>
  <td data-date="2026-12-31" id="contribution-day-component-2-0" data-level="0"></td>
  <tool-tip for="contribution-day-component-2-0">No contributions on December 31st.</tool-tip>
  <tool-tip for="contribution-day-component-1-0">14 contributions on December 30th.</tool-tip>''';
  final date = DateTime(2027, 1, 1);
  String leet(String user, String days) => jsonEncode({
    'data': {
      'matchedUser': {
        'username': user,
        'current': {'submissionCalendar': '{}'},
        'prior': {'submissionCalendar': days},
      },
    },
  });
  test('Official GitHub count uses tooltip ID, rejects partial calendar', () {
    expect(githubDays(html), {'2026-12-30': 14, '2026-12-31': 0});
    expect(
      () => githubDays(html.split('14 contributions').first),
      throwsA(isA<Problem>()),
    );
    expect(() => githubDays('invalid'), throwsA(isA<Problem>()));
  });
  test(
    'LeetCode verifies username, accepts a real empty year, rejects errors',
    () {
      final handle = profiles['leetcode']!;
      expect(leetcodeDays(leet(handle, '{}')), isEmpty);
      final stamp = DateTime.utc(2026, 12, 31).millisecondsSinceEpoch ~/ 1000;
      expect(leetcodeDays(leet(handle, jsonEncode({'$stamp': 5}))), {
        '2026-12-31': 5,
      });
      expect(
        () => leetcodeDays(leet('someone_else', '{}')),
        throwsA(isA<Problem>()),
      );
      expect(() => leetcodeDays('{"errors":[{}]}'), throwsA(isA<Problem>()));
    },
  );
  test(
    'Only first-party mobile requests. Desktop uses fixed local routes',
    () async {
      for (final kind in profiles.keys) {
        for (final desktop in [true, false]) {
          late http.Request sent;
          final client = MockClient((request) async {
            sent = request;
            return http.Response(
              kind == 'github' ? html : leet(profiles[kind]!, '{}'),
              200,
            );
          });
          await loadPublicCalendar(
            kind,
            clock: date,
            client: client,
            localServer: desktop ? Uri.parse('http://127.0.0.1:2027/') : null,
          );
          expect(sent.headers.containsKey('Authorization'), isFalse);
          expect(sent.headers.containsKey('Cookie'), isFalse);
          if (desktop) {
            expect(
              sent.url.toString(),
              'http://127.0.0.1:2027/_calendar/$kind',
            );
            expect(sent.headers['X-VIRA-Calendar'], '1');
          } else {
            expect(sent.url.scheme, 'https');
            expect(
              sent.url.host,
              kind == 'github' ? 'github.com' : 'leetcode.com',
            );
            if (kind == 'leetcode') {
              expect(jsonDecode(sent.body)['variables'], {
                'username': profiles[kind],
                'year': 2027,
                'previous': 2026,
              });
            }
          }
        }
      }
    },
  );
  test(
    'Last successful public calendar survives failures and stays out of backups',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.importList(course);
      final before = backup(await db.snapshot());
      final first = LiveCalendar('github', date, githubDays(html));
      await first.save(db);
      await expectLater(
        loadPublicCalendar(
          'github',
          client: MockClient((r) async => http.Response('oops', 429)),
        ),
        throwsA(isA<Problem>()),
      );
      expect((await LiveCalendar.read(db, 'github'))!.counts, first.counts);
      expect(await LiveCalendar.read(db, 'leetcode'), isNull);
      expect(backup(await db.snapshot()), before);
    },
  );
}
