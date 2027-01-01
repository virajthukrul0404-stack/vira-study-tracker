part of 'main.dart';

class GateGuide extends StatefulWidget {
  final List<Playlist> playlists;
  const GateGuide(this.playlists, {super.key});
  @override
  State<GateGuide> createState() => _GateGuideState();
}

class _GateGuideState extends State<GateGuide> {
  ShelfOrder order = ShelfOrder.basic;
  Future<void> link(String url) async {
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (mounted) {
      message(context, 'Could not open the source. Check your browser.');
    }
  }

  Widget caption(String s) => Text(
    s,
    style: type(14, color: context.muted, weight: FontWeight.w500),
  );
  Widget block(String title, String text) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: type(14, weight: FontWeight.w800)),
        const SizedBox(height: 5),
        caption(text),
      ],
    ),
  );
  Widget source(String label, String url) => TextButton.icon(
    onPressed: () => link(url),
    icon: const Icon(Icons.open_in_new, size: 15),
    label: Text(label),
  );
  @override
  Widget build(BuildContext context) {
    final courses = gateCourses.toList()
      ..sort((a, b) => compareCourses(a, b, order));
    final matches = <Course, List<Playlist>>{};
    for (final p in widget.playlists) {
      final c = courseFor(p.title);
      if (c != null) (matches[c] ??= []).add(p);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('GATE CS · 2027 / 2028')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 830),
            child: ListView.builder(
              key: ValueKey(order),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
              itemCount: courses.length + 1,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Study plan',
                        style: type(28, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      caption(
                        '${matches.length} of 25 titles matched in this library. Use the 17 primary blocks, then only the extras you need. Ranks reflect syllabus fit and overlap, not scores. Confidence describes the recommendation, not verified coverage.',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final mode in [
                            ShelfOrder.basic,
                            ShelfOrder.recommended,
                            ShelfOrder.published,
                          ])
                            TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: mode == order
                                    ? context.line
                                    : null,
                              ),
                              onPressed: () => setState(() => order = mode),
                              child: Text(mode.label),
                            ),
                        ],
                      ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('How to study · sources'),
                        children: [
                          block(
                            'Prerequisites',
                            'Run math alongside programming. Study graphs and C before data structures, digital logic before architecture and OS, and TOC before compilers. Use sets and logic before databases.',
                          ),
                          block(
                            'Practice',
                            'After each block, attempt topic-wise CS previous-year questions without notes. Check official keys, record errors and retry after a week. Reserve two recent papers for timed mocks.',
                          ),
                          block(
                            'Scope',
                            'Based on the IIT Madras 2027 syllabus. Recheck 2028 when released. General Aptitude needs separate practice. Lesson examples may be outside your specific import. Only three catalogue entries here have verified review scores, all with small samples.',
                          ),
                          for (final s in gateSources.entries)
                            source(s.key, s.value),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  );
                }
                final c = courses[i - 1], local = matches[c] ?? [];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (order == ShelfOrder.published && (i == 1 || i == 4))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: caption(
                          i == 1
                              ? 'Published ratings · Class Central'
                              : 'No verified score · basic order',
                        ),
                      ),
                    if (order != ShelfOrder.published && i == 18)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: caption('Optional · use for gaps or revision'),
                      ),
                    ExpansionTile(
                      key: ValueKey(c.title),
                      tilePadding: const EdgeInsets.symmetric(vertical: 6),
                      childrenPadding: const EdgeInsets.only(bottom: 14),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      title: Text(
                        '${order == ShelfOrder.published
                            ? ""
                            : order == ShelfOrder.basic && c.primary
                            ? "${c.step}. "
                            : "#${c.rank}  "}${c.title}',
                        style: type(16, weight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${c.provider} · ${c.role} · ${c.confidence} confidence${c.rating.isEmpty ? "" : "\nClass Central · ${c.rating}"}',
                        style: type(13, color: context.muted),
                      ),
                      children: [
                        block(c.subject, c.why),
                        block('Syllabus targets and checks', c.check),
                        block('Then solve · GATE PYQs', c.pyq),
                        if (c.step <= practiceQuestions.length)
                          source(
                            'GATE Overflow · ${practiceQuestions[c.step - 1].$1}',
                            practiceQuestions[c.step - 1].$2,
                          ),
                        if (c.url != '') source(c.source, c.url),
                        if (c.provider == 'Amit Khurana' &&
                            (c.step == 11 || c.step == 14))
                          source(
                            'Candidate resource list',
                            gateSources.values.last,
                          ),
                        if (local.isEmpty)
                          caption(
                            'No matching playlist here. This guide never imports a second copy.',
                          ),
                        for (final p in local)
                          FilledButton(
                            onPressed: () => Navigator.pop(context, p.id),
                            child: Text(
                              'Open · ${p.done} of ${p.total} completed',
                            ),
                          ),
                      ],
                    ),
                    const Divider(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
