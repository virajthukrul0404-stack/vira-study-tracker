import 'dart:convert';
import 'package:drift/drift.dart';
import 'library.dart';
import 'snapshot.dart';
import 'sync.dart';
import 'youtube.dart';

class Outline {
  final String id;
  final Rows rows;
  Outline(this.id, this.rows);
  factory Outline.create(bool book, String name) {
    final key = '~${book ? 'b' : 's'}${revisionId()}';
    return Outline(key, {
      key: {'title': name.trim(), 'locked': '0', 'notes': '', 'deleted': '0'},
    });
  }
  bool get book => id.startsWith('~b');
  int get maxDepth => book ? 3 : 2;
  String get kind => book ? 'Book' : 'Subject';
  String get title => rows[id]!['title']!;
  bool get locked => rows[id]!['locked'] == '1';
  bool get removed => rows[id]!['deleted'] == '1';
  String level(int depth) => (book
      ? ['Book', 'Chapter', 'Topic', 'Subtopic']
      : ['Subject', 'Unit', 'Topic'])[depth];
  String label(String key) {
    final r = rows[key]!;
    return [
      r['number'] ?? '',
      r['title']!.isEmpty ? '[Unclear]' : r['title']!,
    ].where((v) => v.isNotEmpty).join(' ');
  }

  late final Map<String, List<String>> children = _children();
  Map<String, List<String>> _children() {
    final c = <String, List<String>>{};
    for (final e in rows.entries) {
      if (e.key == id || e.value['deleted'] == '1') continue;
      (c[e.value['parent']!] ??= []).add(e.key);
    }
    for (final keys in c.values) {
      keys.sort((a, b) {
        final diff = int.parse(
          rows[a]!['rank']!,
        ).compareTo(int.parse(rows[b]!['rank']!));
        return diff != 0 ? diff : a.compareTo(b);
      });
    }
    return c;
  }

  List<String> below(String key) => children[key] ?? const [];
  Iterable<String> descend(String key) sync* {
    for (final child in below(key)) {
      yield child;
      yield* descend(child);
    }
  }

  int depth(String key) {
    var n = 0;
    while (key != id) {
      key = rows[key]!['parent']!;
      n++;
    }
    return n;
  }

  late final List<String> visible = descend(id).toList();
  late final List<String> leaves = visible
      .where((k) => below(k).isEmpty)
      .toList();
  late final int done = leaves.where((k) => rows[k]!['completed'] != '').length;
  late final int flagged = visible
      .where((k) => rows[k]!['unclear'] == '1')
      .length;
  bool finished(String key) => rows[key]!['completed'] != '';
  int nextRank(String parent) => below(parent).isEmpty
      ? 1
      : int.parse(rows[below(parent).last]!['rank']!) + 1;
  Outline change(String key, Values edit) {
    if (locked && !(key == id && edit.length == 1 && edit['locked'] == '0')) {
      throw const Problem('Unlock this outline to make changes.');
    }
    final result = Outline(id, {
      ...rows,
      key: {...?rows[key], ...edit},
    });
    if (rows.containsKey(key) &&
        edit.keys.every((f) => f == 'notes' || f == 'completed')) {
      validateOutline(result.rows, key, result.rows[key]!);
    } else {
      validate(result.rows);
    }
    return result;
  }

  static Values node(
    String parent,
    int rank,
    String title, {
    String number = '',
    String page = '',
    bool unclear = false,
    String source = '',
  }) => {
    'parent': parent,
    'rank': '$rank',
    'number': number,
    'title': title,
    'page': page,
    'unclear': unclear ? '1' : '0',
    'source': source,
    'notes': '',
    'completed': '',
    'deleted': '0',
  };
  Outline add(
    String parent,
    String title, {
    String number = '',
    String page = '',
    bool unclear = false,
  }) => change(
    '$id/${revisionId()}',
    node(
      parent,
      nextRank(parent),
      title,
      number: number,
      page: page,
      unclear: unclear,
    ),
  );
  Outline move(String key, int delta) {
    if (locked) throw const Problem('Unlock this outline first.');
    final siblings = [...below(rows[key]!['parent']!)];
    final index = siblings.indexOf(key);
    if (index + delta < 0 || index + delta >= siblings.length) return this;
    siblings.insert(index + delta, siblings.removeAt(index));
    return Outline(id, {
      ...rows,
      for (int i = 0; i < siblings.length; i++)
        siblings[i]: {...rows[siblings[i]]!, 'rank': '${i + 1}'},
    });
  }

