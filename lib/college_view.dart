import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'college_import.dart';
import 'dialogs.dart';
import 'library.dart';
import 'record_form.dart';
import 'scanner.dart';
import 'snapshot.dart';
import 'style.dart';

class CollegeImportPage extends StatefulWidget {
  final Library db;
  final String kind;
  final Rows before;
  const CollegeImportPage(this.db, this.kind, this.before, {super.key});
  @override
  State<CollegeImportPage> createState() => _CollegeImportState();
}

class _CollegeImportState extends State<CollegeImportPage> {
  String get kind => widget.kind;
  String get title => collegeSections[kind]!;
  String raw = '';
  String? error;
  bool copied = false, showPrompt = false;

  Future<void> copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: collegePrompt(kind)));
      if (mounted) setState(() => copied = true);
    } catch (_) {
      if (mounted) setState(() => showPrompt = true);
    }
  }

  Future<void> review(ScanResult<Values> source) async {
    final result = await Navigator.push<Rows>(
      context,
      MaterialPageRoute(
        builder: (_) => _Review(widget.db, kind, source, widget.before),
      ),
    );
    if (mounted && result != null) Navigator.pop(context, result);
  }

  Future<void> scan() async {
    final result = await Navigator.push<ScanResult<Values>>(
      context,
      MaterialPageRoute(
        builder: (_) => Scanner<Values>(
          title,
          (api, page) => scanCollege(api, page, kind),
          college: true,
        ),
      ),
    );
    if (mounted && result != null) await review(result);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Import ${title.toLowerCase()}')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 40),
            children: [
              Text(
                'Paste from Gemini',
                style: type(22, weight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Send the prompt with your document or photos in the Gemini app. Paste the whole reply here. No API key needed.',
                style: type(15, color: context.muted),
              ),
              if (kind == 'mark')
                const Text(
                  'Crop out other students’ results and personal details first.',
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: copy,
                  icon: Icon(copied ? Icons.check : Icons.copy, size: 18),
                  label: Text(copied ? 'Prompt copied' : 'Copy prompt'),
                ),
              ),
              if (showPrompt) SelectableText(collegePrompt(kind)),
              const SizedBox(height: 10),
              TextField(
                minLines: 4,
                maxLines: 9,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (v) {
                  raw = v;
                  if (error != null) setState(() => error = null);
                },
                decoration: InputDecoration(
                  labelText: 'Gemini reply',
                  hintText: '${collegeExamples[kind]}\nEND',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                error ??
                    '${collegeFields(kind).join(" | ")}\nFinish with END on its own line.',
                style: type(
                  13,
                  color: error == null ? context.muted : context.ink,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  try {
                    final rows = parseCollege(raw, kind);
                    review((photos: const [], pages: [rows]));
                  } on FormatException catch (e) {
                    setState(() => error = e.message);
                  }
                },
                child: const Text('Review'),
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 18),
              Text(
                'Scan inside VIRA',
                style: type(18, weight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose one or more photos. Direct extraction uses your Gemini API key.',
                style: type(14, color: context.muted),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: scan,
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: const Text('Scan photos'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Review extends StatefulWidget {
  final Library db;
  final String kind;
  final ScanResult<Values> source;
  final Rows before;
  const _Review(this.db, this.kind, this.source, this.before);
  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  final rows = <Values>[];
  final pages = <int>[];
  final selected = <int>{};
  late final Set<String> existing;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    existing = existingCollege(widget.before.values, widget.kind);
    final seen = {...existing};
    for (var page = 0; page < widget.source.pages.length; page++) {
      for (final row in widget.source.pages[page]) {
        if (draftIssue(row) == null && seen.add(collegeIdentity(row))) {
          selected.add(rows.length);
        }
        rows.add(row);
        pages.add(page);
      }
    }
  }

  Future<void> edit(int i) async {
    Values? replacement;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EntryForm(rows[i], false, (v) async {
        replacement = v;
      }, draft: true),
    );
    if (!mounted || ok != true || replacement == null) return;
    setState(() {
      error = null;
      rows[i] = replacement!;
      selected.remove(i);
      final id = collegeIdentity(rows[i]);
      if (!existing.contains(id) &&
          !selected.any((j) => collegeIdentity(rows[j]) == id)) {
        selected.add(i);
      }
    });
  }

  Future<void> save() async {
    if (busy || selected.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await saveCollege(widget.db, widget.kind, [
        for (int i = 0; i < rows.length; i++)
          if (selected.contains(i)) rows[i],
      ]);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = explain(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final taken = {
      ...existing,
      for (final i in selected) collegeIdentity(rows[i]),
    };
    final photos = widget.source.photos;
    final fields = collegeFields(widget.kind);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Review ${collegeSections[widget.kind]!.toLowerCase()}'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: rows.length + 1,
                      itemBuilder: (c, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Text(
                              'Check every date and value. Tap a row to edit it. Only checked entries will be added. Existing records stay unchanged.',
                              style: type(14, color: context.muted),
                            ),
                          );
                        }
                        final i = index - 1,
                            row = rows[i],
                            page = pages[i],
                            chosen = selected.contains(i);
                        final identity = collegeIdentity(row);
                        final issue =
                            draftIssue(row) ??
                            (existing.contains(identity)
                                ? 'Already saved'
                                : !chosen && taken.contains(identity)
                                ? 'Duplicate in this batch'
                                : null);
                        return Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Checkbox(
                                  value: chosen,
                                  onChanged: busy || issue != null
                                      ? null
                                      : (value) => setState(() {
                                          error = null;
                                          if (value == true) {
                                            selected.add(i);
                                          } else {
                                            selected.remove(i);
                                          }
                                        }),
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: busy ? null : () => edit(i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            row['title']!.isEmpty
                                                ? 'Missing name'
                                                : row['title']!,
                                            style: type(
                                              16,
                                              weight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          for (final f in fields.skip(1))
                                            if (row[f]!.isNotEmpty)
                                              Text(
                                                '${f[0].toUpperCase()}${f.substring(1)} · ${row[f]}',
                                                style: type(
                                                  14,
                                                  color: context.muted,
                                                ),
                                              ),
                                          if (issue != null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 6,
                                              ),
                                              child: Text(
                                                issue,
                                                style: type(
                                                  14,
                                                  weight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          if (photos.isNotEmpty)
                                            TextButton.icon(
                                              onPressed: () => previewPage(
                                                c,
                                                photos[page],
                                                page + 1,
                                              ),
                                              icon: const Icon(
                                                Icons.image_outlined,
                                                size: 17,
                                              ),
                                              label: Text('Photo ${page + 1}'),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Edit row ${i + 1}',
                                  onPressed: busy ? null : () => edit(i),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                              ],
                            ),
                            const Divider(),
                          ],
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (error != null) Text(error!),
                        Text(
                          '${selected.length} of ${rows.length} selected · ${rows.length - selected.length} skipped',
                          style: type(14, color: context.muted),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: busy || selected.isEmpty ? null : save,
                          child: Text(busy ? 'Saving…' : 'Save selected'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
