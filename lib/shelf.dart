import 'dart:math' as math;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'library.dart';
import 'outline.dart';
import 'style.dart';
import 'extract.dart';
import 'dialogs.dart';
import 'scanner.dart';
part 'reader.dart';
part 'paste.dart';
part 'edit_item.dart';

Future<String?> nameDialog(BuildContext context, bool book, [String? initial]) {
  var text = initial ?? '';
  final noun = book ? 'book' : 'subject';
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (c, update) {
        void submit() {
          if (text.trim().isNotEmpty) Navigator.pop(ctx, text.trim());
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(16),
          title: Text('${initial == null ? "Add" : "Rename"} $noun'),
          content: SizedBox(
            width: 410,
            child: TextFormField(
              autofocus: true,
              initialValue: text,
              onChanged: (v) => update(() => text = v),
              onFieldSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: book ? 'Book name' : 'Subject name',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: text.trim().isEmpty ? null : submit,
              child: Text(initial == null ? 'Create' : 'Save'),
            ),
          ],
        );
      },
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        title: Text(title),
        content: SizedBox(width: 410, child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

void message(BuildContext c, String text, [Future<void> Function()? undo]) {
  if (!c.mounted) return;
  final messenger = ScaffoldMessenger.of(c);
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      width: MediaQuery.sizeOf(c).width > 640 ? 420 : null,
      content: Text(text),
      duration: const Duration(seconds: 5),
      action: undo == null
          ? null
          : SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await undo();
                } catch (e) {
                  if (c.mounted) message(c, explain(e));
                }
              },
            ),
    ),
  );
}

