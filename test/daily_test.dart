import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/youtube.dart';
import 'sync_test.dart' show course;

void main() {
  late Library db;
  setUp(() async {
    db = Library(NativeDatabase.memory());
    await db.addPlaylist(course);
  });
  tearDown(() => db.close());

  test(
    'Newer playlist and lecture notes survive a stale save and undo',
    () async {
      for (final id in [null, 'a']) {
        await db.note('PL1', id, 'first', expected: '');
        await db.note('PL1', id, 'second', expected: 'first');
        await expectLater(
          db.note('PL1', id, '', expected: 'first'),
          throwsA(isA<Problem>()),
        );
        await expectLater(
          db.note('PL1', id, 'stale', expected: ''),
          throwsA(isA<Problem>()),
        );
      }
      expect((await db.lists()).single.notes, 'second');
      expect((await db.rows('PL1')).first.notes, 'second');
    },
  );

  test('Old window cannot redate or undo a newer completion', () async {
    await db.tick('PL1', 'a', '2027-01-02', expected: (null,));
    await expectLater(
      db.tick('PL1', 'a', '2027-01-01', expected: (null,)),
      throwsA(isA<Problem>()),
    );
    await expectLater(
      db.tick('PL1', 'a', null, expected: ('2027-01-01',)),
      throwsA(isA<Problem>()),
    );
    expect((await db.rows('PL1')).first.completed, '2027-01-02');
    await db.tick('PL1', 'a', null, expected: ('2027-01-02',));
    expect((await db.rows('PL1')).first.completed, isNull);
  });

  test(
    'Delayed refresh and stale edits cannot restore a removed playlist',
    () async {
      await db.remove('PL1', true);
      final before = await db.snapshot();
      await expectLater(db.refreshPlaylist(course), throwsA(isA<Problem>()));
      await expectLater(
        db.note('PL1', null, 'oops', expected: ''),
        throwsA(isA<Problem>()),
      );
      await expectLater(
        db.tick('PL1', 'a', '2027-01-02', expected: (null,)),
        throwsA(isA<Problem>()),
      );
      expect(await db.snapshot(), before);
      await db.addPlaylist(course);
      expect((await db.lists()).length, 1);
    },
  );

  testWidgets('Today refreshes after returning from a background change', (
    t,
  ) async {
    await t.pumpWidget(ViraApp(db));
    await t.pumpAndSettle();
    await t.tap(find.text('Today').last);
    await t.pumpAndSettle();
    expect(find.text('Basics'), findsWidgets);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await db.remove('PL1', true);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Basics'), findsNothing);
  });
}
