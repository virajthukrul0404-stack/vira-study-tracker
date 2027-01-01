import 'dart:convert';
import 'dart:typed_data';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/catalog.dart';
import 'package:vira_study/college_import.dart';
import 'package:vira_study/extract.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/sync.dart';
import 'package:vira_study/youtube.dart';
import 'sync_test.dart' show MemoryDrive, unexpected, course;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  const exam = 'Midterm|Networks|2027-03-18|10:00, Room 204';
  test(
    'All College formats use the normal records without defaults for missing values',
    () {
      for (final kind in collegeSections.keys) {
        final row = parseCollege(
          '```text\n${collegeExamples[kind]}\nEND\n```',
          kind,
        ).single;
        expect(validRecord('~t$kind@${revisionId()}', row), isTrue);
        expect(collegePrompt(kind), contains(collegeFields(kind).join('|')));
        expect(draftIssue(row), isNull);
        if (kind == 'assignment') expect(row['completed'], '');
      }
      for (final e in {
        'class': 'OS||12:00|09:00||',
        'exam': 'Networks||2027-02-29|',
        'assignment': 'Report|[?]|2027-02-12|',
        'mark': 'Test|OS|22||',
      }.entries) {
        final row = parseCollege('${e.value}\nEND', e.key).single;
        expect(draftIssue(row), isNotNull);
      }
      for (final s in [exam, '$exam\nEND\n$exam', 'END', 'Bad|line\nEND']) {
        expect(() => parseCollege(s, 'exam'), throwsFormatException);
      }
    },
  );
  test(
    'Photo response uses the correct section and flags uncertain data',
    () async {
      final page = ScanPage(
        Uint8List.fromList([255, 216, ...List.filled(20, 0)]),
      );
      final api = Gemini(
        MockClient((r) async {
          expect(r.url.host, 'generativelanguage.googleapis.com');
          expect(r.url.toString(), isNot(contains('sample-key')));
          final body = utf8.decode(r.bodyBytes);
          expect(body, contains('scheduled exams'));
          expect(body, contains('inlineData'));
          final values = [
            {
              'title': 'Final',
              'subject': 'OS',
              'date': '[?]',
              'notes': 'Hall 1',
              'completed': '1',
            },
          ];
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'finishReason': 'STOP',
                  'content': {
                    'parts': [
                      {'text': jsonEncode(values)},
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
        'sample-key',
      );
      final row = (await scanCollege(api, page, 'exam')).single;
      expect(draftIssue(row), isNotNull);
      expect(row.containsKey('completed'), isFalse);
      expect(row['notes'], 'Hall 1');
    },
  );
  test(
    'Bulk imports sync like manual records. Duplicate writes and stale undo roll back completely',
    () async {
      final a = Library(NativeDatabase.memory()),
          b = Library(NativeDatabase.memory());
      addTearDown(a.close);
      addTearDown(b.close);
      await a.importList(course);
      await a.tick('PL1', 'a', '2027-01-01');
      final before = await a.snapshot();
      final rows = parseCollege(
        '$exam\nFinal|OS|2027-05-01|Hall 1\nEND',
        'exam',
      );
      await expectLater(
        saveCollege(a, 'exam', [...rows, rows.first]),
        throwsA(isA<Problem>()),
      );
      expect(await a.snapshot(), before);
      final saved = await saveCollege(a, 'exam', rows);
      for (final kind in ['mark', 'class', 'assignment']) {
        await saveCollege(
          a,
          kind,
          parseCollege('${collegeExamples[kind]}\nEND', kind),
        );
      }
      final snapshot = await a.snapshot();
      final drive = MemoryDrive();
      await SyncEngine(a, drive).run(unexpected);
      await SyncEngine(b, drive).run(unexpected);
      expect(await b.snapshot(), snapshot);
      expect(fromBackup(backup(snapshot)), snapshot);
      expect(Catalog(snapshot).deadlines.length, 3);
      expect(snapshot['PL1/a'], before['PL1/a']);
      await expectLater(
        saveCollege(a, 'exam', [
          {...rows.first, 'title': ' MIDTERM ', 'notes': 'Hall 3'},
        ]),
        throwsA(isA<Problem>()),
      );
      final last = saved.keys.last;
      await a.changeRecord(last, saved[last], {
        ...saved[last]!,
        'notes': 'Changed after import',
      });
      final edited = await a.snapshot();
      await expectLater(undoCollege(a, saved), throwsA(isA<Problem>()));
      expect(await a.snapshot(), edited);
      await undoCollege(b, saved);
      expect(Catalog(await b.snapshot()).of('exam'), isEmpty);
    },
  );
  for (final width in [360.0, 1280.0]) {
    testWidgets('College paste, review, correct, save and undo at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 790);
      addTearDown(t.view.reset);
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.importList(course);
      final before = await db.snapshot();
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      Future<void> pick(String s) => tap(find.text(s).last);
      await tap(
        width < 860 ? find.text('College').last : find.text('College').first,
      );
      await pick('Exams');
      await pick('Import');
      expect(find.text('Copy prompt'), findsOneWidget);
      await pick('Scan photos');
      expect(find.text('Add photos'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.enterText(
        find.byType(TextField),
        '$exam\n$exam\nFinal [?]|OS|2027-04-22|\nEND',
      );
      await pick('Review');
      expect(find.text('1 of 3 selected · 2 skipped'), findsOneWidget);
      expect(find.text('Duplicate in this batch'), findsOneWidget);
      expect(await db.snapshot(), before);
      await tap(find.byTooltip('Edit row 3'));
      await t.enterText(find.byKey(const ValueKey('title')), 'Final');
      await pick('Apply');
      expect(find.text('2 of 3 selected · 1 skipped'), findsOneWidget);
      expect(await db.snapshot(), before);
      await pick('Save selected');
      final saved = await db.snapshot();
      expect(Catalog(saved).of('exam').length, 2);
      expect(saved.values.any((r) => r['notes'] == '10:00, Room 204'), isTrue);
      await pick('Undo');
      expect(Catalog(await db.snapshot()).of('exam'), isEmpty);
    });
  }
}
