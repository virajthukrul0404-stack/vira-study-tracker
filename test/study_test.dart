import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/outline.dart';
import 'package:vira_study/shelf.dart';
import 'package:vira_study/extract.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/sync.dart';
import 'package:vira_study/style.dart';
import 'package:vira_study/youtube.dart';

const pages = [
  [
    Line(1, '01.', 'Trees', 'vii', false),
    Line(2, '01.01', 'Roots', '3–4', false),
  ],
  [Line(3, '(i)', 'Nodes', '5', false), Line(2, '01.02', 'Branches', '', true)],
];
Outline book() => appendPages(Outline.create(true, 'Algorithms'), pages);
Map<String, dynamic> fields(
  int line,
  String number,
  String title,
  String page,
) => {
  'level': 1,
  'line': line,
  'number': number,
  'title': title,
  'page': page,
  'unclear': false,
};
void main() {
  test(
    'Upgrade keeps existing playlists, preferences, ticks and notes',
    () async {
      final temp = Directory.systemTemp.createTempSync('m27-migrate-');
      final file = File('${temp.path}/old.sqlite');
      final old = Library(NativeDatabase(file));
      await old.importList(
        const Import('PL', 'Existing', [Video('a', 'b', 'Intro', '', 1)]),
      );
      await old.tick('PL', 'a', '2027-02-02');
      await old.note('PL', 'a', 'Original');
      await old.theme(true);
      await old.customStatement('DROP TABLE outlines');
      await old.customStatement('PRAGMA user_version = 1');
      await old.close();
      final db = Library(NativeDatabase(file));
      addTearDown(() async {
        await db.close();
        temp.deleteSync(recursive: true);
      });
      expect(await db.light(), true);
      expect((await db.lists()).single.done, 1);
      expect((await db.rows('PL')).single.notes, 'Original');
      await db.saveOutline(null, book());
      expect((await db.outlines(true)).single.visible.length, 4);
    },
  );
  testWidgets(
    'Draft is gated by review and remains open after a failed database write',
    (t) async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      final base = Outline.create(true, 'Review sample');
      await db.saveOutline(null, base);
      await db.customStatement(
        """CREATE TRIGGER failDraft BEFORE INSERT ON outlines BEGIN SELECT RAISE(ABORT,'error');END""",
      );
      await t.pumpWidget(
        MaterialApp(
          theme: appearance(false),
          home: Reader(
            db,
            appendPages(base, pages),
            photos: const [],
            baseline: base,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );
      await t.tap(find.text('I checked the entries'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('Review sample'), findsOneWidget);
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect((await db.outlines(true)).single.visible, isEmpty);
    },
  );
  test(
    'Concurrent unrelated notes are preserved while ticking another row',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      final b = book();
      await db.saveOutline(null, b);
      await db.saveOutline(
        b,
        b.change(b.leaves.last, {'notes': 'Other editor'}),
      );
      await db.saveOutline(
        b,
        b.change(b.leaves.first, {'completed': '2027-02-11'}),
      );
      final result = (await db.outlines(true)).single;
      expect(result.done, 1);
      expect(result.rows[b.leaves.last]!['notes'], 'Other editor');
      await expectLater(
        db.saveOutline(b, b.change(b.leaves.last, {'notes': 'Overwrite'})),
        throwsA(isA<Problem>()),
      );
    },
  );
  test(
    'Two page hierarchy keeps numbers, ranges and printed Roman numerals',
    () {
      final b = book();
      expect(b.visible.map(b.depth), [1, 2, 3, 2]);
      expect(b.leaves.length, 2);
      expect(b.label(b.visible[1]), '01.01 Roots');
      expect(b.rows[b.visible[0]]!['page'], 'vii');
      expect(b.rows[b.visible[1]]!['page'], '3–4');
      expect(b.rows[b.visible[2]]!['source'], '2');
      expect(b.flagged, 1);
      final done = b.change(b.leaves.first, {'completed': '2027-01-02'});
      expect(percent(done.done, done.leaves.length), '50%');
      expect(done.undoTo(b).done, 0);
    },
  );
  test('No parent is invented and uncertain rows are kept for correction', () {
    final d = appendPages(Outline.create(true, 'Book'), [
      [const Line(3, 'IV', 'Unplaced', '9', false)],
    ]);
    expect(d.visible.length, 1);
    expect(d.flagged, 1);
    expect(d.label(d.visible.single), 'IV Unplaced');
  });
  test(
    'Missing, ambiguous, changed and extra suggestions cannot introduce entries',
    () {
      final input = [
        for (final s in [
          '01. Trees .... vii',
          'A. Roots 7',
          '[?] 10',
          'Example 44',
        ])
          {'text': s, 'unclear': false},
      ];
      final result = reconcile(input, [
        fields(1, '01.', 'Trees', 'vii'),
        fields(2, 'A.', 'Roots', '88'),
        fields(4, '', 'Example', '44'),
        fields(4, '', 'Example', '44'),
        fields(99, '', 'Fabricated', '777'),
      ]);
      expect(result.length, 4);
      expect(result.first.number, '01.');
      expect(result.first.page, 'vii');
      expect(result.skip(1).every((v) => v.unclear), true);
      expect(result[1].title, 'A. Roots 7');
      expect(result[1].page, '');
      expect(result[2].title, '[?] 10');
      expect(result[3].title, 'Example 44');
    },
  );
  test(
    'Image is sent only during transcription, structure call uses text and header key',
    () async {
      int calls = 0;
      final key = revisionId();
      final api = Gemini(
        MockClient((req) async {
          expect(req.url.host, 'generativelanguage.googleapis.com');
          expect(req.headers['x-goog-api-key'], key);
          expect(req.url.toString().contains(key), false);
          final body = utf8.decode(req.bodyBytes);
          expect(body.contains('inlineData'), calls == 0);
          expect(body.contains(key), false);
          final data = calls++ == 0
              ? [
                  {'text': '01 Trees 9', 'unclear': false},
                ]
              : [fields(1, '01', 'Trees', '9')];
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'finishReason': 'STOP',
                  'content': {
                    'parts': [
                      {'text': jsonEncode(data)},
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
        key,
      );
      final result = await api.extract(
        ScanPage(Uint8List.fromList([255, 216, ...List.filled(16, 0)])),
      );
      expect(result.single.title, 'Trees');
      expect(calls, 2);
    },
  );
  test(
    'Invalid image or truncated result stops extraction without a partial draft',
    () async {
      expect(() => ScanPage(Uint8List(100)), throwsA(isA<Problem>()));
      final api = Gemini(
        MockClient(
          (req) async => http.Response(
            '{"candidates":[{"finishReason":"MAX_TOKENS"}]}',
            200,
          ),
        ),
        revisionId(),
      );
      await expectLater(
        api.extract(
          ScanPage(Uint8List.fromList([255, 216, ...List.filled(16, 0)])),
        ),
        throwsA(isA<Problem>()),
      );
    },
  );
  test(
    'Syllabus depth, stable reorder, lock and notes survive Drift writes',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      var s = Outline.create(false, 'Networks');
      s = s.add(s.id, 'Routing', number: 'Unit II');
      final unit = s.visible.first;
      s = s.add(unit, 'A').add(unit, 'B');
      final a = s.leaves.first;
      expect(() => s.add(a, 'Too deep'), throwsA(isA<Problem>()));
      s = s
          .change(a, {'notes': 'Check this', 'completed': '2027-02-05'})
          .move(a, 1);
      expect(s.leaves.last, a);
      expect(s.done, 1);
      await db.saveOutline(null, s);
      final locked = s.change(s.id, {'locked': '1'});
      await db.saveOutline(s, locked);
      expect(
        () => locked.change(a, {'notes': 'overwrite'}),
        throwsA(isA<Problem>()),
      );
      await expectLater(
        db.saveOutline(s, s.change(a, {'notes': 'stale'})),
        throwsA(isA<Problem>()),
      );
      final read = (await db.outlines(false)).single;
      expect(read.locked, true);
      expect(read.rows[a]!['notes'], 'Check this');
      await db.saveOutline(read, read.change(read.id, {'locked': '0'}));
      expect((await db.outlines(false)).single.locked, false);
    },
  );
  test(
    'Backup and restore include both outline types and exclude Gemini keys and photos',
    () async {
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.put(geminiKey, 'not-a-real-credential');
      final b = book(), s = Outline.create(false, 'Networks');
      await db.saveOutline(null, b);
      await db.saveOutline(null, s.add(s.id, 'Routing'));
      final data = await db.snapshot();
      final text = backup(data);
      expect(text.contains('not-a-real-credential'), false);
      expect(text.contains('inlineData'), false);
      expect(activeLists(data), 0);
      expect(activeOutlines(data, true), 1);
      await db.restore(data, {});
      expect(await db.outlines(true), isEmpty);
      await db.restore(await db.snapshot(), fromBackup(text));
      expect((await db.outlines(true)).single.rows, b.rows);
      expect((await db.outlines(false)).single.title, 'Networks');
      final legacy = backup({}).replaceFirst('"version":4', '"version":2');
      await db.restore(
        await db.snapshot(),
        fromBackup(legacy),
        preserveOutlines: true,
      );
      expect((await db.outlines(true)).single.visible.length, 4);
    },
  );
  test(
    'Outline sync merges notes with ticks and prompts on unit removal vs nested edit',
    () async {
      final b = book(), leaf = b.leaves.first;
      final start = Replica.edit(null, b.rows);
      final l = Replica.edit(start, b.change(leaf, {'notes': 'Read'}).rows);
      final r = Replica.edit(
        start,
        b.change(leaf, {'completed': '2027-02-20'}).rows,
      );
      final joined = await l.merge(r, (c) async => fail('Unexpected conflict'));
      expect(joined.data[leaf]!['notes'], 'Read');
      expect(joined.data[leaf]!['completed'], '2027-02-20');
      final deletion = Replica.edit(
        start,
        b.change(b.visible.first, {'deleted': '1'}).rows,
      );
      int prompts = 0;
      final result = await l.merge(deletion, (c) async {
        prompts++;
        expect(c.field, 'deleted');
        return '0';
      });
      expect(prompts, 1);
      expect(Outline(b.id, result.data).visible.length, 4);
    },
  );
  test('Corrupted hierarchy and cyclic parent references are rejected', () {
    final b = book();
    expect(
      () => b.change(b.visible.first, {'parent': b.visible.last}),
      throwsA(isA<Problem>()),
    );
    expect(
      () => b.change(b.visible.last, {'parent': 'missing'}),
      throwsA(isA<Problem>()),
    );
  });
  test('2,000-item book stores and reloads with correct progress', () async {
    final db = Library(NativeDatabase.memory());
    addTearDown(db.close);
    final doc = appendPages(Outline.create(true, 'Large'), [
      List.generate(
        2000,
        (i) => Line(i % 10 == 0 ? 1 : 2, '$i', 'Part $i', '$i', false),
      ),
    ]);
    await db.saveOutline(null, doc);
    final updated = doc.change(doc.leaves.last, {'completed': '2027-01-03'});
    await db.saveOutline(doc, updated);
    final loaded = (await db.outlines(true)).single;
    expect(loaded.visible.length, 2000);
    expect(loaded.leaves.length, 1800);
    expect(loaded.done, 1);
  });
  for (final width in [360.0, 1280.0]) {
    testWidgets('Books, College, notes menu, tick and undo at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.saveOutline(null, book());
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      await t.tap(find.text('Books'));
      await t.pumpAndSettle();
      await t.tap(find.text('Algorithms'));
      await t.pumpAndSettle();
      expect(find.text('01.01 Roots'), findsNothing);
      await t.tap(find.text('Expand all'));
      await t.pumpAndSettle();
      double size(String s) => t.widget<Text>(find.text(s)).style!.fontSize!;
      expect(size('01. Trees'), greaterThan(size('01.01 Roots')));
      expect(size('01.01 Roots'), greaterThan(size('(i) Nodes')));
      expect(
        t.getTopLeft(find.text('(i) Nodes')).dx,
        greaterThan(t.getTopLeft(find.text('01.01 Roots')).dx),
      );
      await t.ensureVisible(find.byTooltip('Mark complete').first);
      await t.tap(find.byTooltip('Mark complete').first);
      await t.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);
      await t.tap(find.byTooltip('Undo last change'));
      await t.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      await t.tap(find.text('1 unclear'));
      await t.pumpAndSettle();
      expect(find.text('01.01 Roots'), findsNothing);
      await t.tap(find.byTooltip('Item options').first);
      await t.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      await t.tap(find.text('Edit'));
      await t.pumpAndSettle();
      expect(find.text('Place under'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await t.tap(
        find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.text('College'),
            )
            .first,
      );
      await t.pumpAndSettle();
      expect(find.text('Add subject'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
