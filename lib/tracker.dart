import 'package:flutter/foundation.dart' show listEquals;
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'catalog.dart';
import 'library.dart';
import 'snapshot.dart';
import 'sync.dart';
import 'style.dart';
import 'record_form.dart';
import 'shelf.dart';
import 'dialogs.dart';
import 'coding.dart';
import 'live_calendar.dart';
import 'college_import.dart';
import 'college_view.dart';
import 'package:url_launcher/url_launcher.dart';
import 'youtube.dart' show Problem;
part 'progress.dart';
part 'coding_view.dart';
part 'live_view.dart';

class TrackerPage extends StatefulWidget {
  final Library db;
  final int section;
  final Future<void> Function(String) openPlaylist;
  const TrackerPage(this.db, this.section, this.openPlaylist, {super.key});
  @override
  State<TrackerPage> createState() => _TrackerState();
}

class _TrackerState extends State<TrackerPage> with WidgetsBindingObserver {
  Catalog? model;
  Catalog get data => model!;
  Object? error;
  int token = 0, tab = 0;
  String query = '';
  bool writing = false;
  DateTime now = DateTime.now();
  late final Timer clock;
  @override
  void initState() {
    super.initState();
    load();
    WidgetsBinding.instance.addObserver(this);
    clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final time = DateTime.now();
      if (mounted && localDay(time) != localDay(now)) {
        setState(() => now = time);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final time = DateTime.now();
    if (localDay(time) != localDay(now)) setState(() => now = time);
    if (!writing) load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final id = ++token;
    try {
      final next = Catalog(await widget.db.snapshot());
      if (mounted && id == token) {
        setState(() {
          model = next;
          error = null;
          now = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted && id == token) setState(() => error = e);
    }
  }

  Future<void> changed(String key, Values? old, Values next) async {
    await load();
    if (!mounted) return;
    message(context, next['deleted'] == '1' ? 'Removed' : 'Saved', () async {
      await widget.db.changeRecord(key, next, old ?? {...next, 'deleted': '1'});
      if (mounted) await load();
    });
  }

  Future<void> quick(String key, Values delta) async {
    if (writing) return;
    writing = true;
    final old = data.rows[key], next = {...?old, ...delta};
    try {
      await widget.db.changeRecord(key, old, next);
      if (mounted) await changed(key, old, next);
    } catch (e) {
      if (mounted) {
        message(context, explain(e));
        await load();
      }
    } finally {
      writing = false;
    }
  }

  Future<void> edit(String kind, [String? id]) async {
    final key = id ?? '~t$kind@${revisionId()}';
    final old = data.rows[key];
    Values? saved;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          EntryForm(old ?? blankRecord(kind), old != null, (next) async {
            await widget.db.changeRecord(key, old, next);
            saved = next;
          }),
    );
    if (mounted && done == true) await changed(key, old, saved!);
  }

  Future<void> open(Hit hit) async {
    final key = hit.key, kind = data.rows[key]!['kind'];
    if (isCoding(kind)) {
      await editDay(kind!, data.rows[key]!['date']!);
      return;
    }
    if (kind == 'workout') {
      await monthEditor(DateTime.parse(data.rows[key]!['date']!).month);
      return;
    }
    if (kind != null) {
      await edit(kind, key);
      return;
    }
    final id = key.split('/').first, doc = data.outlines[id];
    if (doc != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              Reader(widget.db, doc, target: id == key ? null : key),
        ),
      );
      if (mounted) await load();
    } else if (widget.section == -1) {
      Navigator.pop(context, key);
    } else {
      await widget.openPlaylist(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
        child: TextButton(
          onPressed: load,
          child: Text('${explain(error!)} Retry'),
        ),
      );
    }
    if (model == null) return const Center(child: CircularProgressIndicator());
    return switch (widget.section) {
      -1 => search(),
      0 => today(),
      2 => records(true),
      3 => records(false),
      _ => Column(
        children: [
          pickTabs(['Overview', 'GitHub', 'LeetCode']),
          const Divider(),
          Expanded(
            child: tab == 0
                ? progress()
                : _LiveView(
                    key: ValueKey(tab),
                    db: widget.db,
                    kind: tab == 1 ? 'github' : 'leetcode',
                    now: now,
                    manual: codingPage(tab == 1 ? 'github' : 'leetcode'),
                  ),
          ),
        ],
      ),
    };
  }

