import 'dart:convert';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/sync.dart';
import 'package:vira_study/drive.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/youtube.dart';

class MemoryDrive implements Store {
  @override
  String owner = 'user';
  final files = <String, String>{};
  bool fail = false;
  Future<void> Function()? onCreate;
  @override
  Future<List<RevisionRef>> list() async =>
      files.keys.toList().reversed.map((k) => RevisionRef(k, k)).toList();
  @override
  Future<String> read(RevisionRef ref) async => files[ref.id]!;
  @override
  Future<RevisionRef> create(String id, String text) async {
    if (fail) throw const Problem('offline');
    expect(files.containsKey(id), false);
    files[id] = text;
    await onCreate?.call();
    return RevisionRef(id, id);
  }
}

const course = Import('PL1', 'Algorithms', [
  Video('a', 'v', 'Basics', '', 1),
  Video('b', 'z', 'Trees', '', 2),
]);
Future<String?> unexpected(Conflict c) async =>
    throw StateError('Unexpected conflict in ${c.field}');
void main() {
  // Two simulated devices, each backed by its own SQLite executor.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Library phone, pc;
  late MemoryDrive drive;
  late SyncEngine a, b;
  setUp(() async {
    phone = Library(NativeDatabase.memory());
    pc = Library(NativeDatabase.memory());
    drive = MemoryDrive();
    a = SyncEngine(phone, drive);
    b = SyncEngine(pc, drive);
    await phone.importList(course);
  });
  tearDown(() async {
    await phone.close();
    await pc.close();
  });
  Future<void> pair() async {
    await a.run(unexpected);
    await b.run(unexpected);
  }

  test('initial transfer and unchanged repeat sync use one revision', () async {
    await pair();
    await pair();
    expect(drive.files.length, 1);
    expect(await pc.snapshot(), await phone.snapshot());
    expect(DateTime.tryParse((await pc.preference('lastSync'))!), isNotNull);
  });
  test(
    'offline edits to separate fields and undo converge automatically',
    () async {
      await pair();
      await phone.tick('PL1', 'a', '2027-02-01');
      await pc.note('PL1', 'a', 'नेम · ∑');
      await pair();
      await a.run(unexpected);
      expect((await phone.rows('PL1')).first.notes, 'नेम · ∑');
      expect((await pc.lists()).single.done, 1);
      await pc.tick('PL1', 'a', null);
      await b.run(unexpected);
      await pair();
      expect((await phone.lists()).single.done, 0);
      await phone.remove('PL1', true);
      await pair();
      expect(await pc.lists(), isEmpty);
      await phone.remove('PL1', false);
      await pair();
      expect((await pc.lists()).single.total, 2);
    },
  );
  test(
    'concurrent notes require choice, cancellation preserves both, keep both propagates',
    () async {
      await pair();
      await phone.note('PL1', 'b', 'One');
      await pc.note('PL1', 'b', 'Two');
      await a.run(unexpected);
      await expectLater(b.run((c) async => null), throwsA(isA<Problem>()));
      expect((await pc.rows('PL1')).last.notes, 'Two');
      expect((await phone.rows('PL1')).last.notes, 'One');
      await b.run((c) async {
        expect(c.field, 'notes');
        return '${c.here} + ${c.there}';
      });
      await pair();
      expect((await phone.rows('PL1')).last.notes, 'Two + One');
    },
  );
  test(
    'a delete against an offline tick requires explicit resolution',
    () async {
      await pair();
      await phone.remove('PL1', true);
      await pc.tick('PL1', 'a', '2027-05-29');
      await a.run(unexpected);
      int prompts = 0;
      await b.run((c) async {
        prompts++;
        expect(c.field, 'deleted');
        return '0';
      });
      await pair();
      expect(prompts, 1);
      expect((await phone.lists()).single.done, 1);
    },
  );
  test('different dates, both changed after the shared baseline', () async {
    await pair();
    await phone.tick('PL1', 'a', '2027-04-04');
    await pc.tick('PL1', 'a', '2027-04-05');
    await b.run(unexpected);
    await a.run((c) async {
      expect(c.field, 'completed');
      return c.here;
    });
    await b.run(unexpected);
    expect((await pc.rows('PL1')).first.completed, '2027-04-04');
  });
  test(
    'upload failure and account mismatch never update sync time or data',
    () async {
      drive.fail = true;
      await expectLater(a.run(unexpected), throwsA(isA<Problem>()));
      expect(await phone.preference('lastSync'), isNull);
      expect((await phone.lists()).single.total, 2);
      drive.fail = false;
      await pair();
      drive.owner = 'wrong';
      await expectLater(a.run(unexpected), throwsA(isA<Problem>()));
      expect(drive.files.length, 1);
    },
  );
  test('edits while sync is running are never overwritten', () async {
    drive.onCreate = () => phone.note('PL1', 'a', 'In flight');
    await expectLater(a.run(unexpected), throwsA(isA<Problem>()));
    expect((await phone.rows('PL1')).first.notes, 'In flight');
    drive.onCreate = null;
    await pair();
    expect((await pc.rows('PL1')).first.notes, 'In flight');
  });
  test('concurrent uploads leave independent heads for retry', () async {
    await pair();
    final base = Replica.parse(drive.files.values.first);
    await phone.tick('PL1', 'a', '2027-07-10');
    await pc.note('PL1', 'b', 'Laptop');
    final rival = Replica.edit(base, await pc.snapshot());
    drive.onCreate = () async {
      drive.files[rival.id] = rival.encode();
    };
    await expectLater(a.run(unexpected), throwsA(isA<Problem>()));
    drive.onCreate = null;
    expect(drive.files.length, 3);
    await a.run(unexpected);
    expect((await phone.rows('PL1')).last.notes, 'Laptop');
    expect((await phone.lists()).single.done, 1);
  });
  test(
    'backup preserves lock and notes, no preferences or credential values',
    () async {
      await phone.put('youtube-v3', 'forbidden-value');
      await phone.put('clientId', 'private-id');
      await phone.note('PL1', null, 'Chapter 1');
      await phone.lock('PL1', true);
      final raw = backup(await phone.snapshot());
      await a.run(unexpected);
      for (final file in [raw, ...drive.files.values]) {
        expect(file, isNot(contains('forbidden-value')));
        expect(file, isNot(contains('private-id')));
      }
      await pc.restore(await pc.snapshot(), fromBackup(raw));
      expect((await pc.lists()).single.locked, true);
      expect((await pc.lists()).single.notes, 'Chapter 1');
      await pc.restore(
        await pc.snapshot(),
        fromBackup((await pc.preference('recovery'))!),
      );
      expect(await pc.lists(), isEmpty);
    },
  );
  test(
    'wrong version, checksum, unsafe media and missing fields rejected',
    () async {
      final data = await phone.snapshot();
      final raw = backup(data);
      for (final text in [
        raw.replaceFirst('Basics', 'Tampered'),
        raw.replaceFirst('"version":4', '"version":999'),
        '{',
        encodeFile('replica', {'rows': data}),
      ]) {
        expect(() => fromBackup(text), throwsA(isA<Problem>()));
      }
      data['PL1/a']!['video'] = jsonEncode([
        'v',
        'Basics',
        'https://invalid.example/pixel',
        1,
      ]);
      expect(
        () => fromBackup(encodeFile('backup', {'rows': data})),
        throwsA(isA<Problem>()),
      );
      data['PL1/a']!.remove('video');
      expect(
        () => fromBackup(encodeFile('backup', {'rows': data})),
        throwsA(isA<Problem>()),
      );
    },
  );
  test(
    'failed restore rolls back the entire database and recovery slot',
    () async {
      await phone.customStatement(
        """CREATE TRIGGER fail BEFORE INSERT ON lectures BEGIN SELECT RAISE(ABORT,'error');END""",
      );
      final before = await phone.snapshot();
      await expectLater(phone.restore(before, {}), throwsA(anything));
      expect(await phone.snapshot(), before);
      expect(await phone.preference('recovery'), isNull);
    },
  );
  test('2,000-item restore, sync and second device reload', () async {
    await phone.importList(
      Import(
        'PL1',
        'Course',
        List.generate(
          2000,
          (i) => Video('i$i', 'video$i', 'Title $i', '', i + 1),
        ),
      ),
    );
    await phone.tick('PL1', 'i1999', '2027-02-13');
    final text = backup(await phone.snapshot());
    await pair();
    expect((await pc.lists()).single.total, 2000);
    await pc.restore(await pc.snapshot(), fromBackup(text));
    final rows = await pc.rows('PL1');
    expect(rows.where((l) => l.archived).length, 2);
    expect(
      rows.singleWhere((l) => l.video.itemId == 'i1999').completed,
      '2027-02-13',
    );
    expect(rows.where((l) => !l.archived).last.completed, '2027-02-13');
  });
  test(
    'Drive transport scopes listing, pages, and parent, and verifies UTF-8',
    () async {
      final id = revisionId();
      var pages = 0;
      final d = Drive(
        MockClient((req) async {
          expect(req.headers['authorization'], startsWith('Bearer '));
          final q = req.url.queryParameters;
          if (req.url.path.endsWith('about')) {
            return http.Response('{"user":{"permissionId":"person"}}', 200);
          }
          if (req.method == 'POST') {
            expect(q['uploadType'], 'resumable');
            expect(jsonDecode(req.body)['parents'], ['appDataFolder']);
            return http.Response(
              '',
              200,
              headers: {
                'location':
                    'https://www.googleapis.com/upload/drive/v3/files?upload_id=token',
              },
            );
          }
          if (req.method == 'PUT') {
            expect(utf8.decode(req.bodyBytes), 'नमस्ते');
            return http.Response('{"id":"handle"}', 200);
          }
          if (q['alt'] == 'media') {
            return http.Response.bytes(utf8.encode('नमस्ते'), 200);
          }
          expect(q['spaces'], 'appDataFolder');
          if (pages++ == 0) {
            return http.Response('{"files":[],"nextPageToken":"two"}', 200);
          }
          expect(q['pageToken'], 'two');
          return http.Response(
            '{"files":[{"id":"handle","name":"vira_study-v2-$id.json"}]}',
            200,
          );
        }),
        revisionId(),
      );
      await d.identify();
      expect(d.owner, 'person');
      final ref = await d.create(id, 'नमस्ते');
      expect(await d.read(ref), 'नमस्ते');
      expect((await d.list()).single.id, id);
      expect(pages, 2);
    },
  );
}
