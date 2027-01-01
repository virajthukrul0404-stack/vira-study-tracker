import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'library.dart';
import 'youtube.dart';
part 'records.dart';

typedef Values = Map<String, String>;
typedef Rows = Map<String, Values>;
const badFile = Problem(
  'This file is incomplete, damaged or from another version of VIRA. Your library was left unchanged.',
);
const maxBytes = 32 * 1024 * 1024;

String encodeFile(String kind, Map<String, dynamic> data) {
  final payload = jsonEncode(data);
  return jsonEncode({
    'app': 'vira_study',
    'version':
        (data['rows'] as Map?)?.values.any((r) => isCoding(r['kind'])) == true
        ? 5
        : 4,
    'type': kind,
    'sha256': sha256.convert(utf8.encode(payload)).toString(),
    'data': data,
  });
}

Map<String, dynamic> decodeFile(String text, String kind) {
  try {
    if (text.length > maxBytes) throw badFile;
    final f = jsonDecode(text);
    final data = f['data'] as Map<String, dynamic>;
    if (f['app'] != 'vira_study' ||
        f['type'] != kind ||
        !const [2, 3, 4, 5].contains(f['version']) ||
        f['sha256'] !=
            sha256.convert(utf8.encode(jsonEncode(data))).toString()) {
      throw badFile;
    }
    return data;
  } catch (_) {
    throw badFile;
  }
}

Rows readRows(dynamic value) {
  try {
    return (value as Map<String, dynamic>).map(
      (key, row) => MapEntry(key, Map<String, String>.from(row as Map)),
    );
  } catch (_) {
    throw badFile;
  }
}

bool validDate(String s) {
  if (s.isEmpty) return true;
  final date = DateTime.tryParse(s);
  return date != null &&
      s.length == 10 &&
      date.toIso8601String().split('T').first == s;
}

bool flag(String? v) => v == '0' || v == '1';
bool validId(String s) => RegExp(r'^[a-zA-Z0-9_=.-]{1,512}$').hasMatch(s);
final outlineId = RegExp(r'^~[bs][0-9a-f]{32}$');
final nodeId = RegExp(r'^[0-9a-f]{32}$');
void validateOutline(Rows data, String key, Values row) {
  final ids = key.split('/');
  final root = ids.first;
  if (!outlineId.hasMatch(root) ||
      !flag(row['deleted']) ||
      !row.containsKey('notes') ||
      !row.containsKey('title')) {
    throw badFile;
  }
  if (ids.length == 1) {
    if (row.length != 4 ||
        !flag(row['locked']) ||
        row['title']!.trim().isEmpty) {
      throw badFile;
    }
    return;
  }
  const fields = {
    'parent',
    'rank',
    'number',
    'title',
    'page',
    'unclear',
    'source',
    'notes',
    'completed',
    'deleted',
  };
  if (ids.length != 2 ||
      !nodeId.hasMatch(ids.last) ||
      !data.containsKey(root) ||
      row.length != fields.length ||
      !fields.containsAll(row.keys) ||
      !flag(row['unclear']) ||
      !validDate(row['completed']!) ||
      (row['title']!.trim().isEmpty && row['unclear'] != '1') ||
      int.tryParse(row['rank']!) == null ||
      (row['source'] != '' && (int.tryParse(row['source']!) ?? 0) < 1)) {
    throw badFile;
  }
  var parent = key;
  int depth = 0;
  while (parent != root) {
    final next = data[parent]?['parent'];
    if (next == null ||
        (next != root && !next.startsWith('$root/')) ||
        ++depth > (root.startsWith('~b') ? 3 : 2)) {
      throw badFile;
    }
    parent = next;
  }
}

void validate(Rows data) {
  for (final e in data.entries) {
    if (e.key.startsWith('~t')) {
      if (!validRecord(e.key, e.value)) throw badFile;
      continue;
    }
    if (e.key.startsWith('~')) {
      validateOutline(data, e.key, e.value);
      continue;
    }
    final id = e.key.split('/');
    final row = e.value;
    if (!id.every(validId) || !row.containsKey('notes')) throw badFile;
    if (id.length == 1) {
      if (row.length != 4 ||
          !row.containsKey('title') ||
          !flag(row['locked']) ||
          !flag(row['deleted'])) {
        throw badFile;
      }
    } else {
      if (id.length != 2 ||
          !data.containsKey(id.first) ||
          row.length != 4 ||
          !flag(row['archived']) ||
          !validDate(row['completed'] ?? 'invalid')) {
        throw badFile;
      }
      final v = jsonDecode(row['video']!);
      if (v is! List ||
          v.length != 4 ||
          v[0] is! String ||
          v[1] is! String ||
          v[2] is! String ||
          v[3] is! int ||
          v[3] < 1) {
        throw badFile;
      }
      if (v[0] != '' && !validId(v[0])) throw badFile;
      if (v[2] != '') {
        final url = Uri.parse(v[2]);
        if (url.scheme != 'https' ||
            !(url.host.endsWith('.ytimg.com') ||
                url.host.endsWith('.ggpht.com') ||
                url.host.endsWith('.googleusercontent.com'))) {
          throw badFile;
        }
      }
    }
  }
}

String backup(Rows rows) {
  validate(rows);
  final result = encodeFile('backup', {'rows': rows});
  if (utf8.encode(result).length > maxBytes) {
    throw const Problem('Backup exceeds 32 MB. No file was saved.');
  }
  return result;
}

Rows fromBackup(String raw) {
  try {
    final rows = readRows(decodeFile(raw, 'backup')['rows']);
    validate(rows);
    return rows;
  } catch (_) {
    throw badFile;
  }
}

