import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/youtube.dart';
import 'package:vira_study/main.dart';
import 'package:material_ui/material_ui.dart';

http.Response response(Map data) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
Map<String, dynamic> item(int n) => {
  'id': 'entry$n',
  'snippet': {
    'position': n,
    'title': 'Lecture $n · परिचय',
    'resourceId': {'videoId': 'same-video'},
    'thumbnails': {
      'default': {'url': 'https://i.ytimg.com/$n'},
    },
  },
};
const demo = Import('PL1', 'A course', [
  Video('a', 'same', 'One', '', 1),
  Video('b', 'same', 'Two', '', 2),
]);

void main() {
  test(
    'parse playlist, mobile, short and watch links and reject foreign sites',
    () {
      for (final v in [
        'www.youtube.com/playlist?list=PL_v-1',
        'https://m.youtube.com/watch?v=k&list=PL_v-1&t=3',
        'https://youtu.be/123?list=PL_v-1',
      ]) {
        expect(playlistId(v), 'PL_v-1');
      }
      for (final v in [
        'youtube.com.evil.test/?list=PL',
        'youtube.com/watch?v=1',
        'https://example.net/?list=abc',
        'youtube.com/?list=%2F',
      ]) {
        expect(() => playlistId(v), throwsA(isA<Problem>()));
      }
    },
  );

  test(
    '40 pages, 2,000 unique entries, repeated videos, local database and refresh',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      int calls = 0;
      final api = Youtube(
        MockClient((req) async {
          expect(req.url.queryParameters.containsKey('key'), false);
          expect(req.headers['X-Goog-Api-Key'], isNotEmpty);
          if (req.url.path.endsWith('/playlists')) {
            return response({
              'items': [
                {
                  'snippet': {'title': '数学'},
                },
              ],
            });
          }
          final q = req.url.queryParameters;
          expect(q['maxResults'], '50');
          expect(q['pageToken'], calls == 0 ? null : '$calls');
          final page = calls++;
          return response({
            'items': List.generate(50, (i) => item(page * 50 + i)),
            if (calls < 40) 'nextPageToken': '$calls',
          });
        }),
        DateTime.now().toString(),
      );
      final events = <int>[];
      final data = await api.fetch('PL', events.add);
      expect(data.title, '数学');
      expect(events, List.generate(40, (i) => (i + 1) * 50));
      expect(data.videos.last.number, 2000);
      expect(data.videos.last.image, endsWith('1999'));
      final timer = Stopwatch()..start();
      await db.importList(data);
      await db.tick('PL', 'entry1999', '2027-01-01');
      await db.importList(data);
      expect((await db.lists()).single.done, 1);
      expect((await db.rows('PL')).last.completed, '2027-01-01');
      // ignore: avoid_print
      print(
        '2000 rows, import + tick + refresh + read: ${timer.elapsedMilliseconds} ms',
      );
    },
  );

  test(
    'repeated token and quota errors do not return a partial import',
    () async {
      for (final quota in [true, false]) {
        var n = 0;
        final api = Youtube(
          MockClient((req) async {
            if (n++ == 0) {
              return response({
                'items': [
                  {
                    'snippet': {'title': 'Course'},
                  },
                ],
              });
            }
            if (n > 2 && quota) return http.Response('quotaExceeded', 403);
            return response({
              'nextPageToken': 'repeat',
              'items': [item(n)],
            });
          }),
          DateTime.now().toString(),
        );
        await expectLater(
          api.fetch('id', (_) {}),
          throwsA(
            isA<Problem>().having(
              (e) => e.message,
              'error',
              contains(quota ? 'limit' : 'repeated'),
            ),
          ),
        );
        expect(n, 3);
      }
    },
  );
  test('progress uses integer math, including 0, fractional and complete', () {
    expect(percent(0, 0), '0%');
    expect(percent(29, 100), '29%');
    expect(percent(1, 2000), '0.05%');
    expect(percent(1999, 2000), '99.95%');
    expect(percent(3, 3), '100%');
    expect(localDay(DateTime(2027, 12, 31, 23, 59)), '2027-12-31');
  });

  test(
    'reordering, archiving, restoration, locking, notes and undo survive reopen',
    () async {
      final temp = Directory.systemTemp.createTempSync('m27-test');
      final file = File('${temp.path}/db.sqlite');
      var db = Library(NativeDatabase(file));
      addTearDown(() async {
        await db.close();
        temp.deleteSync(recursive: true);
      });
      await db.importList(demo);
      await db.note('PL1', null, 'Course note');
      await db.note('PL1', 'b', 'Review');
      await db.tick('PL1', 'b', '2027-04-20');
      await db.importList(
        const Import('PL1', 'New name', [Video('b', 'same', 'Renamed', '', 1)]),
      );
      expect((await db.rows('PL1')).first.completed, '2027-04-20');
      expect((await db.lists()).single.done, 1);
      await db.importList(const Import('PL1', 'New name', []));
      expect((await db.lists()).single.done, 0);
      expect((await db.rows('PL1')).every((l) => l.archived), true);
      await db.importList(demo);
      await db.lock('PL1', true);
      for (final action in <Future<void> Function()>[
        () => db.tick('PL1', 'a', '2027-01-02'),
        () => db.importList(demo),
        () => db.note('PL1', 'b', ''),
        () => db.remove('PL1', true),
      ]) {
        await expectLater(action(), throwsA(isA<Problem>()));
      }
      await db.lock('PL1', false);
      await db.remove('PL1', true);
      expect(await db.lists(), isEmpty);
      await db.remove('PL1', false);
      await db.theme(true);
      await db.close();
      db = Library(NativeDatabase(file));
      expect(await db.light(), true);
      expect((await db.lists()).single.notes, 'Course note');
      final rows = await db.rows('PL1');
      expect(rows.first.completed, isNull);
      expect(rows.last.notes, 'Review');
      expect(rows.last.completed, '2027-04-20');
      await db.tick('PL1', 'b', null);
      expect((await db.lists()).single.done, 0);
    },
  );

  for (final width in [360.0, 1280.0]) {
    testWidgets('navigation, dated tick and undo at width $width', (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.importList(demo);
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      expect(find.text('A course'), findsOneWidget);
      await t.tap(find.text('A course'));
      await t.pumpAndSettle();
      expect(find.text('0 of 2 lectures'), findsOneWidget);
      expect(
        t.getSize(find.byTooltip('Mark complete').first).width,
        greaterThanOrEqualTo(48),
      );
      await t.tap(find.byTooltip('Mark complete').first);
      await t.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);
      expect(find.textContaining('Lecture 1  ·'), findsOneWidget);
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      await t.tap(find.byTooltip('Lock playlist'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Playlist locked'), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
  }
}
