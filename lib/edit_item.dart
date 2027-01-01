part of 'shelf.dart';

Future<String?> parentPicker(
  BuildContext context,
  Outline doc,
  String? key,
  String parent,
) {
  final options = doc.parentsFor(key).toList();
  return showDialog<String>(
    context: context,
    builder: (c) {
      String query = '';
      return StatefulBuilder(
        builder: (ctx, update) {
          final candidates = options
              .where(
                (o) =>
                    o == doc.id ||
                    doc.label(o).toLowerCase().contains(query.toLowerCase()),
              )
              .toList();
          return AlertDialog(
            insetPadding: const EdgeInsets.all(16),
            title: const Text('Place under'),
            content: SizedBox(
              width: 440,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Find a heading',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => update(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: candidates.length,
                      itemBuilder: (_, i) {
                        final k = candidates[i];
                        return ListTile(
                          contentPadding: EdgeInsets.only(
                            left: doc.depth(k) * 13.0,
                            right: 4,
                          ),
                          title: Text(k == doc.id ? 'Top level' : doc.label(k)),
                          subtitle: Text(doc.level(doc.depth(k))),
                          trailing: k == parent
                              ? const Icon(Icons.check)
                              : null,
                          onTap: () => Navigator.pop(c, k),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<Outline?> itemDialog(
  BuildContext context,
  Outline doc, {
  String? key,
  required String under,
}) {
  final row = doc.rows[key];
  var title = row?['title'] ?? '',
      number = row?['number'] ?? '',
      page = row?['page'] ?? '',
      parent = under;
  bool unclear = row?['unclear'] == '1';
  return showDialog<Outline>(
    context: context,
    barrierDismissible: false,
    builder: (c) => StatefulBuilder(
      builder: (ctx, update) {
        final label = doc.level(doc.depth(parent) + 1);
        void save() {
          final result = key == null
              ? doc.add(
                  parent,
                  title.trim(),
                  number: number.trim(),
                  page: page.trim(),
                  unclear: unclear,
                )
              : doc.change(key, {
                  'parent': parent,
                  if (parent != under) 'rank': '${doc.nextRank(parent)}',
                  'title': title.trim(),
                  'number': number.trim(),
                  'page': page.trim(),
                  'unclear': unclear ? '1' : '0',
                });
          Navigator.pop(c, result);
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(16),
          title: Text('${key == null ? "Add" : "Edit"} ${label.toLowerCase()}'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    parent == doc.id ? 'Top level' : doc.label(parent),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: const Text('Place under'),
                  trailing: const Icon(Icons.unfold_more_rounded),
                  onTap: () async {
                    final selected = await parentPicker(c, doc, key, parent);
                    if (selected != null && ctx.mounted) {
                      update(() => parent = selected);
                    }
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autofocus: key == null,
                  initialValue: title,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Title'),
                  onChanged: (v) => update(() => title = v),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: number,
                        decoration: const InputDecoration(
                          labelText: 'Number',
                          hintText: 'As printed',
                        ),
                        onChanged: (v) => number = v,
                      ),
                    ),
                    if (doc.book) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          initialValue: page,
                          decoration: const InputDecoration(
                            labelText: 'Page',
                            hintText: 'e.g. xiv',
                          ),
                          onChanged: (v) => page = v,
                        ),
                      ),
                    ],
                  ],
                ),
                if (doc.book)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: unclear,
                    title: const Text('Mark as unclear'),
                    onChanged: (v) => update(() => unclear = v!),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: title.trim().isEmpty && !unclear ? null : save,
              child: Text(key == null ? 'Add' : 'Save'),
            ),
          ],
        );
      },
    ),
  );
}
