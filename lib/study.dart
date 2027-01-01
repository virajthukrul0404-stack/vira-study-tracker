part of 'main.dart';

extension _Study on _HomeState {
  Widget libraryView(bool compact) {
    if (lists.isEmpty) {
      return LayoutBuilder(
        builder: (context, bounds) {
          final small = bounds.maxWidth < 680;
          final art = CustomPaint(
            size: Size(small ? 210 : 316, small ? 156 : 230),
            painter: StackArt(context.ink, context.cs.surfaceContainer),
          );
          final intro = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: small
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(
                'Add your first playlist',
                textAlign: small ? TextAlign.center : TextAlign.start,
                style: type(
                  small ? 23 : 28,
                  weight: FontWeight.w800,
                  spacing: -.85,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Turn a YouTube playlist into a checklist. Track each lecture and keep your notes in one place.',
                textAlign: small ? TextAlign.center : TextAlign.start,
                style: type(15, color: context.muted, weight: FontWeight.w500),
              ),
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: () => importPlaylist(),
                icon: const Icon(Icons.add_rounded, size: 21),
                label: const Text('Add playlist'),
              ),
            ],
          );
          return ListView(
            children: [
              SizedBox(height: small ? 22 : 34),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: small ? 22 : 44,
                  vertical: small ? 30 : 54,
                ),
                decoration: context.panel(22),
                child: small
                    ? Column(children: [art, const SizedBox(height: 16), intro])
                    : Row(
                        children: [
                          Expanded(
                            flex: 6,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 380),
                              child: intro,
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: Center(child: FittedBox(child: art)),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: small ? Alignment.center : Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: settings,
                  icon: Icon(
                    Icons.key_outlined,
                    size: 19,
                    color: context.muted,
                  ),
                  label: Text(
                    'Set up YouTube API key',
                    style: type(14, color: context.muted),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          );
        },
      );
    }
    final total = lists.fold<int>(0, (t, p) => t + p.total);
    final ordered = sortShelf(lists, shelfOrder);
    final done = lists.fold<int>(0, (t, p) => t + p.done);
    return ListView.builder(
      key: ValueKey(shelfOrder),
      padding: const EdgeInsets.only(top: 8, bottom: 30),
      itemCount: lists.length + 1,
      itemBuilder: (c, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  shelfOrder.label,
                  style: type(13, color: context.muted),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    Text(
                      '${lists.length} playlist${lists.length == 1 ? '' : 's'}',
                      style: type(16, weight: FontWeight.w800),
                    ),
                    Text(
                      '$done / $total lectures',
                      style: type(14, color: context.muted),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        final p = ordered[i - 1];
        final course = courseFor(p.title);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: context.cs.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: context.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                changeFilter(0);
                reload(p.id);
              },
              child: Padding(
                padding: EdgeInsets.all(compact ? 14 : 20),
                child: Row(
                  children: [
                    Preview(p.cover, compact ? 80 : 144),
                    SizedBox(width: compact ? 14 : 24),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (course != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text(
                                shelfOrder == ShelfOrder.published
                                    ? (course.rating.isEmpty
                                          ? 'No verified score'
                                          : 'Class Central · ${course.rating}')
                                    : shelfOrder == ShelfOrder.recommended
                                    ? '#${course.rank} · ${course.role} · ${course.confidence} confidence'
                                    : course.primary
                                    ? 'Step ${course.step} · ${course.label}'
                                    : course.role,
                                style: type(12, color: context.muted),
                              ),
                            ),
                          Text(
                            p.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: type(
                              compact ? 15 : 18,
                              weight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (p.locked) ...[
                                const Icon(Icons.lock_outline, size: 15),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: Text(
                                  '${p.done} / ${p.total} · ${p.total - p.done} left',
                                  style: type(13, color: context.muted),
                                ),
                              ),
                              Text(percent(p.done, p.total), style: type(13)),
                            ],
                          ),
                          const SizedBox(height: 7),
                          bar(p.done, p.total),
                        ],
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 24),
                      const Icon(Icons.chevron_right_rounded),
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

  Widget bar(int done, int total) => LinearProgressIndicator(
    value: fraction(done, total),
    backgroundColor: context.line,
    color: context.cs.secondary,
    minHeight: 5,
    borderRadius: BorderRadius.circular(8),
  );
}
