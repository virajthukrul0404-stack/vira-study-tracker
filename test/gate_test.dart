import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/catalog.dart';
import 'package:vira_study/gate.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/youtube.dart';

Import sample(String id, String title, int n) => Import(
  id,
  title,
  List.generate(n, (i) => Video('$id$i', 'v$i', 'Lesson $i', '', i + 1)),
);
void main() {
  test('Every primary block has a CS past-question link', () {
    expect(practiceQuestions.length, 17);
    for (final c in gateCourses.where((v) => v.primary)) {
      expect(
        Uri.parse(practiceQuestions[c.step - 1].$2).host,
        'gateoverflow.in',
      );
    }
  });
  test(
    '25 exact titles and 17 primaries, two sequences, three published samples',
    () {
      expect(gateCourses.map((c) => c.rank).toSet(), {
        for (var i = 1; i <= 25; i++) i,
      });
      expect(gateCourses.where((c) => c.primary).map((c) => c.step).toSet(), {
        for (var i = 1; i <= 17; i++) i,
      });
      expect(gateCourses.where((c) => c.rating.isNotEmpty).length, 3);
      for (final c in gateCourses) {
        expect(courseFor(c.title), c);
        expect(courseFor(c.title.replaceAll('–', '-')), c);
      }
      expect(courseFor('Advanced Data Structure exercises'), isNull);
    },
  );
  test(
    'Sort by prerequisite, recommended, completed, remaining and ratio without mutating the snapshot',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.addPlaylist(sample('A', gateCourses[0].title, 10));
      await db.addPlaylist(sample('B', gateCourses[9].title, 3));
      await db.addPlaylist(sample('C', 'Other', 1));
      for (int i = 0; i < 4; i++) {
        await db.tick('A', 'A$i', '2027-01-01');
      }
      await db.tick('B', 'B0', '2027-01-02');
      await db.tick('B', 'B1', '2027-01-02');
      final orig = await db.snapshot(), lists = await db.lists();
      String ids(ShelfOrder s) => sortShelf(lists, s).map((p) => p.id).join();
      expect(ids(ShelfOrder.basic), 'ABC');
      expect(ids(ShelfOrder.recommended), 'BAC');
      expect(ids(ShelfOrder.completed), 'ABC');
      expect(ids(ShelfOrder.fewDone), 'CBA');
      expect(ids(ShelfOrder.ratio), 'BAC');
      expect(ids(ShelfOrder.remaining), 'ABC');
      expect(ids(ShelfOrder.fewLeft), 'BCA');
      expect(ids(ShelfOrder.imported), 'CBA');
      expect(await db.snapshot(), orig);
    },
  );
  test(
    'Same list via watch and playlist URLs cannot overwrite ticks. Explicit refresh and recovery work.',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      final a = playlistId(
        'https://www.youtube.com/watch?v=one&list=PLabc&index=1',
      );
      final b = playlistId('https://youtube.com/playlist?list=PLabc&si=demo');
      await db.addPlaylist(sample(a, 'One', 2));
      await db.tick(a, 'PLabc0', '2027-02-03');
      await expectLater(db.checkNewPlaylist(b), throwsA(isA<Problem>()));
      await expectLater(
        db.addPlaylist(sample(b, 'Two', 4)),
        throwsA(isA<Problem>()),
      );
      expect((await db.lists()).single.title, 'One');
      await db.importList(sample(b, 'Refreshed', 3));
      expect((await db.lists()).single.done, 1);
      await db.remove(a, true);
      await db.addPlaylist(sample(b, 'Back', 3));
      expect((await db.lists()).single.done, 1);
    },
  );
  test(
    'Reversed C playlist resumes at the end and retains YouTube indexes',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.addPlaylist(sample('P', gateCourses[7].title, 39));
      expect(Catalog(await db.snapshot()).resume.single.key, 'P/P38');
      await db.tick('P', 'P38', '2027-01-01');
      expect(Catalog(await db.snapshot()).resume.single.key, 'P/P37');
      expect((await db.rows('P')).first.video.number, 1);
    },
  );
  for (final width in [360.0, 1280.0]) {
    testWidgets('VIRA, sorting and plan open an existing course at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.addPlaylist(sample('B', gateCourses[9].title, 3));
      await db.addPlaylist(sample('A', gateCourses.first.title, 2));
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      expect(find.text('VIRA'), findsOneWidget);
      Future<void> tap(String text) async {
        final f = find.text(text).last;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('Sort');
      await tap('Recommended ranking');
      expect(await db.preference('playlistOrder'), 'recommended');
      expect(
        t.getTopLeft(find.text(gateCourses[9].title)).dy,
        lessThan(t.getTopLeft(find.text(gateCourses.first.title)).dy),
      );
      await tap('GATE CS plan');
      await tap('Recommended ranking');
      await tap('#1  ${gateCourses[9].title}');
      await tap('Open · 0 of 3 completed');
      expect(find.text('0 of 3 lectures'), findsOneWidget);
    });
  }
}
