import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'library.dart';
import 'snapshot.dart';
import 'youtube.dart';

const profiles = {
  'github': String.fromEnvironment('GITHUB_USERNAME'),
  'leetcode': String.fromEnvironment('LEETCODE_USERNAME'),
};
bool configured(String kind) =>
    RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(profiles[kind] ?? '');
String officialProfile(String kind) => kind == 'github'
    ? 'https://github.com/${profiles[kind]}'
    : 'https://leetcode.com/u/${profiles[kind]}/';

const _invalid = Problem(
  'The site did not return a complete public calendar. Open the official profile or try again later.',
);

Map<String, int> githubDays(String body) {
  final dates = <String, String>{};
  for (final cell in RegExp(r'<td\b[^>]*>').allMatches(body)) {
    final tag = cell[0]!;
    final date = RegExp(r'\bdata-date="([^"]+)"').firstMatch(tag)?[1];
    if (date == null) continue;
    final id = RegExp(
      r'\bid="(contribution-day-component-[^"]+)"',
    ).firstMatch(tag)?[1];
    if (id == null || !validDate(date) || dates.containsKey(id)) throw _invalid;
    dates[id] = date;
  }
  if (dates.isEmpty || dates.length > 380) throw _invalid;
  final result = <String, int>{};
  final tips = RegExp(
    r'<tool-tip\b[^>]*\bfor="(contribution-day-component-[^"]+)"[^>]*>\s*(No|[0-9,]+) contributions? on ',
    caseSensitive: false,
  );
  for (final m in tips.allMatches(body)) {
    final date = dates[m[1]];
    if (date == null || result.containsKey(date)) throw _invalid;
    final count = m[2]!.toLowerCase() == 'no'
        ? 0
        : int.tryParse(m[2]!.replaceAll(',', ''));
    if (count == null || count > 999999) throw _invalid;
    result[date] = count;
  }
  if (result.length != dates.length) throw _invalid;
  return result;
}

Map<String, int> leetcodeDays(String body) {
  final json = jsonDecode(body);
  if (json['errors'] != null) throw _invalid;
  final user = json['data']?['matchedUser'];
  if (user == null || user['username'] != profiles['leetcode']) throw _invalid;
  final result = <String, int>{};
  for (final year in ['prior', 'current']) {
    dynamic days = user[year]?['submissionCalendar'];
    if (days is String) days = jsonDecode(days);
    if (days is! Map || days.length > 370) throw _invalid;
    for (final entry in days.entries) {
      if (!RegExp(r'^[0-9]{10}$').hasMatch(entry.key) ||
          entry.value is! int ||
          entry.value < 0 ||
          entry.value > 999999) {
        throw _invalid;
      }
      final date = DateTime.fromMillisecondsSinceEpoch(
        int.parse(entry.key) * 1000,
        isUtc: true,
      ).toIso8601String().substring(0, 10);
      if (result.containsKey(date) && result[date] != entry.value) {
        throw _invalid;
      }
      result[date] = entry.value;
    }
  }
  return result;
}

// Public read-only activity stays on this device, separate from synced manual
// totals. There are no credentials or Drive scopes in these requests.
class LiveCalendar {
  final String kind;
  final DateTime checked;
  final Map<String, int> counts;
  const LiveCalendar(this.kind, this.checked, this.counts);
  static String key(String kind) => 'live.v1.$kind.${profiles[kind]}';
  Future<void> save(Library db) => db.put(
    key(kind),
    jsonEncode({
      'checked': checked.toUtc().toIso8601String(),
      'counts': counts,
    }),
  );
  static Future<LiveCalendar?> read(Library db, String kind) async {
    final raw = await db.preference(key(kind));
    if (raw == null || raw.isEmpty) return null;
    final o = jsonDecode(raw);
    return LiveCalendar(
      kind,
      DateTime.parse(o['checked']).toLocal(),
      Map<String, int>.from(o['counts']),
    );
  }
}

String leetcodeQuery(int year) => jsonEncode({
  'query':
      r'query Calendar($username: String!, $year: Int!, $previous: Int!) { matchedUser(username: $username) { username current: userCalendar(year: $year) { submissionCalendar } prior: userCalendar(year: $previous) { submissionCalendar } } }',
  'variables': {
    'username': profiles['leetcode'],
    'year': year,
    'previous': year - 1,
  },
});

Future<LiveCalendar> loadPublicCalendar(
  String kind, {
  http.Client? client,
  DateTime? clock,
  Uri? localServer,
}) async {
  final now = clock ?? DateTime.now(), github = kind == 'github';
  final desktop = localServer ?? (kIsWeb ? Uri.base : null);
  if (desktop != null &&
      (desktop.host != '127.0.0.1' || desktop.scheme != 'http')) {
    throw const Problem(
      'Live calendars require the Windows launcher or Android app. Open the official profile here instead.',
    );
  }
  final url = desktop != null
      ? desktop.resolve('/_calendar/$kind')
      : github
      ? Uri.https('github.com', '/users/${profiles[kind]}/contributions')
      : Uri.https('leetcode.com', '/graphql/');
  final request = http.Request(desktop == null && !github ? 'POST' : 'GET', url)
    ..followRedirects = false;
  if (desktop != null) {
    request.headers['X-VIRA-Calendar'] = '1';
    request.headers['X-VIRA-Handle'] = profiles[kind]!;
  } else {
    request.headers['User-Agent'] = 'VIRA/1.6';
    request.headers['Accept-Language'] = 'en';
    if (!github) {
      request.headers['Content-Type'] = 'application/json';
      request.body = leetcodeQuery(now.year);
    }
  }
  final api = client ?? http.Client();
  try {
    final response = await api
        .send(request)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 429) {
      throw const Problem(
        'The site is rate limiting requests. Please try later.',
      );
    }
    if (response.statusCode != 200) throw _invalid;
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 12),
    )) {
      if (bytes.length + chunk.length > 1000000) throw _invalid;
      bytes.addAll(chunk);
    }
    final text = utf8.decode(bytes);
    final counts = github ? githubDays(text) : leetcodeDays(text);
    final last = localDay(now);
    counts.removeWhere((date, count) => date.compareTo(last) > 0);
    return LiveCalendar(kind, now, counts);
  } on Problem {
    rethrow;
  } on FormatException {
    throw _invalid;
  } on TypeError {
    throw _invalid;
  } catch (_) {
    throw const Problem(
      'Could not reach the calendar. Check your connection or open the official profile.',
    );
  } finally {
    if (client == null) api.close();
  }
}
