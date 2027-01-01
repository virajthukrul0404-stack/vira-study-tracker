import 'dart:convert';
import 'dart:math';
import 'library.dart';
import 'snapshot.dart';
import 'youtube.dart';

String revisionId() {
  final r = Random.secure();
  return List.generate(
    16,
    (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

bool validRevision(String id) => RegExp(r'^[a-f0-9]{32}$').hasMatch(id);

class Conflict {
  final String record, field, label, here, there;
  final Map<String, String> labels;
  const Conflict(
    this.record,
    this.field,
    this.label,
    this.here,
    this.there, {
    this.labels = const {},
  });
  String display(String value) => switch (field) {
    'deleted' => value == '1' ? 'Remove from library' : 'Keep in library',
    'unclear' => value == '1' ? 'Needs review' : 'Clear',
    'again' => value == '1' ? 'Solve again' : 'No repeat',
    'progress' => '$value%',
    'parent' => labels[value] ?? 'Top level',
    'rank' => 'Position $value',
    'archived' => value == '1' ? 'Archive lecture' : 'Keep lecture',
    'locked' => value == '1' ? 'Locked' : 'Unlocked',
    'completed' => value.isEmpty ? 'Incomplete' : 'Completed $value',
    'video' => 'Lecture ${jsonDecode(value)[3]} · ${jsonDecode(value)[1]}',
    _ => value.isEmpty ? '(empty)' : value,
  };
}

typedef Resolver = Future<String?> Function(Conflict);

String initial(String field) =>
    const {'locked', 'archived', 'deleted', 'unclear'}.contains(field)
    ? '0'
    : '';

// Each edited field points at its originating revision. A replica carries the
// revisions it has observed, so a phone clock never decides which edit wins.
class Replica {
  final String id;
  final Set<String> seen;
  final Rows data, stamps;
  const Replica(this.id, this.seen, this.data, this.stamps);
  String encode() => encodeFile('replica', {
    'id': id,
    'seen': seen.toList(),
    'rows': data,
    'stamps': stamps,
  });
  static Replica parse(String raw) {
    try {
      final j = decodeFile(raw, 'replica');
      final r = Replica(
        j['id'],
        Set<String>.from(j['seen']),
        readRows(j['rows']),
        readRows(j['stamps']),
      );
      if (!r.seen.contains(r.id) || !r.seen.every(validRevision)) throw badFile;
      validate(r.data);
      for (final e in r.data.entries) {
        for (final f in e.value.entries) {
          final s = r.stamps[e.key]?[f.key];
          if (s == null ? f.value != initial(f.key) : !r.seen.contains(s)) {
            throw badFile;
          }
        }
      }
      return r;
    } catch (_) {
      throw badFile;
    }
  }

  static Replica edit(Replica? base, Rows now) {
    validate(now);
    final id = revisionId();
    final marks = <String, Values>{};
    bool changed = base == null;
    if (base != null && !now.keys.toSet().containsAll(base.data.keys)) {
      throw const Problem(
        'Local history is incomplete. Restore a backup before syncing.',
      );
    }
    for (final e in now.entries) {
      final mark = <String, String>{...?base?.stamps[e.key]};
      if (base?.data[e.key] == null) changed = true;
      for (final f in e.value.entries) {
        if (f.value != (base?.data[e.key]?[f.key] ?? initial(f.key))) {
          mark[f.key] = id;
          changed = true;
        }
      }
      marks[e.key] = mark;
    }
    return changed ? Replica(id, {...?base?.seen, id}, now, marks) : base!;
  }

  bool _hasUnseenEdits(String playlist, Replica other) {
    for (final e in stamps.entries) {
      if (playlist.startsWith('~')) {
        String? cursor = e.key;
        while (cursor != null && cursor != playlist) {
          cursor = data[cursor]?['parent'];
        }
        if (cursor == null) continue;
      } else if (e.key != playlist && !e.key.startsWith('$playlist/')) {
        continue;
      }
      if (e.value.entries.any(
        (f) => f.key != 'deleted' && !other.seen.contains(f.value),
      )) {
        return true;
      }
    }
    return false;
  }

  Future<Replica> merge(Replica b, Resolver choose) async {
    if (seen.contains(b.id)) return this;
    if (b.seen.contains(id)) return b;
    final next = revisionId();
    final joined = <String, Values>{}, marks = <String, Values>{};
    for (final key in {...data.keys, ...b.data.keys}) {
      final aRow = data[key], bRow = b.data[key];
      if (aRow == null || bRow == null) {
        final source = aRow == null ? b : this;
        joined[key] = source.data[key]!;
        marks[key] = source.stamps[key] ?? {};
        continue;
      }
      final row = <String, String>{}, mark = <String, String>{};
      final p = key.split('/').first;
      final title = data[p]?['title'] ?? b.data[p]!['title']!;
      final label = key == p
          ? title
          : key.startsWith('~')
          ? '$title · ${aRow['number']} ${aRow['title']}'
          : '$title · ${jsonDecode(aRow['video']!)[1]}';
      for (final f in aRow.keys) {
        final aVal = aRow[f]!, bVal = bRow[f]!;
        final left = stamps[key]?[f], right = b.stamps[key]?[f];
        final aKnowsB = right == null || seen.contains(right);
        final bKnowsA = left == null || b.seen.contains(left);
        final deletedVsEdit =
            f == 'deleted' &&
            aVal != bVal &&
            (aVal == '1'
                ? b._hasUnseenEdits(key, this)
                : _hasUnseenEdits(key, b));
        if (deletedVsEdit || (aVal != bVal && aKnowsB == bKnowsA)) {
          final answer = await choose(
            Conflict(
              key,
              f,
              label,
              aVal,
              bVal,
              labels: f == 'parent'
                  ? {
                      aVal: data[aVal]?['title'] ?? 'Top level',
                      bVal: b.data[bVal]?['title'] ?? 'Top level',
                    }
                  : const {},
            ),
          );
          if (answer == null) {
            throw const Problem(
              'Sync cancelled. Both versions are still available.',
            );
          }
          row[f] = answer;
          mark[f] = next;
        } else if (left == right || aKnowsB && !bKnowsA) {
          row[f] = aVal;
          if (left != null) mark[f] = left;
        } else if (bKnowsA && !aKnowsB) {
          row[f] = bVal;
          mark[f] = right;
        } else {
          // Equal values reached independently now share the merge revision.
          row[f] = aVal;
          mark[f] = next;
        }
      }
      joined[key] = row;
      marks[key] = mark;
    }
    try {
      validate(joined);
    } on Problem {
      throw const Problem(
        'The merged values would be invalid. Both copies are safe. Check conflicting scores, times or outline parents and retry.',
      );
    }
    return Replica(next, {...seen, ...b.seen, next}, joined, marks);
  }
}

class RevisionRef {
  final String id, file;
  const RevisionRef(this.id, this.file);
}

abstract interface class Store {
  String get owner;
  Future<List<RevisionRef>> list();
  Future<String> read(RevisionRef ref);
  Future<RevisionRef> create(String id, String text);
}

class SyncEngine {
  final Library db;
  final Store store;
  SyncEngine(this.db, this.store);
  Future<void> run(Resolver choose) async {
    final owner = await db.preference('owner');
    if (owner != null && owner != store.owner) {
      throw const Problem(
        'This library is linked to another Google account. Sign in with the original account.',
      );
    }
    final original = await db.preference('replica');
    final base = original == null ? null : Replica.parse(original);
    final local = await db.snapshot();
    final refs = await store.list();
    var state = Replica.edit(base, local);
    if (base == null && local.isEmpty && refs.isNotEmpty) {
      state = await _load(refs.first);
    }
    for (final ref in refs) {
      if (state.seen.contains(ref.id)) continue;
      state = await state.merge(await _load(ref), choose);
    }
    final text = state.encode();
    if (!refs.any((ref) => ref.id == state.id)) {
      if (utf8.encode(text).length > maxBytes) {
        throw const Problem('Sync data exceeds 32 MB. No upload was made.');
      }
      final ref = await store.create(state.id, text);
      if (await store.read(ref) != text) {
        throw const Problem(
          'Drive did not confirm the saved version. Retry Sync now.',
        );
      }
    }
    // Other devices only append. Never overwrite a concurrent write or
    // acknowledge a new head without having merged it first.
    if ((await store.list()).any((ref) => !state.seen.contains(ref.id))) {
      throw const Problem(
        'Another device synced at the same time. Both copies are safe. Tap Sync now to merge them.',
      );
    }
    await db.guardedWrite(
      local,
      state.data,
      previousReplica: original,
      replica: text,
      owner: store.owner,
      time: DateTime.now().toUtc().toIso8601String(),
    );
  }

  Future<Replica> _load(RevisionRef ref) async {
    final r = Replica.parse(await store.read(ref));
    if (r.id != ref.id) throw badFile;
    return r;
  }
}