class Shelf extends StatefulWidget {
  final Library db;
  final bool books;
  const Shelf(this.db, this.books, {super.key});
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  bool get books => widget.books;
  List<Outline>? docs;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await widget.db.outlines(books);
      if (mounted) {
        setState(() {
          docs = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              'Could not load this section. Check device storage and retry.',
        );
      }
    }
  }

  Future<void> create() async {
    final name = await nameDialog(context, books);
    if (name == null || !mounted) return;
    final o = Outline.create(books, name);
    try {
      await widget.db.saveOutline(null, o);
      if (mounted) await open(o);
    } catch (e) {
      if (mounted) message(context, explain(e));
    }
  }

  Future<void> open(Outline o) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final removed = await Navigator.push<Outline>(
      context,
      MaterialPageRoute(builder: (_) => Reader(widget.db, o)),
    );
    if (!mounted) return;
    await load();
    if (removed != null && mounted) {
      message(context, '${removed.kind} removed', () async {
        await widget.db.saveOutline(
          removed,
          removed.change(removed.id, {'deleted': '0'}),
        );
        await load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
        child: TextButton(onPressed: load, child: Text('$error Retry')),
      );
    }
    final all = docs;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final small = MediaQuery.sizeOf(context).width < 680;
    final add = FilledButton.icon(
      onPressed: create,
      icon: const Icon(Icons.add),
      label: Text(books ? 'Add book' : 'Add subject'),
    );
    if (all.isEmpty) {
      return LayoutBuilder(
        builder: (c, box) {
          final narrow = box.maxWidth < 660;
          final art = CustomPaint(
            size: Size(narrow ? 214 : 270, narrow ? 146 : 200),
            painter: _Paper(books, context.ink, context.cs.surfaceContainer),
          );
          final intro = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: narrow
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(
                books ? 'Start your bookshelf' : 'Build your syllabus',
                textAlign: narrow ? TextAlign.center : TextAlign.left,
                style: type(
                  narrow ? 24 : 28,
                  weight: FontWeight.w800,
                  spacing: -.9,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                books
                    ? 'Scan the contents pages or add chapters by hand. Keep your place down to the subtopic.'
                    : 'Add a subject, organize its units and tick off topics as you study.',
                textAlign: narrow ? TextAlign.center : TextAlign.left,
                style: type(15, color: context.muted, weight: FontWeight.w500),
              ),
              const SizedBox(height: 26),
              add,
            ],
          );
          return ListView(
            padding: EdgeInsets.symmetric(vertical: narrow ? 22 : 34),
            children: [
              Container(
                decoration: context.panel(22),
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 20 : 44,
                  vertical: narrow ? 30 : 54,
                ),
                child: narrow
                    ? Column(children: [art, const SizedBox(height: 20), intro])
                    : Row(
                        children: [
                          Expanded(flex: 6, child: intro),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: Center(child: FittedBox(child: art)),
                          ),
                        ],
                      ),
              ),
              if (books)
                Align(
                  alignment: narrow ? Alignment.center : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextButton.icon(
                      onPressed: () => geminiSettings(context),
                      icon: Icon(
                        Icons.key_outlined,
                        color: context.muted,
                        size: 19,
                      ),
                      label: Text(
                        'Set up Gemini API key',
                        style: type(14, color: context.muted),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 22),
      itemCount: all.length + 1,
      itemBuilder: (c, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${all.length} ${books ? "book" : "subject"}${all.length == 1 ? "" : "s"}',
                    style: type(17, weight: FontWeight.w800),
                  ),
                ),
                add,
              ],
            ),
          );
        }
        final doc = all[i - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: context.cs.surfaceContainer,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: context.line),
            ),
            child: InkWell(
              onTap: () => open(doc),
              child: Padding(
                padding: EdgeInsets.all(small ? 16 : 22),
                child: Row(
                  children: [
                    Container(
                      width: small ? 48 : 62,
                      height: small ? 65 : 76,
                      decoration: BoxDecoration(
                        color: context.line,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        books
                            ? Icons.auto_stories_outlined
                            : Icons.account_tree_outlined,
                        size: 26,
                      ),
                    ),
                    SizedBox(width: small ? 16 : 24),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  doc.title,
                                  style: type(
                                    small ? 16 : 19,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (doc.locked)
                                const Icon(Icons.lock_outline, size: 18),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${doc.done} of ${doc.leaves.length} done${doc.flagged == 0 ? "" : " · ${doc.flagged} unclear"}',
                                  style: type(13, color: context.muted),
                                ),
                              ),
                              Text(
                                percent(doc.done, doc.leaves.length),
                                style: type(13),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _progress(context, doc),
                        ],
                      ),
                    ),
                    if (!small) ...[
                      const SizedBox(width: 22),
                      const Icon(Icons.chevron_right),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

Widget _progress(BuildContext c, Outline doc) => LinearProgressIndicator(
  value: fraction(doc.done, doc.leaves.length),
  color: c.cs.secondary,
  backgroundColor: c.line,
  minHeight: 5,
  borderRadius: BorderRadius.circular(8),
);

class _Paper extends CustomPainter {
  final bool book;
  final Color fg, bg;
  _Paper(this.book, this.fg, this.bg);
  @override
  void paint(Canvas c, Size s) {
    final pen = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final fill = Paint()..color = bg;
    c.translate(s.width / 2, s.height / 2);
    final scale = math.min(s.width / 260, s.height / 200);
    c.scale(scale, scale);
    if (book) {
      for (final side in [-1.0, 1.0]) {
        c.save();
        c.scale(side, 1);
        for (int i = 0; i < 10; i++) {
          final x = 120.0 - i * 4.4, y = -54.0 - i * 4;
          final page = Path()
            ..moveTo(0, -50)
            ..quadraticBezierTo(45, y - 15, x, y)
            ..lineTo(x, y + 131)
            ..quadraticBezierTo(47, y + 115, 0, 86)
            ..close();
          c.drawPath(page, fill);
          c.drawPath(page, pen);
        }
        c.restore();
      }
      c.drawLine(const Offset(0, -50), const Offset(0, 86), pen);
    } else {
      c.rotate(-.13);
      for (int i = 5; i >= 0; i--) {
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(-85 + i * 7, -82 + i * 3, 136, 160),
          const Radius.circular(12),
        );
        c.drawRRect(rect, fill);
        c.drawRRect(rect, pen);
      }
      for (int i = 0; i < 4; i++) {
        final y = -40.0 + i * 28;
        c.drawCircle(Offset(-60, y), 6, pen);
        c.drawLine(Offset(-42, y), Offset(30 - i % 2 * 20, y), pen);
        if (i < 2) c.drawCircle(Offset(-60, y), 4, Paint()..color = fg);
      }
    }
  }

  @override
  bool shouldRepaint(_Paper old) => old.book != book || old.fg != fg;
}
