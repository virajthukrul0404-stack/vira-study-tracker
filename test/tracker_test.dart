import 'dart:convert';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/catalog.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/sync.dart';
import 'package:vira_study/youtube.dart';
import 'sync_test.dart' show MemoryDrive, unexpected, course;
import 'study_test.dart' show book;
import 'package:vira_study/outline.dart';

const day = '2027-01-01';
Rows fixture() {
  final items = <Values>[
    {
      ...blankRecord('problem'),
      'title': 'Two sum',
      'link': 'https://example.com/p',
      'topic': 'Arrays',
      'notes': 'Hash map',
      'again': '1',
      'completed': day,
    },
    {
      ...blankRecord('class'),
      'title': 'OS',
      'start': '09:00',
      'end': '10:00',
      'room': 'A102',
    },
    {
      ...blankRecord('assignment'),
      'title': 'Lab report',
      'subject': 'Chemistry',
      'date': day,
    },
    {...blankRecord('exam'), 'title': 'Networks', 'date': '2027-05-01'},
    {
      ...blankRecord('mark'),
      'title': 'Test one',
      'earned': '23.5',
      'maximum': '25',
    },
    {
      ...blankRecord('goal'),
      'title': 'Read chapters',
      'date': '2027-04-02',
      'progress': '60',
    },
    {...blankRecord('workout'), 'title': 'Workout · $day', 'date': day},
  ];
  return {
    for (final v in items)
      '~t${v['kind']}@${v["kind"] == "workout" ? day : revisionId()}': v,
  };
}

