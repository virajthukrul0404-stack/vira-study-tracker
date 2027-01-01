import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/youtube.dart';

void main() {
  test(
    'A failed refresh rolls back all metadata, archives and edits',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.importList(
        const Import('PL', 'Original', [
          Video('a', 'v', 'Original lecture', '', 1),
        ]),
      );
      await db.note('PL', 'a', 'Keep this');
      await db.tick('PL', 'a', '2027-03-11');
      await db.customStatement(
        """CREATE TRIGGER simulate_full BEFORE INSERT ON lectures
  WHEN new.item='b' BEGIN SELECT RAISE(ABORT, 'simulated write failure'); END""",
      );
      await expectLater(
        db.importList(
          const Import('PL', 'Changed', [
            Video('a', 'v', 'Renamed', '', 1),
            Video('b', 'w', 'Extra', '', 2),
          ]),
        ),
        throwsA(anything),
      );
      final p = (await db.lists()).single;
      final l = (await db.rows('PL')).single;
      expect(
        [
          p.title,
          p.done,
          p.total,
          l.video.title,
          l.notes,
          l.completed,
          l.archived,
        ],
        [
          'Original',
          1,
          1,
          'Original lecture',
          'Keep this',
          '2027-03-11',
          false,
        ],
      );
    },
  );
  test(
    'Rapid edits to different lectures survive refresh with reverse order',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      List<Video> videos(bool flip) => List.generate(
        2000,
        (i) =>
            Video('item$i', 'video$i', 'Title $i', '', flip ? 2000 - i : i + 1),
      );
      await db.importList(Import('PL', 'Course', videos(false)));
      await Future.wait([
        for (int i = 0; i < 100; i++) db.tick('PL', 'item$i', '2027-04-02'),
        db.importList(Import('PL', 'Course', videos(true))),
      ]);
      final rows = await db.rows('PL');
      expect(rows.length, 2000);
      expect(rows.last.video.itemId, 'item0');
      expect(rows.skip(1900).every((v) => v.completed == '2027-04-02'), true);
      expect((await db.lists()).single.done, 100);
    },
  );
}
