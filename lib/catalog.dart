import 'dart:convert';
import 'library.dart';
import 'gate.dart';
import 'outline.dart';
import 'snapshot.dart';

class Hit {
  final String key, title, caption, terms;
  Hit(this.key, this.title, this.caption, String more)
    : terms = '$title $caption $more'.toLowerCase();
  bool matches(List<String> parts) => parts.every(terms.contains);
}

class Catalog {
  final Rows rows;
  final hits = <Hit>[], resume = <Hit>[];
  final outlines = <String, Outline>{};
  final active = <String, List<String>>{};
  final activity = <String, int>{};
  final dates = <String>{};
  int studyDone = 0, studyTotal = 0;
  void count(String date) {
    if (date != '') activity.update(date, (n) => n + 1, ifAbsent: () => 1);
  }

  List<String> of(String kind) => active[kind] ?? const [];
  List<String> get deadlines => [
    ...of('assignment').where((k) => rows[k]!['completed'] == ''),
    ...of('exam'),
    ...of('goal').where((k) => int.parse(rows[k]!['progress']!) < 100),
  ]..sort(byDate);
  int byDate(String a, String b) =>
      rows[a]!['date']!.compareTo(rows[b]!['date']!);
  List<int> week(DateTime now) => List.generate(
    7,
    (i) =>
        activity[localDay(dateOnly(now).subtract(Duration(days: 6 - i)))] ?? 0,
  );
  Catalog(this.rows) {
    final groups = <String, Rows>{};
    final recent = <String, String>{};
    for (final e in rows.entries) {
      final r = e.value, k = e.key;
      if (k.startsWith('~t')) {
        if (r['deleted'] == '1') continue;
        final kind = r['kind']!;
        (active[kind] ??= []).add(k);
        if (kind == 'workout') dates.add(r['date']!);
        if (kind == 'problem' || kind == 'assignment') count(r['completed']!);
        hits.add(
          Hit(
            k,
            r['title']!,
            [
              if (kind == 'problem') 'DSA',
              types[kind]!,
              r['subject'] ?? r['topic'] ?? r['weekday'] ?? r['date'] ?? '',
            ].where((v) => v.isNotEmpty).join(' · '),
            r.values.join(' ') + (r['again'] == '1' ? ' solve again' : ''),
          ),
        );
      } else {
        (groups[k.split('/').first] ??= {})[k] = r;
      }
    }
    for (final kind in ['assignment', 'exam', 'goal']) {
      active[kind]?.sort(byDate);
    }
    active['class']?.sort((a, b) {
      final l = rows[a]!, r = rows[b]!;
      final n =
          weekdays.indexOf(l['weekday']!) - weekdays.indexOf(r['weekday']!);
      return n != 0 ? n : l['start']!.compareTo(r['start']!);
    });
    for (final group in groups.entries) {
      final id = group.key, data = group.value, root = data[id]!;
      if (root['deleted'] == '1') continue;
      final title = root['title']!, isOutline = id.startsWith('~');
      final doc = isOutline ? Outline(id, data) : null;
      if (doc != null) outlines[id] = doc;
      hits.add(
        Hit(id, title, doc?.kind ?? 'Playlist', '${root['notes']!} $id'),
      );
      final videos = <String, List<dynamic>>{};
      if (!isOutline) {
        for (final k in data.keys.where((k) => k != id)) {
          videos[k] = jsonDecode(data[k]!['video']!);
        }
      }
      final keys =
          doc?.visible ??
          (videos.keys.toList()..sort(
            (a, b) => (videos[a]![3] as int).compareTo(videos[b]![3] as int),
          ));
      if (doc == null && courseFor(title)?.reverse == true) {
        keys.setAll(0, keys.reversed.toList());
      }
      Hit? next;
      String last = '';
      for (final k in keys) {
        final r = data[k]!, v = videos[k], archived = r['archived'] == '1';
        final name = doc?.label(k) ?? v![1] as String;
        final label = doc != null
            ? doc.level(doc.depth(k)) +
                  (r['page'] == '' ? '' : ' · p. ${r['page']}')
            : '${archived ? "Archive · " : ""}Lecture ${v![3]}';
        final hit = Hit(
          k,
          name,
          '$title · $label',
          '${r['notes']} ${r['completed']} ${v?[0] ?? ""} ${r['unclear'] == "1" ? "unclear" : ""}',
        );
        hits.add(hit);
        if (archived || doc != null && doc.below(k).isNotEmpty) continue;
        studyTotal++;
        final completed = r['completed']!;
        if (completed == '') {
          next ??= hit;
        } else {
          studyDone++;
          count(completed);
          if (completed.compareTo(last) > 0) last = completed;
        }
      }
      if (next != null) {
        resume.add(next);
        recent[next.key] = last;
      }
    }
    resume.sort((a, b) => recent[b.key]!.compareTo(recent[a.key]!));
  }
  List<Hit> search(String query) {
    if (query.trim().isEmpty) return [];
    final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
    return hits.where((h) => h.matches(terms)).toList();
  }
}
