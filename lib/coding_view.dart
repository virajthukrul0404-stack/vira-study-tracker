part of 'tracker.dart';

extension _CodingView on _TrackerState {
  Future<void> saveDays(Rows before, Rows changes) async {
    if (changes.isEmpty || writing) return;
    writing = true;
    try {
      final db = widget.db;
      await writeDays(db, before, changes);
      if (!mounted) return;
      await load();
      if (!mounted) return;
      message(
        context,
        changes.length == 1 ? 'Day saved' : '${changes.length} days saved',
        () async {
          await writeDays(db, changes, {
            for (final e in changes.entries)
              e.key: before[e.key] ?? {...e.value, 'deleted': '1'},
          });
          if (mounted) await load();
        },
      );
    } catch (e) {
      if (mounted) {
        message(context, explain(e));
        await load();
      }
    } finally {
      writing = false;
    }
  }

  Future<void> editDay(String kind, [String? date]) async {
    final today = DateTime.now();
    final selected =
        date ??
        (await showDatePicker(
          context: context,
          firstDate: DateTime(1900),
          lastDate: today,
          initialDate: today,
        ))?.toIso8601String().substring(0, 10);
    if (!mounted || selected == null) return;
    final before = data.rows, key = dailyKey(kind, selected);
    final days = CodingDays(data, kind);
    final saved = days.logged.containsKey(selected);
    final input = GlobalKey<FormFieldState<String>>();
    final result = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        title: Text('${types[kind]} · $selected'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              key: input,
              initialValue: '${days.counts[selected] ?? 0}',
              validator: (s) => RegExp(r'^[0-9]{1,6}$').hasMatch(s ?? '')
                  ? null
                  : 'Enter a whole count.',
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: kind == 'github' ? 'Contributions' : 'Submissions',
              ),
            ),
            if (kind == 'leetcode')
              Text(
                '${days.solved[selected] ?? 0} solved in DSA. A saved total replaces this estimate for the day.',
              ),
          ],
        ),
        actions: [
          if (saved)
            TextButton(
              onPressed: () => Navigator.pop(c, -1),
              child: Text(kind == 'github' ? 'Remove total' : 'Use DSA count'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final field = input.currentState!;
              if (field.validate()) Navigator.pop(c, int.parse(field.value!));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result == days.logged[selected]) return;
    await saveDays(before, {
      key: result < 0
          ? {...before[key]!, 'deleted': '1'}
          : dailyRecord(kind, selected, result),
    });
  }

  Future<void> importDays(String kind, bool fetch) async {
    final before = data.rows;
    final result = await showDialog<(String, Map<String, int>)>(
      context: context,
      builder: (_) => _ImportDays(kind, fetch),
    );
    if (!mounted || result == null) return;
    final changes = <String, Values>{};
    final days = CodingDays(data, kind);
    int replaced = 0;
    for (final entry in result.$2.entries) {
      final date = entry.key, count = entry.value;
      if (days.logged[date] == count ||
          (count == 0 && kind == 'github' && !days.logged.containsKey(date))) {
        continue;
      }
      if (days.counts.containsKey(date)) replaced++;
      changes[dailyKey(kind, date)] = dailyRecord(kind, date, count);
    }
    if (changes.isEmpty) {
      message(context, 'No changes to save.');
      return;
    }
    final dates = changes.values.map((v) => v['date']!).toList()..sort();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text('Import ${types[kind]} activity?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (result.$1.isNotEmpty) Text('@${result.$1}'),
            Text(
              '${dates.length} changed days · $replaced existing totals or estimates replaced. Other dates stay unchanged.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 160,
              width: 360,
              child: ListView.builder(
                itemCount: dates.length,
                itemBuilder: (_, i) {
                  final day = dates[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '$day     ${days.counts[day] ?? "–"}  →  ${result.$2[day]}',
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            const Text('Daily counts are included in backup and sync.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (mounted && confirm == true) await saveDays(before, changes);
  }

  Widget codingPage(String kind) {
    final github = kind == 'github', days = CodingDays(data, kind);
    final dates = days.counts.keys.toList()..sort((a, b) => b.compareTo(a));
    final unit = github ? 'contributions' : 'submissions';
    final label = github ? 'GitHub contributions' : 'LeetCode submissions';
    final caption = github
        ? 'Daily contribution totals from GitHub or your entries.'
        : 'Saved totals take priority. Other days estimate one submission per completed LeetCode problem in DSA.';
    return ListView.builder(
      key: ValueKey(kind),
      padding: const EdgeInsets.only(bottom: 48),
      itemCount: dates.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(label),
              panel(
                _ActivityGrid(
                  days.counts,
                  now,
                  key: ValueKey(kind),
                  unit: unit,
                  github: github,
                  description: caption,
                  onDay: (day) => editDay(kind, day),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.icon(
                    onPressed: () => editDay(kind, localDay(DateTime.now())),
                    icon: const Icon(Icons.add),
                    label: const Text('Log today'),
                  ),
                  TextButton.icon(
                    onPressed: () => editDay(kind),
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: const Text('Pick date'),
                  ),
                  if (github)
                    TextButton.icon(
                      onPressed: () => importDays(kind, true),
                      icon: const Icon(Icons.cloud_download_outlined),
                      label: const Text('Load GitHub'),
                    ),
                  TextButton.icon(
                    onPressed: () => importDays(kind, false),
                    icon: const Icon(Icons.content_paste_outlined),
                    label: const Text('Paste counts'),
                  ),
                ],
              ),
              heading('Daily history'),
              if (dates.isEmpty)
                blank(
                  github
                      ? 'Load your GitHub calendar, paste counts or log your first day.'
                      : 'Log a submission, paste counts or mark a LeetCode problem solved in DSA.',
                ),
            ],
          );
        }
        final day = dates[i - 1];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(day),
          subtitle: Text(
            days.logged.containsKey(day) ? 'Saved total' : 'DSA estimate',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${days.counts[day]}',
                style: type(18, weight: FontWeight.w800),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.edit_outlined, size: 18),
            ],
          ),
          onTap: () => editDay(kind, day),
        );
      },
    );
  }
}

