part of 'shelf.dart';

class Reader extends StatefulWidget {
  final Library db;
  final Outline initial;
  final List<ScanPage>? photos;
  final Outline? baseline;
  final String? target;
  const Reader(
    this.db,
    this.initial, {
    this.photos,
    this.baseline,
    this.target,
    super.key,
  });
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  late Outline doc = widget.initial;
  late String? target = widget.target;
  Outline? previous;
  late final closed = <String>{
    if (!draft)
      for (final k in widget.initial.below(widget.initial.id))
        if (widget.initial.below(k).isNotEmpty) k,
  };
  final controller = ScrollController();
  bool onlyUnclear = false, checked = false, saving = false;
  bool get draft => widget.photos != null;
  bool get locked => doc.locked || saving;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<bool> apply(Outline next, String text, {bool undo = false}) async {
    if (!mounted || saving || identical(next, doc)) return false;
    final old = doc;
    setState(() => saving = true);
    try {
      if (!draft) await widget.db.saveOutline(old, next);
      if (!mounted) return false;
      setState(() {
        doc = next;
        previous = undo ? null : old;
        if (doc.flagged == 0) onlyUnclear = false;
        checked = false;
      });
      if (!doc.removed) {
        if (undo) {
          ScaffoldMessenger.of(context).removeCurrentSnackBar();
        } else if (!draft) {
          message(context, text, () async {
            if (mounted && doc == next) await reverse();
          });
        }
      }
      return true;
    } catch (e) {
      if (mounted) message(context, explain(e));
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> reverse() async {
    if (previous != null) {
      await apply(doc.undoTo(previous!), 'Undone', undo: true);
    }
  }

  Future<void> edit({String? key, String? parent}) async {
    if (locked) return;
    final under = parent ?? doc.rows[key]!['parent']!;
    final edited = await itemDialog(context, doc, key: key, under: under);
    if (edited == null || !mounted) return;
    closed.remove(under);
    await apply(edited, key == null ? 'Added to outline' : 'Changes saved');
  }

  Future<void> note(String key) async {
    final notes = doc.rows[key]!['notes']!;
    final value = await editNote(
      context,
      notes,
      doc.locked,
      '${doc.level(doc.depth(key))} notes',
    );
    if (value == null || value == notes || !mounted) return;
    await apply(doc.change(key, {'notes': value}), 'Notes saved');
  }

  Future<void> action(String key, String act) async {
    final root = key == doc.id;
    final kind = doc.level(doc.depth(key)).toLowerCase();
    switch (act) {
      case 'notes':
        await note(key);
      case 'add':
        await edit(parent: key);
      case 'edit':
        if (root) {
          final title = await nameDialog(context, doc.book, doc.title);
          if (title != null && mounted) {
            await apply(doc.change(key, {'title': title}), 'Name updated');
          }
        } else {
          await edit(key: key);
        }
      case 'up':
      case 'down':
        await apply(doc.move(key, act == 'up' ? -1 : 1), 'Order updated');
      case 'remove':
        final n = doc.descend(key).length;
        if (!await confirm(
              context,
              'Remove $kind?',
              n == 0
                  ? 'Remove “${doc.label(key)}”?'
                  : 'This also hides $n nested items. You can undo this change.',
              'Remove',
            ) ||
            !mounted) {
          return;
        }
        if (await apply(doc.change(key, {'deleted': '1'}), 'Item removed') &&
            root &&
            mounted) {
          Navigator.pop(context, doc);
        }
      case 'photo':
        final i = int.parse(doc.rows[key]!['source']!);
        await previewPage(context, widget.photos![i - 1], i);
    }
  }

  Future<void> scan({bool paste = false}) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final result = paste
        ? await pasteContents(context)
        : await Navigator.push<PagesResult>(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  Scanner<Line>(doc.title, (api, page) => api.extract(page)),
            ),
          );
    if (result == null || !mounted) return;
    final pending = appendPages(doc, result.pages);
    final edited = await Navigator.push<Outline>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            Reader(widget.db, pending, photos: result.photos, baseline: doc),
      ),
    );
    if (edited == null || !mounted) return;
    setState(() {
      previous = doc;
      doc = edited;
      onlyUnclear = false;
    });
    message(context, 'Contents saved', () async {
      if (mounted && doc == edited) await reverse();
    });
  }

  Future<void> commitDraft() async {
    if (saving || !checked) return;
    setState(() => saving = true);
    try {
      await widget.db.saveOutline(widget.baseline!, doc);
      if (mounted) Navigator.pop(context, doc);
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        message(context, explain(e));
      }
    }
  }

  Future<void> leave() async {
    if (saving) return;
    if (draft &&
        !await confirm(
          context,
          'Discard this draft?',
          'Your saved outline stays unchanged.',
          'Discard',
        )) {
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      Navigator.pop(context);
    }
  }

  bool scanned(String key) =>
      draft &&
      widget.photos!.isNotEmpty &&
      widget.baseline?.rows.containsKey(key) == false &&
      doc.rows[key]!['source'] != '';
  Widget menu(String key) {
    final root = key == doc.id;
    final level = doc.depth(key);
    final siblings = root
        ? const <String>[]
        : doc.below(doc.rows[key]!['parent']!);
    PopupMenuItem<String> item(String id, String text, IconData icon) =>
        PopupMenuItem(
          value: id,
          height: 50,
          child: Row(
            children: [
              Icon(icon, size: 19),
              const SizedBox(width: 14),
              Text(text),
            ],
          ),
        );
    return PopupMenuButton<String>(
      tooltip: root ? 'Outline options' : 'Item options',
      onSelected: (v) => action(key, v),
      itemBuilder: (_) => [
        if (scanned(key))
          item('photo', 'View source photo', Icons.photo_outlined),
        if (!locked && !root && level < doc.maxDepth)
          item('add', 'Add ${doc.level(level + 1).toLowerCase()}', Icons.add),
        if (!locked)
          item('edit', root ? 'Rename' : 'Edit', Icons.edit_outlined),
        item('notes', 'Notes', Icons.sticky_note_2_outlined),
        if (!locked && siblings.isNotEmpty && siblings.first != key)
          item('up', 'Move up', Icons.arrow_upward),
        if (!locked && siblings.isNotEmpty && siblings.last != key)
          item('down', 'Move down', Icons.arrow_downward),
        if (!locked && !(root && draft))
          item('remove', 'Remove', Icons.delete_outline),
      ],
    );
  }

  Widget row(String key, bool small) {
    final r = doc.rows[key]!, level = doc.depth(key);
    final group = doc.below(key).isNotEmpty;
    final done = !group && doc.finished(key);
    final flags = [
      doc.level(level),
      if (r['page'] != '') 'p. ${r['page']}',
      if (r['unclear'] == '1') 'Unclear',
      if (scanned(key)) 'Photo ${r['source']}',
      if (r['notes'] != '') 'Note',
      if (done) r['completed']!,
    ];
    void fold() => setState(() {
      if (!closed.add(key)) closed.remove(key);
    });
    void select() {
      if (group && !onlyUnclear) {
        fold();
        return;
      }
      if (locked) {
        note(key);
        return;
      }
      edit(key: key);
    }

    return Column(
      key: ValueKey(key),
      children: [
        Padding(
          padding: EdgeInsets.only(left: (level - 1) * (small ? 20.0 : 32.0)),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: select,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: level == 1
                          ? 17
                          : level == 2
                          ? 12
                          : 9,
                    ),
                    child: Row(
                      children: [
                        if (group && !onlyUnclear) ...[
                          Icon(
                            closed.contains(key)
                                ? Icons.chevron_right
                                : Icons.keyboard_arrow_down,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                        ] else ...[
                          SizedBox(
                            width: 20,
                            child: Icon(
                              level == 3 ? Icons.remove : Icons.circle,
                              size: level == 3 ? 14 : 5,
                              color: context.muted,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                flags.join('  ·  '),
                                style: type(
                                  12,
                                  color: r['unclear'] == '1'
                                      ? context.ink
                                      : context.muted,
                                  weight: r['unclear'] == '1'
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                doc.label(key),
                                style:
                                    type(
                                      level == 1
                                          ? 21
                                          : level == 2
                                          ? 17
                                          : 14,
                                      color: done ? context.muted : context.ink,
                                      weight: level == 1
                                          ? FontWeight.w800
                                          : level == 2
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ).copyWith(
                                      decoration: done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (draft && scanned(key))
                IconButton(
                  tooltip: 'View photo',
                  onPressed: () => action(key, 'photo'),
                  icon: const Icon(Icons.photo_outlined, size: 19),
                ),
              if (!small && !locked && level < doc.maxDepth)
                IconButton(
                  tooltip: 'Add ${doc.level(level + 1).toLowerCase()}',
                  onPressed: () => edit(parent: key),
                  icon: const Icon(Icons.add),
                ),
              if (!small)
                IconButton(
                  tooltip: 'Edit notes',
                  onPressed: () => note(key),
                  icon: Icon(
                    r['notes'] == '' ? Icons.notes : Icons.sticky_note_2,
                    size: 19,
                  ),
                ),
              menu(key),
              if (!draft && !group)
                IconButton(
                  tooltip: doc.locked
                      ? 'Locked'
                      : done
                      ? 'Mark incomplete'
                      : 'Mark complete',
                  onPressed: locked
                      ? null
                      : () => apply(
                          doc.change(key, {
                            'completed': done ? '' : localDay(DateTime.now()),
                          }),
                          done ? 'Marked incomplete' : 'Marked complete',
                        ),
                  icon: Icon(
                    done
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked_rounded,
                    size: 25,
                    color: done ? context.cs.secondary : context.muted,
                  ),
                ),
              if (!draft && group)
                SizedBox(
                  width: 48,
                  child: Center(
                    child: Text(
                      '${doc.below(key).length}',
                      style: type(13, color: context.muted),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Divider(indent: (level - 1) * (small ? 20.0 : 32.0)),
      ],
    );
  }

  Iterable<String> items(String parent) sync* {
    for (final key in doc.below(parent)) {
      yield key;
      if (!closed.contains(key)) yield* items(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width < 650;
    final list = target != null && doc.visible.contains(target) && !onlyUnclear
        ? <String>[target!, ...items(target!)]
        : onlyUnclear
        ? doc.visible.where((k) => doc.rows[k]!['unclear'] == '1').toList()
        : items(doc.id).toList();
    return PopScope(
      canPop: !draft && !saving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && draft) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: leave,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(
            draft
                ? 'Review'
                : doc.book
                ? 'Books'
                : 'Syllabus',
            style: type(18, weight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Undo last change',
              onPressed: previous == null || saving ? null : reverse,
              icon: const Icon(Icons.undo_rounded),
            ),
            if (!draft)
              IconButton(
                tooltip: doc.locked ? 'Unlock' : 'Lock',
                onPressed: saving
                    ? null
                    : () => apply(
                        doc.change(doc.id, {'locked': doc.locked ? '0' : '1'}),
                        doc.locked ? 'Unlocked' : 'Locked',
                      ),
                icon: Icon(doc.locked ? Icons.lock : Icons.lock_open_outlined),
              ),
            menu(doc.id),
            const SizedBox(width: 6),
          ],
        ),
        bottomNavigationBar: !draft
            ? null
            : SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(
                                  'I checked the entries',
                                  style: type(13),
                                ),
                                value: checked,
                                onChanged: saving
                                    ? null
                                    : (v) => setState(() => checked = v!),
                              ),
                            ),
                            FilledButton(
                              onPressed: checked && !saving
                                  ? commitDraft
                                  : null,
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: small ? 18 : 38),
                child: CustomScrollView(
                  controller: controller,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 18),
                          Text(
                            doc.title,
                            style: type(
                              small ? 25 : 32,
                              weight: FontWeight.w800,
                              spacing: -.7,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (!draft) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${doc.done} of ${doc.leaves.length} done',
                                    style: type(14, color: context.muted),
                                  ),
                                ),
                                Text(
                                  percent(doc.done, doc.leaves.length),
                                  style: type(16, weight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _progress(context, doc),
                          ] else ...[
                            Text(
                              widget.photos!.isEmpty
                                  ? 'Check the new entries against your book. Use the item menu to edit, move or remove a line.'
                                  : 'Check each new entry against the photos before saving. Tap a photo to zoom. Use the item menu to edit, move or remove a line.',
                              style: type(14, color: context.muted),
                            ),
                            const SizedBox(height: 10),
                            if (widget.photos!.isNotEmpty)
                              SizedBox(
                                height: 68,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: widget.photos!.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (_, i) => InkWell(
                                    onTap: () => previewPage(
                                      context,
                                      widget.photos![i],
                                      i + 1,
                                    ),
                                    child: Container(
                                      decoration: context.panel(10),
                                      padding: const EdgeInsets.all(7),
                                      child: Row(
                                        children: [
                                          Image.memory(
                                            widget.photos![i].bytes,
                                            width: 38,
                                            cacheWidth: 94,
                                            fit: BoxFit.cover,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            'Photo ${i + 1}',
                                            style: type(13),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (!onlyUnclear &&
                                  doc
                                      .below(doc.id)
                                      .any((k) => doc.below(k).isNotEmpty))
                                TextButton.icon(
                                  onPressed: () => setState(() {
                                    if (closed.isNotEmpty) {
                                      closed.clear();
                                    } else {
                                      closed.addAll(
                                        doc
                                            .below(doc.id)
                                            .where(
                                              (k) => doc.below(k).isNotEmpty,
                                            ),
                                      );
                                    }
                                  }),
                                  icon: Icon(
                                    closed.isEmpty
                                        ? Icons.unfold_less
                                        : Icons.unfold_more,
                                    size: 18,
                                  ),
                                  label: Text(
                                    closed.isEmpty
                                        ? 'Collapse all'
                                        : 'Expand all',
                                  ),
                                ),
                              if (doc.book && !locked && !draft)
                                FilledButton.icon(
                                  onPressed: () => scan(paste: true),
                                  icon: const Icon(
                                    Icons.content_paste,
                                    size: 18,
                                  ),
                                  label: const Text('Paste from Gemini'),
                                ),
                              if (doc.book && !locked && !draft)
                                TextButton.icon(
                                  onPressed: () => scan(),
                                  icon: const Icon(
                                    Icons.document_scanner_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Scan contents'),
                                ),
                              if (!locked)
                                TextButton.icon(
                                  onPressed: () => edit(parent: doc.id),
                                  icon: const Icon(Icons.add, size: 20),
                                  label: Text(
                                    doc.book ? 'Add chapter' : 'Add unit',
                                  ),
                                ),
                              if (target != null)
                                TextButton.icon(
                                  onPressed: () => setState(() {
                                    target = null;
                                    onlyUnclear = false;
                                  }),
                                  icon: const Icon(Icons.list),
                                  label: const Text('Full outline'),
                                ),
                              if (doc.flagged > 0 || onlyUnclear)
                                TextButton.icon(
                                  onPressed: () => setState(
                                    () => onlyUnclear = !onlyUnclear,
                                  ),
                                  icon: const Icon(
                                    Icons.help_outline_rounded,
                                    size: 19,
                                  ),
                                  label: Text(
                                    onlyUnclear
                                        ? 'Show all'
                                        : '${doc.flagged} unclear',
                                  ),
                                ),
                              if (!draft)
                                TextButton.icon(
                                  onPressed: () => note(doc.id),
                                  icon: Icon(
                                    doc.rows[doc.id]!['notes'] == ''
                                        ? Icons.sticky_note_2_outlined
                                        : Icons.sticky_note_2,
                                    size: 18,
                                  ),
                                  label: const Text('Notes'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Divider(),
                          if (list.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 36),
                              child: Text(
                                doc.locked
                                    ? 'Unlock to add items.'
                                    : doc.book
                                    ? 'Paste a contents list, scan pages or add a chapter.'
                                    : 'Add a unit, then use its menu to add topics.',
                                textAlign: TextAlign.center,
                                style: type(14, color: context.muted),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) => row(list[i], small),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 90)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