int activeLists(Rows rows) => rows.entries
    .where((v) => !v.key.startsWith('~') && v.value['deleted'] == '0')
    .length;
int activeOutlines(Rows rows, bool books) => rows.entries
    .where(
      (e) =>
          !e.key.contains('/') &&
          e.key.startsWith(books ? '~b' : '~s') &&
          e.value['deleted'] == '0',
    )
    .length;
String summary(Rows rows) =>
    '${activeLists(rows)} playlists, ${activeLectures(rows)} lectures, ${activeOutlines(rows, true)} books, ${activeOutlines(rows, false)} subjects, ${rows.entries.where((e) => e.key.startsWith("~t") && e.value["deleted"] == "0").length} other records';
int activeLectures(Rows rows) => rows.entries
    .where(
      (v) =>
          v.value['archived'] == '0' &&
          rows[v.key.split('/').first]?['deleted'] == '0',
    )
    .length;

extension Storage on Library {
  Future<String?> preference(String key) async => (await customSelect(
    'SELECT value FROM prefs WHERE name=?',
    variables: [Variable(key)],
  ).getSingleOrNull())?.read<String>('value');
  Future<void> put(String key, String val) => customStatement(
    'INSERT OR REPLACE INTO prefs(name,value) VALUES(?,?)',
    [key, val],
  );

  // This allowlist is the only source for Drive and portable backups.
  Future<Rows> snapshot() => transaction(() async {
    final records = <String, Values>{};
    for (final p in await customSelect(
      'SELECT id,title,locked,deleted,notes FROM library ORDER BY rowid',
    ).get()) {
      records[p.read('id')] = {
        'title': p.read('title'),
        'locked': p.read<int>('locked').toString(),
        'deleted': p.read<int>('deleted').toString(),
        'notes': p.read('notes'),
      };
    }
    for (final l in await customSelect(
      'SELECT parent,item,video,title,num,image,notes,completed,archived FROM lectures ORDER BY parent,item',
    ).get()) {
      records['${l.read<String>('parent')}/${l.read<String>('item')}'] = {
        'video': jsonEncode([
          l.read<String>('video'),
          l.read<String>('title'),
          l.read<String>('image'),
          l.read<int>('num'),
        ]),
        'notes': l.read('notes'),
        'completed': l.readNullable<String>('completed') ?? '',
        'archived': l.read<int>('archived').toString(),
      };
    }
    for (final r in await customSelect(
      'SELECT id,payload FROM outlines ORDER BY id',
    ).get()) {
      records[r.read('id')] = Map<String, String>.from(
        jsonDecode(r.read<String>('payload')),
      );
    }
    return records;
  });

  Future<void> _write(Rows rows) async {
    validate(rows);
    await customStatement('DELETE FROM lectures');
    await customStatement('DELETE FROM library');
    await customStatement('DELETE FROM outlines');
    await batch((b) {
      for (final entry in rows.entries) {
        final key = entry.key.split('/');
        final r = entry.value;
        if (entry.key.startsWith('~')) {
          b.customStatement('INSERT INTO outlines(id,payload) VALUES(?,?)', [
            entry.key,
            jsonEncode(r),
          ]);
          continue;
        }
        if (key.length == 1) {
          b.customStatement(
            'INSERT INTO library(id,title,notes,locked,deleted) VALUES(?,?,?,?,?)',
            [
              entry.key,
              r['title'],
              r['notes'],
              int.parse(r['locked']!),
              int.parse(r['deleted']!),
            ],
          );
        } else {
          final v = jsonDecode(r['video']!);
          b.customStatement(
            'INSERT INTO lectures(parent,item,video,title,image,num,completed,notes,archived) VALUES(?,?,?,?,?,?,?,?,?)',
            [
              key.first,
              key.last,
              v[0],
              v[1],
              v[2],
              v[3],
              r['completed'] == '' ? null : r['completed'],
              r['notes'],
              int.parse(r['archived']!),
            ],
          );
        }
      }
    });
  }

  Future<void> guardedWrite(
    Rows original,
    Rows next, {
    String? previousReplica,
    String? replica,
    String? owner,
    String? time,
    bool recovery = false,
  }) => transaction(() async {
    if (jsonEncode(await snapshot()) != jsonEncode(original) ||
        (replica != null && await preference('replica') != previousReplica)) {
      throw const Problem(
        'Local data changed during this operation. Your edits are safe. Please retry.',
      );
    }
    if (recovery) await put('recovery', backup(original));
    await _write(next);
    if (replica != null) {
      await put('replica', replica);
      await put('owner', owner!);
      await put('lastSync', time!);
    }
  });

  Future<void> restore(
    Rows before,
    Rows incoming, {
    bool preserveOutlines = false,
    bool preserveRecords = false,
    bool preserveCoding = false,
  }) async {
    validate(incoming);
    // A restore is a new local edit. Keep tombstones for the next sync.
    final next = <String, Values>{...incoming};
    for (final e in before.entries) {
      if (!next.containsKey(e.key)) {
        if ((preserveRecords && e.key.startsWith('~t')) ||
            (preserveCoding && isCoding(e.value['kind']))) {
          next[e.key] = e.value;
          continue;
        }
        next[e.key] = e.key.startsWith('~')
            ? (preserveOutlines ? e.value : {...e.value, 'deleted': '1'})
            : {
                ...e.value,
                if (e.key.contains('/')) 'archived': '1' else 'deleted': '1',
              };
      }
    }
    await guardedWrite(before, next, recovery: true);
  }
}
