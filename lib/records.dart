part of 'snapshot.dart';

// The ~t namespace keeps these records separate from ~b books and ~s syllabuses.
const recordFields = {
  'problem': [
    'title',
    'link',
    'topic',
    'difficulty',
    'notes',
    'again',
    'completed',
  ],
  'class': ['title', 'weekday', 'start', 'end', 'room', 'notes'],
  'assignment': ['title', 'subject', 'date', 'notes', 'completed'],
  'exam': ['title', 'subject', 'date', 'notes'],
  'mark': ['title', 'subject', 'earned', 'maximum', 'notes'],
  'goal': ['title', 'date', 'progress', 'notes'],
  'workout': ['title', 'date'],
  'github': ['title', 'date', 'count'],
  'leetcode': ['title', 'date', 'count'],
};
const types = {
  'problem': 'Problem',
  'class': 'Class',
  'assignment': 'Assignment',
  'exam': 'Exam',
  'mark': 'Mark',
  'goal': 'Goal',
  'workout': 'Workout',
  'github': 'GitHub',
  'leetcode': 'LeetCode',
};
const weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const difficulties = ['Easy', 'Medium', 'Hard'];
Values blankRecord(String kind) => {
  'kind': kind,
  'deleted': '0',
  for (final f in recordFields[kind]!)
    f: switch (f) {
      'difficulty' => 'Medium',
      'again' || 'progress' => '0',
      'weekday' => weekdays[DateTime.now().weekday - 1],
      'maximum' => '100',
      _ => '',
    },
};
String? recordIssue(Values r) {
  final kind = r['kind'];
  if (r['title']!.trim().isEmpty) return 'Enter a name.';
  if (r.containsKey('date') &&
      (r['date'] == '' ||
          !validDate(r['date']!) ||
          r['date']!.compareTo('1900-01-01') < 0 ||
          r['date']!.compareTo('2200-12-31') > 0)) {
    return 'Choose a valid date.';
  }
  if (r.containsKey('completed') && !validDate(r['completed']!)) {
    return 'Check the completion date.';
  }
  if (kind == 'problem') {
    final link = Uri.tryParse(r['link']!);
    if (link == null ||
        !['http', 'https'].contains(link.scheme) ||
        link.host.isEmpty ||
        link.userInfo.isNotEmpty) {
      return 'Enter a full problem link starting with https:// or http://.';
    }
    if (r['topic']!.trim().isEmpty) return 'Enter a topic.';
    if (!difficulties.contains(r['difficulty']) || !flag(r['again'])) {
      return 'Check the difficulty and repeat option.';
    }
  }
  if (kind == 'class') {
    final clock = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');
    if (!weekdays.contains(r['weekday']) ||
        !clock.hasMatch(r['start']!) ||
        !clock.hasMatch(r['end']!) ||
        r['start']!.compareTo(r['end']!) >= 0) {
      return 'Choose a start and a later end time.';
    }
  }
  if (kind == 'mark') {
    final a = double.tryParse(r['earned']!), b = double.tryParse(r['maximum']!);
    if (a == null ||
        b == null ||
        !a.isFinite ||
        !b.isFinite ||
        a < 0 ||
        b <= 0 ||
        a > b) {
      return 'Enter a score between zero and the positive maximum.';
    }
  }
  if (kind == 'goal') {
    final p = int.tryParse(r['progress']!);
    if (p == null || p < 0 || p > 100) {
      return 'Use a whole percentage from 0 to 100.';
    }
  }
  return null;
}

bool isCoding(String? kind) => kind == 'github' || kind == 'leetcode';

bool validRecord(String key, Values r) {
  final fields = recordFields[r['kind']];
  if (fields == null ||
      !flag(r['deleted']) ||
      r.length != fields.length + 2 ||
      !fields.every(r.containsKey)) {
    return false;
  }
  if (isCoding(r['kind'])) {
    if (key != '~t${r["kind"]}@${r["date"]}' ||
        r['title'] != '${types[r["kind"]]} · ${r["date"]}' ||
        !RegExp(r'^(0|[1-9][0-9]{0,5})$').hasMatch(r['count']!)) {
      return false;
    }
  } else if (r['kind'] == 'workout') {
    if (key != '~tworkout@${r['date']!}' ||
        r['title'] != 'Workout · ${r['date']!}' ||
        !r['date']!.startsWith('2027-')) {
      return false;
    }
  } else if (key != '~t${r['kind']!}@${key.split('@').last}' ||
      !nodeId.hasMatch(key.split('@').last)) {
    return false;
  }
  return recordIssue(r) == null;
}

extension RecordStorage on Library {
  Future<void> changeRecord(String key, Values? before, Values after) =>
      transaction(() async {
        if (!validRecord(key, after)) throw badFile;
        final old = await customSelect(
          'SELECT payload FROM outlines WHERE id=?',
          variables: [Variable(key)],
        ).getSingleOrNull();
        final current = old == null
            ? null
            : Map<String, String>.from(jsonDecode(old.read<String>('payload')));
        if ((before == null) != (current == null) ||
            before != null &&
                before.entries.any((e) => current![e.key] != e.value)) {
          throw const Problem(
            'This item changed on another screen. Reopen it and retry.',
          );
        }
        await customStatement(
          'INSERT OR REPLACE INTO outlines(id,payload) VALUES (?,?)',
          [key, jsonEncode(after)],
        );
      });
}

DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
int daysTo(String date, DateTime now) =>
    dateOnly(DateTime.parse(date)).difference(dateOnly(now)).inDays;
String dueText(String date, DateTime now) {
  final n = daysTo(date, now);
  if (n == 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  if (n == -1) return 'Yesterday';
  return n < 0 ? '${-n} days ago' : 'In $n days';
}

class Workouts {
  final Set<String> dates;
  final DateTime today;
  int total = 0, current = 0, best = 0;
  Workouts(this.dates, DateTime now) : today = dateOnly(now) {
    int run = 0;
    for (
      var d = DateTime.utc(2027);
      d.year == 2027 && !d.isAfter(today);
      d = d.add(const Duration(days: 1))
    ) {
      if (dates.contains(localDay(d))) {
        total++;
        run++;
        if (best < run) best = run;
      } else if (d != today) {
        run = 0;
      }
    }
    current = today.year == 2027 ? run : 0;
  }
}
