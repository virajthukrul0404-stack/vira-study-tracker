part of 'tracker.dart';

class _LiveView extends StatefulWidget {
  final Library db;
  final String kind;
  final DateTime now;
  final Widget manual;
  const _LiveView({
    super.key,
    required this.db,
    required this.kind,
    required this.now,
    required this.manual,
  });
  @override
  State<_LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends State<_LiveView> {
  bool manual = false, busy = false;
  LiveCalendar? calendar;
  String? error, selected;
  String get kind => widget.kind;
  String get name => profiles[kind]!;
  bool get github => kind == 'github';
  String get unit => github ? 'contributions' : 'submissions';

  @override
  void initState() {
    super.initState();
    if (configured(kind)) refresh(initial: true);
  }

  Future<void> refresh({bool initial = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    if (initial) {
      try {
        final saved = await LiveCalendar.read(widget.db, kind);
        if (!mounted) return;
        if (saved != null) setState(() => calendar = saved);
      } catch (_) {
        /* A missing local cache does not block a fresh check. */
      }
    }
    if (!mounted) return;
    try {
      final result = await loadPublicCalendar(kind);
      if (!mounted) return;
      if (result.counts.values.every((n) => n == 0) &&
          calendar?.counts.values.any((n) => n > 0) == true &&
          calendar!.counts.entries.any(
            (e) => e.value > 0 && daysTo(e.key, widget.now) >= -364,
          )) {
        throw const Problem(
          'The site returned an empty calendar. Showing the previous result until you refresh again.',
        );
      }
      calendar = result;
      try {
        await result.save(widget.db);
      } catch (_) {
        error = 'Loaded, but could not save an offline copy.';
      }
    } catch (e) {
      if (!mounted) return;
      error = e is Problem ? e.message : 'Could not load the public calendar.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> profile() async {
    try {
      if (await launchUrl(
        Uri.parse(officialProfile(kind)),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (mounted) message(context, 'Could not open ${officialProfile(kind)}');
  }

  @override
  Widget build(BuildContext context) {
    if (!configured(kind)) return widget.manual;
    final snapshot = calendar, muted = type(13, color: context.muted);
    final activity = snapshot?.counts ?? const <String, int>{};
    final history = activity.keys.where((k) => activity[k]! > 0).toList()
      ..sort((a, b) => b.compareTo(a));
    final stamp = snapshot?.checked.toLocal().toString().substring(0, 16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: profile,
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(
                  '@$name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => manual = !manual),
              child: Text(manual ? 'Live profile' : 'My entries'),
            ),
          ],
        ),
        Expanded(
          child: manual
              ? widget.manual
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 6, bottom: 32),
                  itemCount: history.length + 1,
                  itemBuilder: (context, i) {
                    if (i != 0) {
                      final date = history[i - 1];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(date),
                        trailing: Text(
                          '${activity[date]}',
                          style: type(16, weight: FontWeight.w800),
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${types[kind]} $unit',
                                style: type(19, weight: FontWeight.w800),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Refresh ${types[kind]}',
                              onPressed: busy ? null : () => refresh(),
                              icon: const Icon(Icons.refresh),
                            ),
                          ],
                        ),
                        Text(
                          '@$name',
                          style: type(15, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          busy
                              ? 'Checking ${types[kind]}…'
                              : stamp == null
                              ? 'No calendar loaded'
                              : error == null
                              ? 'Checked $stamp'
                              : 'Last result · $stamp',
                          style: muted,
                        ),
                        const SizedBox(height: 12),
                        if (busy) const LinearProgressIndicator(),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(error!),
                          ),
                        if (snapshot != null) ...[
                          Container(
                            decoration: context.panel(16),
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _ActivityGrid(
                                  activity,
                                  widget.now,
                                  unit: unit,
                                  github: github,
                                  readOnly: true,
                                  description: github
                                      ? 'Public GitHub calendar · past year'
                                      : 'Public LeetCode calendar · UTC dates',
                                  onDay: (day) =>
                                      setState(() => selected = day),
                                ),
                                if (selected != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(
                                      '$selected · ${activity[selected] ?? 0} $unit',
                                      style: type(15, weight: FontWeight.w800),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (history.isEmpty)
                            Text(
                              'No public $unit returned by ${types[kind]}.',
                              style: muted,
                            )
                          else
                            Text(
                              'Active days',
                              style: type(17, weight: FontWeight.w800),
                            ),
                        ],
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