void main() {
  // Each simulated device uses its own in-memory database.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  testWidgets(
    'Add, edit and remove a problem, undo and log a grade on a narrow phone',
    (t) async {
      t.view.physicalSize = const Size(360, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Future<void> pick(String s) => tap(find.text(s).last);
      Future<void> enter(int i, String s) =>
          t.enterText(find.byType(TextFormField).at(i), s);
      await pick('DSA');
      await pick('Add problem');
      await enter(0, 'Search tree');
      await enter(1, 'https://example.org/task');
      await enter(2, 'Trees');
      await enter(3, 'Recursive');
      await pick('Solve again');
      await pick('Save');
      final problem = Catalog(await db.snapshot()).of('problem').single;
      expect((await db.snapshot())[problem]!['again'], '1');
      await pick('Search tree');
      await enter(0, 'Tree walk');
      await pick('Save');
      await pick('Tree walk');
      await tap(find.byTooltip('Remove'));
      await pick('Remove');
      expect(Catalog(await db.snapshot()).of('problem'), isEmpty);
      await pick('Undo');
      expect(find.text('Tree walk'), findsOneWidget);
      await pick('College');
      await pick('Marks');
      await pick('Add mark');
      await enter(0, 'Networking');
      await enter(2, '75');
      await pick('Save');
      expect(find.textContaining('75.0%'), findsOneWidget);
      await pick('Assignments');
      await pick('Add assignment');
      await enter(0, 'Essay');
      await pick('Select');
      await pick('OK');
      await pick('Save');
      expect(find.text('Essay'), findsOneWidget);
      await pick('Timetable');
      await pick('Add class');
      await enter(0, 'Algebra');
      await tap(find.text('Select').first);
      await pick('OK');
      await pick('Select');
      await pick('OK');
      await pick('Save');
      expect(find.text('Algebra'), findsOneWidget);
      await pick('Progress');
      await pick('Add goal');
      await enter(0, 'Reading');
      await pick('Select');
      await pick('OK');
      await enter(1, '45');
      await pick('Save');
      expect(find.text('Reading'), findsOneWidget);
      await pick('Today');
      if (DateTime.now().year == 2027) {
        await tap(find.byTooltip('Complete workout'));
        expect(
          Catalog(await db.snapshot()).dates,
          contains(localDay(DateTime.now())),
        );
        await tap(find.byTooltip('Undo workout'));
        expect(Catalog(await db.snapshot()).dates, isEmpty);
      }
    },
  );
  test(
    'Workout year, past correction, streak across months, pending today and missed days',
    () {
      final set = {
        '2026-12-31',
        '2027-01-30',
        '2027-01-31',
        '2027-02-01',
        '2027-04-01',
      };
      final w = Workouts(set, DateTime(2027, 2, 2, 20));
      expect([w.total, w.current, w.best], [3, 3, 3]);
      expect(Workouts(set, DateTime(2027, 2, 3)).current, 0);
      set.remove('2027-01-31');
      expect(Workouts(set, DateTime(2027, 2, 2)).best, 1);
      expect(Workouts(set, DateTime(2026, 12, 30)).total, 0);
      final year = Workouts({
        for (int n = 1; n <= 365; n++) localDay(DateTime.utc(2027, 1, n)),
      }, DateTime(2027, 12, 31));
      expect(year.current, 365);
    },
  );
  test(
    'Calendar countdown ignores hours, overdue dates and timed assignments',
    () {
      final now = DateTime(2027, 1, 31, 23, 59);
      expect(dueText('2027-02-01', now), 'Tomorrow');
      expect(daysTo('2027-01-29', now), -2);
      expect(dueText('2027-01-31', now), 'Today');
      expect(dueText('2027-02-25', now), 'In 25 days');
    },
  );
  test(
    'Search includes notes and page numbers. Resume skips completed and removed items',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.importList(course);
      await db.tick('PL1', 'a', day);
      await db.note('PL1', 'a', 'Pointers');
      await db.saveOutline(null, book());
      final index = Catalog({...await db.snapshot(), ...fixture()});
      expect(index.resume.first.key, 'PL1/b');
      expect(index.search('hash ARRAYS').single.title, 'Two sum');
      expect(index.search('3–4 roots').single.title, '01.01 Roots');
      expect(index.search('pointers').single.key, 'PL1/a');
      expect(index.search('A102').single.title, 'OS');
      expect(index.studyDone, 1);
      expect(index.studyTotal, 4);
      expect(index.week(DateTime(2027, 1, 7)), [2, 0, 0, 0, 0, 0, 0]);
      await db.remove('PL1', true);
      expect(Catalog(await db.snapshot()).search('pointers'), isEmpty);
    },
  );
  test(
    'All new record types sync, merge and restore without losing legacy records',
    () async {
      final a = Library(NativeDatabase.memory()),
          b = Library(NativeDatabase.memory());
      addTearDown(a.close);
      addTearDown(b.close);
      final drive = MemoryDrive(),
          left = SyncEngine(a, drive),
          right = SyncEngine(b, drive);
      await a.importList(course);
      await left.run(unexpected);
      final old = backup(
        await a.snapshot(),
      ).replaceFirst('"version":4', '"version":3');
      final inputs = fixture();
      for (final e in inputs.entries) {
        await a.changeRecord(e.key, null, e.value);
      }
      await left.run(unexpected);
      await right.run(unexpected);
      expect(await b.snapshot(), await a.snapshot());
      final k = inputs.keys.first, r = inputs[k]!;
      await a.changeRecord(k, r, {...r, 'again': '0'});
      await b.changeRecord(k, r, {...r, 'notes': 'Sorted'});
      await left.run(unexpected);
      await right.run(unexpected);
      await left.run(unexpected);
      expect((await a.snapshot())[k], {...r, 'again': '0', 'notes': 'Sorted'});
      final before = await a.snapshot();
      await a.restore(before, fromBackup(old), preserveRecords: true);
      expect(await a.snapshot(), before);
      final raw = backup(before);
      expect(jsonDecode(raw)['version'], 4);
      expect(fromBackup(raw), before);
      await a.changeRecord(k, before[k], {...before[k]!, 'deleted': '1'});
      await b.changeRecord(k, before[k], {...before[k]!, 'notes': 'New edit'});
      await left.run(unexpected);
      int conflicts = 0;
      await right.run((c) async {
        expect(c.field, 'deleted');
        conflicts++;
        return '0';
      });
      expect(conflicts, 1);
      expect((await b.snapshot())[k]!['notes'], 'New edit');
      await expectLater(
        b.changeRecord(k, before[k], r),
        throwsA(isA<Problem>()),
      );
    },
  );
  test(
    'Malformed records, impossible marks, invalid time, unsafe links and invalid dates rejected',
    () {
      final inputs = fixture();
      validate(inputs);
      for (final delta in [
        {
          'problem': {'link': 'javascript:alert(1)'},
        },
        {
          'goal': {'progress': '101'},
        },
        {
          'class': {'end': '07:00'},
        },
        {
          'mark': {'earned': 'NaN'},
        },
        {
          'exam': {'date': '2027-02-29'},
        },
        {
          'workout': {'date': '2027-01-02'},
        },
      ]) {
        final k = inputs.keys.firstWhere(
          (k) => k.startsWith('~t${delta.keys.first}@'),
        );
        expect(
          () => backup({
            ...inputs,
            k: {...inputs[k]!, ...delta.values.first},
          }),
          throwsA(isA<Problem>()),
        );
      }
    },
  );
  test('2,000 problems indexed and filtered', () {
    final row = fixture().values.first;
    final rows = {
      for (int i = 0; i < 2000; i++)
        '~tproblem@${i.toString().padLeft(32, '0')}': {
          ...row,
          'title': 'Sequence $i',
        },
    };
    final c = Catalog(fromBackup(backup(rows)));
    expect(c.of('problem').length, 2000);
    expect(c.search('Sequence 1901').single.title, 'Sequence 1901');
  });
  for (final w in [360.0, 1280.0]) {
    testWidgets(
      'Tracker navigation, global search, DSA, College, Today and Progress at $w',
      (t) async {
        t.view.physicalSize = Size(w, 820);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final db = Library(NativeDatabase.memory());
        addTearDown(db.close);
        await db.importList(course);
        await db.restore(await db.snapshot(), {
          ...await db.snapshot(),
          ...fixture(),
        });
        await t.pumpWidget(ViraApp(db));
        await t.pumpAndSettle();
        Future<void> tap(Finder f) async {
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
        }

        Future<void> pick(String s) => tap(find.text(s).last);
        await pick('DSA');
        expect(find.text('Two sum'), findsOneWidget);
        await pick('Solve again');
        await pick('Two sum');
        expect(find.text('Hash map'), findsOneWidget);
        await pick('Cancel');
        await pick('College');
        expect(find.text('OS'), findsOneWidget);
        await pick('Assignments');
        await tap(find.byTooltip('Mark complete'));
        expect(Catalog(await db.snapshot()).deadlines.length, 2);
        await pick('Exams');
        expect(find.text('Networks'), findsOneWidget);
        await pick('Marks');
        expect(find.textContaining('94.0%'), findsOneWidget);
        await pick('Today');
        expect(find.text('Basics'), findsOneWidget);
        await pick('Basics');
        expect(find.text('Show full list'), findsOneWidget);
        await pick('Progress');
        expect(find.text('Read chapters'), findsOneWidget);
        await t.scrollUntilVisible(
          find.text('Jan'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await t.pumpAndSettle();
        await pick('Jan');
        expect(find.text('January 2027'), findsOneWidget);
        await pick('Close');
        await tap(
          w < 860 ? find.byTooltip('Search everything') : find.text('Search'),
        );
        await t.enterText(find.byType(TextField), 'Hash map');
        await t.pumpAndSettle();
        expect(find.text('Two sum'), findsOneWidget);
        await t.enterText(find.byType(TextField), 'Trees');
        await t.pumpAndSettle();
        await pick('Trees');
        expect(find.text('Show full list'), findsOneWidget);
      },
    );
  }
}
