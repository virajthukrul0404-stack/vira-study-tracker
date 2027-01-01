import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'youtube.dart';

double fraction(int done, int total) => total == 0 ? 0 : done / total;
String percent(int done, int total) {
  if (total == 0 || done == 0) return '0%';
  if (done == total) return '100%';
  final hundredths = 10000 * done ~/ total;
  if (hundredths == 0) return '<0.01%';
  return '${(hundredths / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%';
}

String localDay(DateTime t) => t.toLocal().toIso8601String().split('T').first;

class Playlist {
  final String id, title, notes, cover;
  final bool locked;
  final int total, done;
  Playlist(QueryRow r)
    : id = r.read('id'),
      title = r.read('title'),
      notes = r.read('notes'),
      cover = r.read('cover'),
      locked = r.read<int>('locked') == 1,
      total = r.read('total'),
      done = r.read('done');
}

class Lecture {
  final Video video;
  final bool archived;
  String? completed;
  String notes;
  Lecture(QueryRow r)
    : video = Video(
        r.read('item'),
        r.read('video'),
        r.read('title'),
        r.read('image'),
        r.read('num'),
      ),
      archived = r.read<int>('archived') == 1,
      completed = r.readNullable('completed'),
      notes = r.read('notes');
}

class Library extends GeneratedDatabase {
  Library([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'vira_study',
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
                onResult: (r) {
                  if (r.chosenImplementation.name == 'inMemory') {
                    throw const Problem(
                      'Persistent storage unavailable. Open in a normal browser window.',
                    );
                  }
                },
              ),
            ),
      );
  Future<void> _outlines() => customStatement(
    'CREATE TABLE outlines (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
  );
  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) await _outlines();
    },
    onCreate: (m) async {
      await _outlines();
      await customStatement(
        """CREATE TABLE library (
      id TEXT PRIMARY KEY,title TEXT NOT NULL,notes TEXT NOT NULL DEFAULT '',
      locked INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0)""",
      );
      await customStatement("""CREATE TABLE lectures (
      parent TEXT NOT NULL,item TEXT NOT NULL,video TEXT NOT NULL,title TEXT NOT NULL,
      image TEXT NOT NULL,num INTEGER NOT NULL,completed TEXT,notes TEXT NOT NULL DEFAULT '',
      archived INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(parent,item))""");
      await customStatement(
        'CREATE INDEX by_order ON lectures(parent,archived,num)',
      );
      await customStatement(
        'CREATE TABLE prefs (name TEXT PRIMARY KEY,value TEXT NOT NULL)',
      );
    },
  );

  Future<bool> light() async =>
      (await customSelect(
        "SELECT value FROM prefs WHERE name='light'",
      ).getSingleOrNull())?.read<String>('value') ==
      '1';
  Future<void> theme(bool value) => customStatement(
    "INSERT OR REPLACE INTO prefs VALUES('light',?)",
    [value ? '1' : '0'],
  );

  Future<List<Playlist>> lists() => customSelect(
    """SELECT l.*,
    (SELECT count(*) FROM lectures WHERE parent=l.id AND archived=0) AS total,
    (SELECT count(completed) FROM lectures WHERE parent=l.id AND archived=0) AS done,
    coalesce((SELECT image FROM lectures WHERE parent=l.id AND archived=0 ORDER BY num LIMIT 1),'') AS cover
    FROM library l WHERE deleted=0 ORDER BY l.rowid DESC""",
  ).map(Playlist.new).get();
  Future<List<Lecture>> rows(String id) => customSelect(
    'SELECT * FROM lectures WHERE parent=? ORDER BY archived,num',
    variables: [Variable(id)],
  ).map(Lecture.new).get();

  Future<void> _editable(String id) async {
    final row = await customSelect(
      'SELECT locked FROM library WHERE id=?',
      variables: [Variable(id)],
    ).getSingleOrNull();
    if (row?.read<int>('locked') == 1) {
      throw const Problem('Unlock this playlist to edit it.');
    }
  }

  Future<void> checkNewPlaylist(String id) async {
    final existing = await customSelect(
      'SELECT id FROM library WHERE id=? AND deleted=0',
      variables: [Variable(id)],
    ).getSingleOrNull();
    if (existing != null) {
      throw const Problem(
        'Already in your library. Open this playlist and tap Refresh to check for new lectures.',
      );
    }
  }

  Future<void> addPlaylist(Import data) => transaction(() async {
    await checkNewPlaylist(data.id);
    await importList(data);
  });
  // Only YouTube-owned fields change on refresh. Missing items stay accessible.
  Future<void> importList(Import data) => transaction(() async {
    await _editable(data.id);
    await customStatement(
      '''INSERT INTO library(id,title) VALUES(?,?)
      ON CONFLICT(id) DO UPDATE SET title=excluded.title,deleted=0''',
      [data.id, data.title],
    );
    await customStatement('UPDATE lectures SET archived=1 WHERE parent=?', [
      data.id,
    ]);
    await batch((b) {
      for (final v in data.videos) {
        b.customStatement(
          '''INSERT INTO lectures(parent,item,video,title,image,num) VALUES(?,?,?,?,?,?)
        ON CONFLICT(parent,item) DO UPDATE SET video=excluded.video,title=excluded.title,
        image=excluded.image,num=excluded.num,archived=0''',
          [data.id, v.itemId, v.videoId, v.title, v.image, v.number],
        );
      }
    });
  });
  Future<void> lock(String id, bool value) => customStatement(
    'UPDATE library SET locked=? WHERE id=?',
    [value ? 1 : 0, id],
  );
  Future<void> remove(String id, bool value) => transaction(() async {
    await _editable(id);
    await customStatement('UPDATE library SET deleted=? WHERE id=?', [
      value ? 1 : 0,
      id,
    ]);
  });
  static const stale = Problem(
    'This entry changed in another window or during sync. Check the latest version before editing.',
  );
  Future<void> _active(String id) async {
    if (await customSelect(
          'SELECT id FROM library WHERE id=? AND deleted=0',
          variables: [Variable(id)],
        ).getSingleOrNull() ==
        null) {
      throw stale;
    }
  }

  Future<void> refreshPlaylist(Import data) => transaction(() async {
    await _active(data.id);
    await importList(data);
  });

  Future<void> note(
    String id,
    String? item,
    String value, {
    String? expected,
  }) => transaction(() async {
    await _editable(id);
    await _active(id);
    if (expected != null) {
      final row = await customSelect(
        item == null
            ? 'SELECT notes FROM library WHERE id=?'
            : 'SELECT notes FROM lectures WHERE parent=? AND item=?',
        variables: [Variable(id), if (item != null) Variable(item)],
      ).getSingleOrNull();
      if (row?.read<String>('notes') != expected) throw stale;
    }
    if (item == null) {
      await customStatement('UPDATE library SET notes=? WHERE id=?', [
        value,
        id,
      ]);
    } else {
      await customStatement(
        'UPDATE lectures SET notes=? WHERE parent=? AND item=?',
        [value, id, item],
      );
    }
  });
  // The record distinguishes an expected incomplete lecture from an unchecked write.
  Future<void> tick(
    String id,
    String item,
    String? day, {
    (String?,)? expected,
  }) => transaction(() async {
    await _editable(id);
    await _active(id);
    if (expected != null) {
      final row = await customSelect(
        'SELECT completed FROM lectures WHERE parent=? AND item=?',
        variables: [Variable(id), Variable(item)],
      ).getSingleOrNull();
      if (row == null || row.readNullable<String>('completed') != expected.$1) {
        throw stale;
      }
    }
    await customStatement(
      'UPDATE lectures SET completed=? WHERE parent=? AND item=?',
      [day, id, item],
    );
  });
}
