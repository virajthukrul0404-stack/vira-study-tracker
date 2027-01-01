part of 'tracker.dart';

extension _ProgressView on _TrackerState {
  Widget meter(double value) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: LinearProgressIndicator(
      value: value.clamp(0, 1),
      minHeight: 6,
      backgroundColor: context.line,
      color: context.cs.secondary,
    ),
  );
  Future<void> workout(String date) async {
    if (!date.startsWith('2027-') || daysTo(date, DateTime.now()) > 0) return;
    final key = '~tworkout@$date';
    await quick(key, {
      'title': 'Workout · $date',
      'kind': 'workout',
      'date': date,
      'deleted': data.dates.contains(date) ? '1' : '0',
    });
  }

  Future<void> monthEditor(int m) async {
    final first = DateTime.utc(2027, m);
    final length = DateTime.utc(2027, m + 1, 0).day;
    final today = dateOnly(DateTime.now());
    final selected = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        scrollable: true,
        title: Text('${months[m - 1]} 2027'),
        content: SizedBox(
          width: 370,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              muted('Choose a day to toggle your workout.'),
              const SizedBox(height: 12),
              Builder(
                builder: (_) {
                  final calendar = MediaQuery.sizeOf(c).width >= 376;
                  return Wrap(
                    children: [
                      if (calendar)
                        for (final d in weekdays)
                          SizedBox(
                            width: 48,
                            height: 32,
                            child: Center(child: Text(d.substring(0, 1))),
                          ),
                      if (calendar)
                        for (int i = 1; i < first.weekday; i++)
                          const SizedBox(width: 48, height: 48),
                      for (int d = 1; d <= length; d++)
                        Builder(
                          builder: (_) {
                            final date = DateTime.utc(2027, m, d),
                                s = localDay(date);
                            final done = data.dates.contains(s);
                            return SizedBox.square(
                              dimension: 48,
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  shape: const CircleBorder(),
                                  backgroundColor: done ? c.ink : null,
                                  foregroundColor: done ? c.cs.surface : c.ink,
                                ),
                                onPressed: date.isAfter(today)
                                    ? null
                                    : () => Navigator.pop(c, s),
                                child: Text(
                                  '$d',
                                  semanticsLabel:
                                      '$s, ${done ? "done" : "not done"}',
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (selected != null && mounted) await workout(selected);
  }

  Widget square(bool done, bool future, double size) {
    final light = context.cs.brightness == Brightness.light;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: future
            ? Colors.transparent
            : done
            ? Colors.white
            : light
            ? const Color(0xffaaaeb2)
            : const Color(0xff464648),
        border: future
            ? Border.all(color: context.muted)
            : light && done
            ? Border.all(color: context.ink)
            : null,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget month(int m, double width) {
    final first = DateTime.utc(2027, m),
        length = DateTime.utc(2027, m + 1, 0).day;
    final total = data.dates
        .where(
          (v) =>
              v.startsWith(localDay(first).substring(0, 7)) &&
              v.compareTo(localDay(now)) <= 0,
        )
        .length;
    final cell = ((width - 24 - 18) / 7).clamp(5.0, 20.0);
    return SizedBox(
      width: width,
      child: Material(
        color: context.cs.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => monthEditor(m),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        months[m - 1].substring(0, 3),
                        style: type(15, weight: FontWeight.w800),
                      ),
                    ),
                    Text('$total', style: type(13, color: context.muted)),
                  ],
                ),
                const SizedBox(height: 10),
                ExcludeSemantics(
                  child: Column(
                    children: [
                      for (int week = 0; week < 6; week++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (int d = 0; d < 7; d++)
                                Builder(
                                  builder: (_) {
                                    final day =
                                        week * 7 + d + 2 - first.weekday;
                                    if (day < 1 || day > length) {
                                      return SizedBox.square(dimension: cell);
                                    }
                                    final date = DateTime.utc(2027, m, day);
                                    return square(
                                      data.dates.contains(localDay(date)),
                                      date.isAfter(dateOnly(now)),
                                      cell,
                                    );
                                  },
                                ),
                            ],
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
    );
  }

  Widget chart() {
    final values = data.week(now),
        max = values.fold<int>(1, (a, b) => a > b ? a : b);
    final all = values.fold<int>(0, (a, b) => a + b);
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$all completed', style: type(22, weight: FontWeight.w800)),
          muted('Study items, problems and assignments'),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        child: Text(
                          '${values[i]}',
                          style: type(13, weight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: values[i] == 0 ? 2 : 88 * values[i] / max,
                        width: 22,
                        decoration: BoxDecoration(
                          color: values[i] == 0
                              ? context.line
                              : context.cs.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        weekdays[(now.weekday + i) % 7].substring(0, 2),
                        style: type(
                          12,
                          color: i == 6 ? context.ink : context.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget progress() {
    final goals = data.of('goal'), w = Workouts(data.dates, now);
    final solved = data
        .of('problem')
        .where((k) => data.rows[k]!['completed'] != '')
        .length;
    Widget stat(String title, int value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: type(25, weight: FontWeight.w800)),
          muted(title),
        ],
      ),
    );
    Widget legend(String name, bool done, bool future) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        square(done, future, 11),
        const SizedBox(width: 6),
        muted(name),
      ],
    );
    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 48),
      children: [
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Study',
                      style: type(18, weight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    percent(data.studyDone, data.studyTotal),
                    style: type(18, weight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              meter(fraction(data.studyDone, data.studyTotal)),
              const SizedBox(height: 10),
              muted(
                '${data.studyDone} of ${data.studyTotal} study items · $solved of ${data.of("problem").length} problems solved',
              ),
            ],
          ),
        ),
        heading('Goals', add('goal')),
        if (goals.isEmpty)
          blank('Set a target date and update your percentage as you go.'),
        for (final key in goals) record(key),
        heading('Last 7 days'),
        chart(),
        heading('Submissions'),
        panel(_ActivityGrid(data.activity, now)),
        heading('Workouts · 2027'),
        panel(
          Row(
            children: [
              stat('Total', w.total),
              stat('Streak', w.current),
              stat('Best', w.best),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            legend('Done', true, false),
            legend('Missed', false, false),
            legend('Future', false, true),
          ],
        ),
        const SizedBox(height: 8),
        muted('Monday first · Select a month to edit a day.'),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (_, b) {
            final columns = b.maxWidth >= 860
                ? 6
                : b.maxWidth >= 530
                ? 4
                : b.maxWidth >= 410
                ? 3
                : 2;
            final width = (b.maxWidth - 10 * (columns - 1) - 1) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (int m = 1; m <= 12; m++) month(m, width)],
            );
          },
        ),
      ],
    );
  }
}

// Derive the grid from the same daily completions as the weekly chart.
// Each column starts on Monday. Across all pages a date appears exactly once.
class _ActivityGrid extends StatefulWidget {
  final Map<String, int> counts;
  final DateTime now;
  final String unit, description;
  final ValueChanged<String>? onDay;
  final bool readOnly, github;
  const _ActivityGrid(
    this.counts,
    this.now, {
    super.key,
    this.onDay,
    this.readOnly = false,
    this.github = false,
    this.unit = 'completed',
    this.description = 'Study items, DSA problems and assignments',
  });

  @override
  State<_ActivityGrid> createState() => _ActivityGridState();
}

class _ActivityGridState extends State<_ActivityGrid> {
  int page = 0;
  String label(DateTime d) =>
      '${d.day} ${months[d.month - 1].substring(0, 3)} ${d.year}';
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final weeks = box.maxWidth >= 690
          ? 52
          : box.maxWidth >= 390
          ? 26
          : 13;
      final today = dateOnly(widget.now);
      final first = today.subtract(
        Duration(days: today.weekday - 1 + 7 * (weeks - 1 + page * weeks)),
      );
      final last = page == 0 ? today : first.add(Duration(days: 7 * weeks - 1));
      final values = <int>[];
      int total = 0, active = 0;
      for (int i = 0; i < weeks * 7; i++) {
        final d = first.add(Duration(days: i));
        final count = d.isAfter(today)
            ? -1
            : widget.counts[d.toIso8601String().substring(0, 10)] ?? 0;
        values.add(count);
        if (count > 0) {
          total += count;
          active++;
        }
      }
      final firstDay = first.toIso8601String().substring(0, 10);
      final earlier = widget.counts.keys.any(
        (day) => day.compareTo(firstDay) < 0,
      );
      final colors = widget.github
          ? Theme.of(context).brightness == Brightness.dark
                ? const [
                    Color(0xff161b22),
                    Color(0xff0e4429),
                    Color(0xff006d32),
                    Color(0xff26a641),
                    Color(0xff39d353),
                  ]
                : const [
                    Color(0xffebedf0),
                    Color(0xff9be9a8),
                    Color(0xff40c463),
                    Color(0xff30a14e),
                    Color(0xff216e39),
                  ]
          : [
              context.line,
              for (final level in [.35, .6, .8, 1.0])
                Color.lerp(context.line, context.ink, level)!,
            ];
      final fromTo = '${label(first)} – ${label(last)}';
      final summary =
          '$total ${widget.unit} · $active active ${active == 1 ? "day" : "days"}';
      final text = type(13, color: context.muted);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(summary, style: type(17, weight: FontWeight.w800)),
          Text(widget.description, style: text),
          Row(
            children: [
              Expanded(child: Text(fromTo, style: text)),
              IconButton(
                tooltip: 'Earlier weeks',
                onPressed: earlier ? () => setState(() => page++) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: 'Later weeks',
                onPressed: page == 0 ? null : () => setState(() => page--),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 18,
                child: Column(
                  children: [
                    for (final d in ['M', '', 'W', '', 'F', '', 'S'])
                      SizedBox(
                        height: (box.maxWidth - 26) / weeks,
                        child: Center(
                          child: FittedBox(child: Text(d, style: text)),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AspectRatio(
                  aspectRatio: weeks / 7,
                  child: GestureDetector(
                    key: const ValueKey('calendar-cells'),
                    behavior: HitTestBehavior.opaque,
                    onTapUp: widget.onDay == null
                        ? null
                        : (details) {
                            final step = (box.maxWidth - 26) / weeks;
                            final x = details.localPosition.dx ~/ step;
                            final y = details.localPosition.dy ~/ step;
                            if (x < 0 || x >= weeks || y < 0 || y >= 7) return;
                            final index = x * 7 + y;
                            if (values[index] < 0) return;
                            widget.onDay!(
                              first
                                  .add(Duration(days: index))
                                  .toIso8601String()
                                  .substring(0, 10),
                            );
                          },
                    child: CustomPaint(
                      painter: _ActivityPainter(values, colors),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Less', style: text),
              for (int i = 0; i < colors.length; i++)
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: colors[i],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              Text('More', style: text),
            ],
          ),
          if (widget.onDay != null) ...[
            const SizedBox(height: 8),
            Text(
              widget.readOnly
                  ? 'Select a square to see the daily count.'
                  : 'Select a square to view or edit a day.',
              style: text,
            ),
          ],
        ],
      );
    },
  );
}

class _ActivityPainter extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  _ActivityPainter(this.values, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final step = size.height / 7;
    final paint = Paint();
    for (int i = 0; i < values.length; i++) {
      final count = values[i];
      if (count < 0) continue;
      paint.color =
          colors[count == 0
              ? 0
              : count == 1
              ? 1
              : count <= 3
              ? 2
              : count <= 6
              ? 3
              : 4];
      final cell = Rect.fromLTWH(
        (i ~/ 7) * step,
        (i % 7) * step,
        step,
        step,
      ).deflate(1.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(cell, const Radius.circular(2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ActivityPainter old) =>
      !listEquals(values, old.values) || !listEquals(colors, old.colors);
}
