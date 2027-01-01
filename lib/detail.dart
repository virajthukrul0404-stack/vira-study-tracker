part of 'main.dart';

extension _Details on _HomeState {
  Widget detailView(Playlist p, bool compact) {
    final live = lectures.where((l) => !l.archived);
    final done = live.where((l) => l.completed != null).length;
    final filtered = lectures
        .where((l) => focusedItem == null || l.video.itemId == focusedItem)
        .where(
          (l) => switch (filter) {
            1 => !l.archived && l.completed == null,
            2 => !l.archived && l.completed != null,
            3 => l.archived,
            _ => !l.archived,
          },
        )
        .toList();
    final filters = [
      'All',
      'To do',
      'Done',
      if (lectures.length > p.total || filter == 3) 'Archive',
    ];
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back to playlists',
              onPressed: () => navigate(1),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            if (!compact)
              Text('Playlists', style: type(14, color: context.muted)),
            const Spacer(),
            IconButton(
              tooltip: 'Playlist notes',
              onPressed: () => note(p),
              icon: Icon(
                p.notes.isEmpty
                    ? Icons.sticky_note_2_outlined
                    : Icons.sticky_note_2,
              ),
            ),
            IconButton(
              tooltip: p.locked ? 'Unlock playlist' : 'Lock playlist',
              onPressed: () => toggleLock(p),
              icon: Icon(p.locked ? Icons.lock : Icons.lock_open_rounded),
            ),
            IconButton(
              tooltip: 'Refresh playlist',
              onPressed: p.locked ? null : () => importPlaylist(p.id),
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: 'Remove playlist',
              onPressed: p.locked ? null : () => remove(p),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: CustomScrollView(
            controller: scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.title,
                      style: type(
                        compact ? 23 : 30,
                        weight: FontWeight.w800,
                        spacing: -.7,
                      ),
                    ),
                    if (courseFor(p.title)?.reverse == true)
                      const Text(
                        'Study order · bottom to top of the original import. Original lecture numbers are preserved.',
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$done of ${p.total} lectures',
                            style: type(14, color: context.muted),
                          ),
                        ),
                        Text(
                          percent(done, p.total),
                          style: type(16, weight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    bar(done, p.total),
                    const SizedBox(height: 14),
                    if (focusedItem != null)
                      TextButton.icon(
                        onPressed: () => changeFilter(filter),
                        icon: const Icon(Icons.list),
                        label: const Text('Show full list'),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (int i = 0; i < filters.length; i++)
                          TextButton(
                            onPressed: () => changeFilter(i),
                            style: TextButton.styleFrom(
                              backgroundColor: filter == i
                                  ? context.cs.secondaryContainer
                                  : null,
                              foregroundColor: filter == i
                                  ? context.cs.primary
                                  : context.muted,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Text(filters[i]),
                          ),
                      ],
                    ),
                    if (filter == 3)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Removed from YouTube · excluded from progress',
                          style: type(13, color: context.muted),
                        ),
                      ),
                    const SizedBox(height: 12),
                    const Divider(),
                    if (filtered.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Text(
                            filter == 1
                                ? 'No lectures left to do.'
                                : filter == 2
                                ? 'No completed lectures yet.'
                                : 'No lectures here.',
                            style: type(15, color: context.muted),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (_, i) => lecture(p, filtered[i], compact),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 80)),
            ],
          ),
        ),
      ],
    );
  }

  Widget lecture(Playlist p, Lecture l, bool compact) {
    final v = l.video;
    final completed = l.completed != null;
    final width = MediaQuery.sizeOf(context).width;
    final date = l.completed == null
        ? ''
        : MaterialLocalizations.of(
            context,
          ).formatShortDate(DateTime.parse(l.completed!));
    return Column(
      key: ValueKey(v.itemId),
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => watch(p, l),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      Preview(v.image, compact ? (width < 370 ? 60 : 82) : 112),
                      SizedBox(width: compact ? 10 : 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lecture ${v.number}${completed ? '  ·  $date' : ''}',
                              style: type(12, color: context.muted),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              v.title,
                              style:
                                  type(
                                    compact ? 14 : 16,
                                    color: completed
                                        ? context.muted
                                        : context.ink,
                                    weight: FontWeight.w700,
                                  ).copyWith(
                                    decoration: completed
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
            IconButton(
              tooltip: 'Lecture ${v.number} notes',
              onPressed: () => note(p, l),
              icon: Icon(
                l.notes.isEmpty ? Icons.notes_outlined : Icons.sticky_note_2,
                size: 19,
                color: l.notes.isEmpty ? context.muted : context.ink,
              ),
            ),
            Semantics(
              checked: completed,
              child: IconButton(
                tooltip: p.locked
                    ? 'Playlist locked'
                    : completed
                    ? 'Mark incomplete'
                    : 'Mark complete',
                onPressed: p.locked ? null : () => toggle(p, l),
                icon: Icon(
                  completed
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked_rounded,
                  size: 26,
                  color: completed ? context.cs.secondary : context.muted,
                ),
              ),
            ),
          ],
        ),
        const Divider(),
      ],
    );
  }
}