  Widget muted(String text) => Text(
    text,
    style: type(14, color: context.muted, weight: FontWeight.w500),
  );
  Widget heading(String title, [Widget? action]) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: type(19, weight: FontWeight.w800, spacing: -.4),
          ),
        ),
        ?action,
      ],
    ),
  );
  Widget panel(Widget child) => Container(
    decoration: context.panel(16),
    padding: const EdgeInsets.all(18),
    child: child,
  );
  Widget blank(String text) => panel(muted(text));
  Widget add(String kind) => FilledButton.icon(
    onPressed: () => edit(kind),
    icon: const Icon(Icons.add, size: 19),
    label: Text('Add ${types[kind]!.toLowerCase()}'),
  );
  Widget pickTabs(List<String> items) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (int i = 0; i < items.length; i++)
          InkWell(
            onTap: () => setState(() => tab = i),
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    width: 2,
                    color: tab == i ? context.cs.primary : Colors.transparent,
                  ),
                ),
              ),
              child: Text(
                items[i],
                style: type(
                  15,
                  weight: FontWeight.w700,
                  color: tab == i ? context.cs.primary : context.muted,
                ),
              ),
            ),
          ),
      ],
    ),
  );
  Widget row(
    String title,
    String meta,
    VoidCallback tap, {
    Widget? after,
    bool done = false,
    Widget? footer,
    Widget? statusLine,
  }) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style:
                          type(
                            16,
                            weight: FontWeight.w700,
                            color: done ? context.muted : context.ink,
                          ).copyWith(
                            decoration: done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                    ),
                    const SizedBox(height: 5),
                    statusLine ?? muted(meta),
                  ],
                ),
              ),
            ),
          ),
          after ??
              IconButton(
                onPressed: tap,
                tooltip: 'Open',
                icon: const Icon(Icons.chevron_right),
              ),
        ],
      ),
      if (footer != null)
        Padding(padding: const EdgeInsets.only(bottom: 16), child: footer),
      const Divider(),
    ],
  );
  Widget result(Hit h) => row(h.title, h.caption, () => open(h));
  Widget search() {
    final hits = data.search(query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        TextField(
          autofocus: true,
          onChanged: (v) => setState(() => query = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Search everything',
          ),
        ),
        const SizedBox(height: 16),
        muted(
          query.trim().isEmpty
              ? 'Find study items, notes, problems, classes, dates, workouts and goals.'
              : '${hits.length} ${hits.length == 1 ? "result" : "results"}',
        ),
        Expanded(
          child: ListView.builder(
            key: ValueKey(query),
            itemCount: hits.length,
            itemBuilder: (_, i) => result(hits[i]),
          ),
        ),
      ],
    );
  }

  Widget record(String key) {
    final r = data.rows[key]!,
        kind = r['kind']!,
        done = (r['completed'] ?? '') != '';
    final meta = <String>[if ((r['subject'] ?? '').isNotEmpty) r['subject']!];
    final accents = <int, Color>{};
    if (kind == 'problem') {
      accents[meta.length] = switch (r['difficulty']) {
        'Easy' => context.cs.secondary,
        'Medium' => context.cs.tertiary,
        'Hard' => context.cs.error,
        _ => context.muted,
      };
      meta.addAll([
        r['difficulty']!,
        r['topic']!,
        if (r['again'] == '1') 'Solve again',
      ]);
      if (done) {
        accents[meta.length] = context.cs.secondary;
        meta.add('Solved ${r['completed']}');
      }
    }
    if (kind == 'class') {
      meta.addAll([
        r['weekday']!,
        '${r['start']} – ${r['end']}',
        if (r['room'] != '') r['room']!,
      ]);
    }
    if (kind == 'mark') {
      final pct =
          double.parse(r['earned']!) / double.parse(r['maximum']!) * 100;
      meta.addAll([
        '${r['earned']} / ${r['maximum']}',
        '${pct.toStringAsFixed(1)}%',
      ]);
    }
    if (kind == 'goal') meta.add('${r['progress']}%');
    if (r.containsKey('date')) {
      final d = r['date']!;
      meta.addAll([types[kind]!, d]);
      final days = daysTo(d, now);
      if (!done && r['progress'] != '100') {
        if (days < 0 && kind != 'exam') {
          accents[meta.length] = context.cs.error;
          meta.add('Overdue');
        } else {
          if (days >= 0 && days <= 2) {
            accents[meta.length] = context.cs.tertiary;
          }
          meta.add(dueText(d, now));
        }
      }
    }
    if ((r['notes'] ?? '') != '') {
      final notes = r['notes']!.replaceAll(RegExp(r'\s+'), ' ');
      meta.add(
        kind == 'exam'
            ? (notes.length > 100 ? '${notes.substring(0, 100)}…' : notes)
            : 'Note',
      );
    }
    return row(
      r['title']!,
      meta.join('  ·  '),
      () => edit(kind, key),
      statusLine: accents.isEmpty
          ? null
          : Text.rich(
              TextSpan(
                children: [
                  for (var i = 0; i < meta.length; i++) ...[
                    if (i > 0) const TextSpan(text: '  ·  '),
                    TextSpan(
                      text: meta[i],
                      style: accents[i] == null
                          ? null
                          : TextStyle(
                              color: accents[i],
                              fontWeight: FontWeight.w700,
                            ),
                    ),
                  ],
                ],
              ),
              style: type(14, color: context.muted, weight: FontWeight.w500),
            ),
      done: done,
      after: r.containsKey('completed')
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (kind == 'problem')
                  IconButton(
                    tooltip: 'Open problem',
                    onPressed: () => openProblem(context, r['link']!),
                    icon: const Icon(Icons.open_in_new, size: 19),
                  ),
                IconButton(
                  tooltip: done
                      ? 'Mark incomplete'
                      : kind == 'problem'
                      ? 'Mark solved'
                      : 'Mark complete',
                  onPressed: () => quick(key, {
                    'completed': done ? '' : localDay(DateTime.now()),
                  }),
                  icon: Icon(
                    done ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: done ? context.cs.secondary : context.muted,
                  ),
                ),
              ],
            )
          : null,
      footer: kind == 'goal' ? meter(int.parse(r['progress']!) / 100) : null,
    );
  }

  Widget records(bool dsa) {
    final kind = dsa ? 'problem' : ['class', 'assignment', 'exam', 'mark'][tab];
    final all = data.of(kind);
    final keys = dsa
        ? all.reversed
              .where(
                (key) =>
                    tab == 0 ||
                    (tab == 1
                        ? data.rows[key]!['again'] == '1'
                        : data.rows[key]!['completed'] != ''),
              )
              .toList()
        : all;
    final names = dsa
        ? ['All', 'Solve again', 'Solved']
        : ['Timetable', 'Assignments', 'Exams', 'Marks'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        pickTabs(names),
        const Divider(),
        Expanded(
          child: ListView.builder(
            key: ValueKey(tab),
            padding: const EdgeInsets.only(bottom: 40),
            itemCount: 1 + (keys.isEmpty ? 1 : keys.length),
            itemBuilder: (_, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 8,
                    spacing: 12,
                    children: [
                      muted(
                        dsa
                            ? '${all.where((k) => data.rows[k]!['completed'] != '').length} of ${all.length} solved'
                            : '${names[tab]} · ${all.length}',
                      ),
                      if (!dsa)
                        TextButton.icon(
                          onPressed: () async {
                            final db = widget.db;
                            final imported = await Navigator.push<Rows>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    CollegeImportPage(db, kind, data.rows),
                              ),
                            );
                            if (!mounted || imported == null) return;
                            await load();
                            if (!mounted) return;
                            message(
                              context,
                              'Imported ${imported.length} ${imported.length == 1 ? "entry" : "entries"}',
                              () async {
                                await undoCollege(db, imported);
                                if (mounted) await load();
                              },
                            );
                          },
                          icon: const Icon(
                            Icons.file_download_outlined,
                            size: 19,
                          ),
                          label: const Text('Import'),
                        ),
                      add(kind),
                    ],
                  ),
                );
              }
              if (keys.isEmpty) {
                return blank(
                  dsa && tab == 1
                      ? 'Flag a problem with Solve again to keep it here.'
                      : dsa && tab == 2
                      ? 'Completed problems appear here.'
                      : switch (kind) {
                          'problem' =>
                            'Save a problem link, its difficulty and the approach you used.',
                          'class' =>
                            'Add a recurring class to your weekly timetable.',
                          'assignment' =>
                            'Add a deadline. Open assignments also appear in Today.',
                          'exam' => 'Add an exam to see the countdown.',
                          _ =>
                            'Record a score and the maximum marks to see your percentage.',
                        },
                );
              }
              return record(keys[i - 1]);
            },
          ),
        ),
      ],
    );
  }

  Widget today() {
    final date = localDay(now), day = weekdays[now.weekday - 1];
    final classes = data
        .of('class')
        .where((k) => data.rows[k]!['weekday'] == day);
    final due = data.deadlines
        .where(
          (k) =>
              data.rows[k]!['kind'] != 'exam' ||
              data.rows[k]!['date']!.compareTo(date) >= 0,
        )
        .toList();
    final done = data.dates.contains(date);
    final resume = data.resume.take(3);
    return ListView.builder(
      padding: const EdgeInsets.only(top: 6, bottom: 36),
      itemCount: due.length + 1,
      itemBuilder: (_, index) {
        if (index > 0) return record(due[index - 1]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            muted('$day, ${now.day} ${months[now.month - 1]} ${now.year}'),
            const SizedBox(height: 20),
            panel(
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Workout',
                          style: type(19, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        muted(
                          now.year != 2027
                              ? 'Available in 2027'
                              : done
                              ? 'Completed today'
                              : 'Mark today when you finish.',
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: done ? 'Undo workout' : 'Complete workout',
                    onPressed: now.year != 2027 ? null : () => workout(date),
                    icon: Icon(
                      done ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: done ? context.cs.secondary : context.muted,
                      size: 28,
                    ),
                  ),
                ],
              ),
            ),
            heading('Continue learning'),
            if (resume.isEmpty)
              blank(
                data.studyTotal == 0
                    ? 'Add a playlist, book or syllabus in Study.'
                    : 'All study items are up to date.',
              ),
            for (final h in resume) result(h),
            heading('Today’s classes'),
            if (classes.isEmpty) blank('No classes today.'),
            for (final k in classes) record(k),
            heading('Due dates'),
            if (due.isEmpty) blank('No outstanding deadlines.'),
          ],
        );
      },
    );
  }
}
