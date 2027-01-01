import 'dart:convert';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/catalog.dart';
import 'package:vira_study/coding.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/sync.dart';
import 'package:vira_study/youtube.dart';
import 'sync_test.dart' show MemoryDrive, unexpected, course;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  const day = '2026-12-31';
  final now = DateTime(2027, 1, 2);
  final github = dailyKey('github', day), leet = dailyKey('leetcode', day);
  test('CSV, LeetCode UTC timestamps, duplicate, future and invalid input', () {
    expect(parseDays('date,count\n$day,2\n2027-01-01 3', 'github', now), {
      day: 2,
      '2027-01-01': 3,
    });
    final stamp = DateTime.utc(2026, 12, 31).millisecondsSinceEpoch ~/ 1000;
    expect(
      parseDays(
        jsonEncode({
          'submissionCalendar': jsonEncode({'$stamp': 6}),
        }),
        'leetcode',
        now,
      ),
      {day: 6},
    );
    for (final text in [
      '$day,2\n$day,4',
      '2027-02-29,1',
      '2027-01-03,2',
      '$day,-1',
      'hello',
      '{}',
    ]) {
      expect(() => parseDays(text, 'github', now), throwsA(isA<Problem>()));
    }
  });
  test(
    'GitHub calendar request keeps credentials out of saved records and rejects partial replies',
    () async {
      final fixture = {
        'data': {
          'viewer': {
            'login': 'example-user',
            'contributionsCollection': {
              'contributionCalendar': {
                'weeks': [
                  {
                    'contributionDays': [
                      {'date': day, 'contributionCount': 9},
                    ],
                  },
                ],
              },
            },
          },
        },
      };
      final client = MockClient((r) async {
        expect(r.url.toString(), 'https://api.github.com/graphql');
        expect(r.headers['Authorization'], 'Bearer sample');
        expect(r.body, isNot(contains('sample')));
        return http.Response(jsonEncode(fixture), 200);
      });
      final result = await githubCalendar('sample', now, client: client);
      expect(result.$1, 'example-user');
      expect(result.$2, {day: 9});
      final raw = backup({github: dailyRecord('github', day, result.$2[day]!)});
      expect(raw, isNot(contains('sample')));
      expect(raw, isNot(contains('example-user')));
      await expectLater(
        githubCalendar(
          'sample',
          now,
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                ...fixture,
                'errors': [{}],
              }),
              200,
            ),
          ),
        ),
        throwsA(isA<Problem>()),
      );
    },
  );
  test(
    'LeetCode counts fall back to solved links only and never double count',
    () {
      final row = {
        ...blankRecord('problem'),
        'title': 'Test',
        'topic': 'Arrays',
        'link': 'https://leetcode.com/problems/two-sum/',
        'completed': day,
      };
      final records = {
        '~tproblem@${revisionId()}': row,
        '~tproblem@${revisionId()}': {...row, 'deleted': '1'},
        '~tproblem@${revisionId()}': {
          ...row,
          'link': 'https://leetcode.com.example.org/problems/other/',
        },
        '~tproblem@${revisionId()}': {...row, 'completed': ''},
        github: dailyRecord('github', day, 3),
      };
      expect(CodingDays(Catalog(records), 'leetcode').counts, {day: 1});
      for (final n in [0, 4]) {
        records[leet] = dailyRecord('leetcode', day, n);
        final c = Catalog(records);
        expect(CodingDays(c, 'leetcode').counts, {day: n});
        expect(CodingDays(c, 'github').counts, {day: 3});
        expect(c.activity[day], 2);
      }
    },
  );
  test(
    'Two devices merge daily counts, resolve conflicts, restore and roll back stale writes',
    () async {
      final a = Library(NativeDatabase.memory()),
          b = Library(NativeDatabase.memory()),
          drive = MemoryDrive();
      addTearDown(a.close);
      addTearDown(b.close);
      final left = SyncEngine(a, drive), right = SyncEngine(b, drive);
      await a.importList(course);
      await a.tick('PL1', 'a', day);
      final previous = await a.snapshot();
      final initial = {github: dailyRecord('github', day, 2)};
      await writeDays(a, {}, initial);
      await left.run(unexpected);
      await right.run(unexpected);
      await writeDays(a, initial, {github: dailyRecord('github', day, 5)});
      await writeDays(b, initial, {
        github: dailyRecord('github', day, 4),
        leet: dailyRecord('leetcode', day, 3),
      });
      await left.run(unexpected);
      int conflicts = 0;
      await right.run((c) async {
        expect(c.field, 'count');
        conflicts++;
        return '5';
      });
      await left.run(unexpected);
      expect(conflicts, 1);
      final rows = await a.snapshot();
      expect(rows, await b.snapshot());
      expect(rows[github]!['count'], '5');
      expect(rows[leet]!['count'], '3');
      expect(rows['PL1/a'], previous['PL1/a']);
      expect(fromBackup(backup(rows)), rows);
      expect(jsonDecode(backup(rows))['version'], 5);
      await a.restore(rows, previous, preserveCoding: true);
      expect(await a.snapshot(), rows);
      await expectLater(
        writeDays(
          a,
          {...rows, ...initial},
          {
            leet: dailyRecord('leetcode', day, 1),
            github: dailyRecord('github', day, 9),
          },
        ),
        throwsA(isA<Problem>()),
      );
      expect(await a.snapshot(), rows);
    },
  );
  for (final w in [360.0, 1280.0]) {
    testWidgets('Log, undo and import both graph types at $w', (t) async {
      t.view.physicalSize = Size(w, 793);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      Future<void> pick(String name) async {
        final f = find.text(name).last;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: name);
      }

      await pick('Progress');
      await pick('GitHub');
      if (find.text('My entries').evaluate().isNotEmpty) {
        await pick('My entries');
      }
      final grid = find.byKey(const ValueKey('calendar-cells'));
      await t.ensureVisible(grid);
      await t.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == const Color(0xff39d353),
        ),
        findsOneWidget,
      );
      final bounds = t.getRect(grid), step = bounds.height / 7;
      await t.tapAt(
        Offset(
          bounds.right - step / 2,
          bounds.top + step * (DateTime.now().weekday - .5),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('GitHub · ${localDay(DateTime.now())}'), findsOneWidget);
      await pick('Cancel');
      await pick('Log today');
      await t.enterText(find.byType(TextField), '7');
      await pick('Save');
      expect(find.textContaining('7 contributions'), findsOneWidget);
      await pick('Undo');
      expect(find.textContaining('0 contributions'), findsOneWidget);
      await pick('LeetCode');
      if (find.text('My entries').evaluate().isNotEmpty) {
        await pick('My entries');
      }
      await pick('Paste counts');
      await t.enterText(
        find.byType(TextField),
        '${localDay(DateTime.now())},5',
      );
      await pick('Review');
      await pick('Import');
      expect(find.textContaining('5 submissions'), findsOneWidget);
      await pick('GitHub');
      if (find.text('My entries').evaluate().isNotEmpty) {
        await pick('My entries');
      }
      expect(find.textContaining('0 contributions'), findsOneWidget);
      await pick('Overview');
      expect(find.textContaining('0 completed'), findsWidgets);
    });
  }
}
