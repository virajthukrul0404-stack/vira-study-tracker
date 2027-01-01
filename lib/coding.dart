import 'dart:convert';
import 'package:http/http.dart' as http;
import 'catalog.dart';
import 'library.dart';
import 'snapshot.dart';
import 'youtube.dart';

String dailyKey(String kind, String date) => '~t$kind@$date';

Values dailyRecord(String kind, String date, int count) => {
  'kind': kind,
  'date': date,
  'count': '$count',
  'title': '${types[kind]} · $date',
  'deleted': '0',
};

// A recorded daily total replaces the DSA estimate for that date. An explicit
// zero is different from removing the total and returning to the DSA log.
class CodingDays {
  final logged = <String, int>{}, solved = <String, int>{};
  late final Map<String, int> counts = {...solved, ...logged};
  CodingDays(Catalog data, String kind) {
    for (final key in data.of(kind)) {
      final r = data.rows[key]!;
      logged[r['date']!] = int.parse(r['count']!);
    }
    if (kind != 'leetcode') return;
    for (final key in data.of('problem')) {
      final r = data.rows[key]!, day = r['completed']!;
      final link = Uri.tryParse(r['link']!);
      if (day.isEmpty ||
          link == null ||
          !const {
            'leetcode.com',
            'www.leetcode.com',
            'leetcode.cn',
            'www.leetcode.cn',
          }.contains(link.host.toLowerCase()) ||
          !RegExp(r'(?:^|/)problems/[^/]+').hasMatch(link.path)) {
        continue;
      }
      solved.update(day, (n) => n + 1, ifAbsent: () => 1);
    }
  }
}

const _format = Problem(
  'Use a date and a whole count per line, such as 2026-12-31,4. Check for invalid or repeated dates.',
);

Map<String, int> parseDays(String input, String kind, DateTime today) {
  final out = <String, int>{};
  final end = localDay(today);
  void add(String date, Object? value) {
    final count = int.tryParse('$value');
    if (date.isEmpty ||
        !validDate(date) ||
        date.compareTo('1900-01-01') < 0 ||
        date.compareTo(end) > 0 ||
        count == null ||
        count < 0 ||
        count > 999999 ||
        out.containsKey(date) ||
        out.length >= 4000) {
      throw _format;
    }
    out[date] = count;
  }

  if (input.length > 512000) {
    throw const Problem('Paste at most 4,000 days at a time.');
  }
  try {
    final raw = input.trim();
    if (raw.startsWith('{')) {
      dynamic obj = jsonDecode(raw);
      if (kind == 'leetcode') {
        obj =
            obj['data']?['matchedUser']?['userCalendar'] ??
            obj['userCalendar'] ??
            obj;
        obj = obj['submissionCalendar'] ?? obj;
        if (obj is String) obj = jsonDecode(obj);
      }
      if (kind == 'github' && (obj['data'] != null || obj['weeks'] != null)) {
        if (obj['errors'] != null) throw _format;
        final days =
            obj['data']?['viewer']?['contributionsCollection']?['contributionCalendar'] ??
            obj;
        for (final week in days['weeks']) {
          for (final d in week['contributionDays']) {
            add(d['date'], d['contributionCount']);
          }
        }
      } else {
        for (final e in (obj as Map<String, dynamic>).entries) {
          var day = e.key;
          if (kind == 'leetcode' && RegExp(r'^\d{9,10}$').hasMatch(day)) {
            day = DateTime.fromMillisecondsSinceEpoch(
              int.parse(day) * 1000,
              isUtc: true,
            ).toIso8601String().substring(0, 10);
          }
          add(day, e.value);
        }
      }
    } else {
      for (final line in const LineSplitter().convert(raw)) {
        if (line.trim().isEmpty || line.trim().toLowerCase() == 'date,count') {
          continue;
        }
        final fields = line.trim().split(RegExp(r'\s*,\s*|\s+'));
        if (fields.length != 2) throw _format;
        add(fields.first, fields.last);
      }
    }
  } catch (_) {
    throw _format;
  }
  if (out.isEmpty) throw const Problem('No daily counts found.');
  return out;
}

// Never store the token, query response or username. Only day totals may be
// written, and only after the user reviews the proposed changes.
Future<(String, Map<String, int>)> githubCalendar(
  String token,
  DateTime today, {
  http.Client? client,
}) async {
  final api = client ?? http.Client();
  try {
    if (token.trim().isEmpty) {
      throw const Problem('Enter a GitHub access token or use Paste counts.');
    }
    final response = await api
        .post(
          Uri.https('api.github.com', '/graphql'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'query':
                'query { viewer { login contributionsCollection { contributionCalendar { weeks { contributionDays { date contributionCount } } } } } }',
          }),
        )
        .timeout(const Duration(seconds: 18));
    if (response.statusCode != 200) {
      throw const Problem(
        'GitHub could not load this calendar. Check the token, permissions and rate limit.',
      );
    }
    final body = jsonDecode(response.body);
    if (body['errors'] != null ||
        body['data']?['viewer']?['login'] is! String) {
      throw const Problem(
        'GitHub did not return a complete calendar. Try again or paste daily counts.',
      );
    }
    return (
      body['data']['viewer']['login'] as String,
      parseDays(response.body, 'github', today),
    );
  } on Problem {
    rethrow;
  } catch (_) {
    throw const Problem(
      'Could not reach GitHub. Check your connection or paste daily counts.',
    );
  } finally {
    if (client == null) api.close();
  }
}

// Only touch changed days. The existing compare-and-write checks guard each
// update, and the outer transaction rolls back a whole import on conflict.
Future<void> writeDays(Library db, Rows before, Rows changes) =>
    db.transaction(() async {
      for (final e in changes.entries) {
        if (!isCoding(e.value['kind'])) throw badFile;
        await db.changeRecord(e.key, before[e.key], e.value);
      }
    });