class _ImportDays extends StatefulWidget {
  final String kind;
  final bool fetch;
  const _ImportDays(this.kind, this.fetch);
  @override
  State<_ImportDays> createState() => _ImportDaysState();
}

class _ImportDaysState extends State<_ImportDays> {
  final input = TextEditingController();
  String? error;
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> review() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final now = DateTime.now();
      final result = widget.fetch
          ? await githubCalendar(input.text.trim(), now)
          : ('', parseDays(input.text, widget.kind, now));
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is Problem ? e.message : 'Could not read these counts.';
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(16),
    scrollable: true,
    title: Text(
      widget.fetch
          ? 'Load GitHub calendar'
          : 'Paste ${types[widget.kind]} counts',
    ),
    content: SizedBox(
      width: 400,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.fetch
                ? 'Fetch the last year using your own read-only GitHub token. It goes only to GitHub and is never saved. Review the account and dates before importing.'
                : 'Paste one date and total per line, or a JSON map of dates to counts. ${widget.kind == "leetcode" ? "LeetCode submissionCalendar JSON also works. Timestamp keys use UTC." : "GitHub calendar JSON also works."}',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: input,
            enabled: !busy,
            obscureText: widget.fetch,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            minLines: widget.fetch ? 1 : 4,
            maxLines: widget.fetch ? 1 : 7,
            decoration: InputDecoration(
              labelText: widget.fetch
                  ? 'One-time access token'
                  : 'Daily counts',
              hintText: widget.fetch ? null : '2026-12-30,2\n2026-12-31,5',
            ),
          ),
          if (error != null) Text(error!),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy ? null : review,
        child: const Text('Review'),
      ),
    ],
  );
}