  Outline undoTo(Outline earlier) => Outline(id, {
    ...earlier.rows,
    for (final e in rows.entries)
      if (!earlier.rows.containsKey(e.key)) e.key: {...e.value, 'deleted': '1'},
  });
  Iterable<String> parentsFor(String? key) sync* {
    final excluded = key == null ? <String>{} : {key, ...descend(key)};
    var height = 1;
    for (final k in excluded) {
      final h = depth(k) - depth(key!) + 1;
      if (h > height) height = h;
    }
    for (final p in [id, ...visible]) {
      if (excluded.contains(p) || depth(p) + height > maxDepth) continue;
      yield p;
    }
  }
}

extension OutlineStorage on Library {
  Future<List<Outline>> outlines(bool books) async {
    final result = await customSelect(
      'SELECT id,payload FROM outlines WHERE id GLOB ? ORDER BY rowid DESC',
      variables: [Variable(books ? '~b*' : '~s*')],
    ).get();
    final grouped = <String, Rows>{};
    for (final r in result) {
      final k = r.read<String>('id');
      (grouped[k.split('/').first] ??= {})[k] = Map<String, String>.from(
        jsonDecode(r.read<String>('payload')),
      );
    }
    return grouped.entries
        .map((e) => Outline(e.key, e.value))
        .where((o) => !o.removed)
        .toList();
  }

  Future<void> saveOutline(
    Outline? before,
    Outline after,
  ) => transaction(() async {
    // For frequent ticks and notes, compare only the touched item and its
    // ancestors, including the root lock. Never rewrite unrelated rows.
    if (before != null &&
        !before.locked &&
        before.id == after.id &&
        before.rows.length == after.rows.length) {
      final changed = after.rows.keys
          .where((k) => !identical(before.rows[k], after.rows[k]))
          .toList();
      if (changed.length == 1) {
        final key = changed.single;
        final old = before.rows[key], value = after.rows[key]!;
        if (old != null &&
            old.length == value.length &&
            old.keys.every(
              (f) => f == 'completed' || f == 'notes' || old[f] == value[f],
            )) {
          validateOutline(after.rows, key, value);
          final path = <String>[key];
          while (path.last != after.id) {
            path.add(after.rows[path.last]!['parent']!);
          }
          final found = await customSelect(
            'SELECT id,payload FROM outlines WHERE id IN (${List.filled(path.length, '?').join(',')})',
            variables: [for (final k in path) Variable(k)],
          ).get();
          if (found.length != path.length ||
              found.any(
                (r) =>
                    r.read<String>('payload') !=
                    jsonEncode(before.rows[r.read<String>('id')]),
              )) {
            throw const Problem(
              'This item changed elsewhere. Reopen the outline to see the latest edits.',
            );
          }
          await customStatement('UPDATE outlines SET payload=? WHERE id=?', [
            jsonEncode(value),
            key,
          ]);
          return;
        }
      }
    }
    validate(after.rows);
    final current = await customSelect(
      'SELECT id,payload FROM outlines WHERE id=? OR id GLOB ?',
      variables: [Variable(after.id), Variable('${after.id}/*')],
    ).get();
    if (current.length != (before?.rows.length ?? 0) ||
        current.any(
          (r) =>
              r.read<String>('payload') !=
              jsonEncode(before?.rows[r.read<String>('id')]),
        )) {
      throw const Problem(
        'This outline changed elsewhere. Reopen it to see the latest edits.',
      );
    }
    if (before != null &&
        (!after.rows.keys.toSet().containsAll(before.rows.keys) ||
            before.id != after.id)) {
      throw badFile;
    }
    if (before != null && before.locked) {
      if (after.locked ||
          after.rows.entries.any(
            (e) =>
                jsonEncode(e.value) !=
                jsonEncode(
                  e.key == before.id
                      ? {...before.rows[before.id]!, 'locked': '0'}
                      : before.rows[e.key],
                ),
          )) {
        throw const Problem('Unlock this outline before editing.');
      }
    }
    await batch((b) {
      for (final e in after.rows.entries) {
        if (identical(before?.rows[e.key], e.value)) continue;
        b.customStatement(
          'INSERT INTO outlines(id,payload) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
          [e.key, jsonEncode(e.value)],
        );
      }
    });
  });
}
