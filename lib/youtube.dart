import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class Problem implements Exception {
  final String message;
  const Problem(this.message);
  @override
  String toString() => message;
}

String playlistId(String input) {
  final text = input.trim();
  final url = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  final host = url?.host ?? '';
  final id = url?.queryParameters['list'] ?? '';
  if (url == null ||
      !['https', 'http'].contains(url.scheme) ||
      !(host == 'youtube.com' ||
          host.endsWith('.youtube.com') ||
          host == 'youtu.be') ||
      !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
    throw const Problem(
      'Paste a YouTube playlist or video link that includes list=…',
    );
  }
  return id;
}

class Video {
  final String itemId, videoId, title, image;
  final int number;
  const Video(this.itemId, this.videoId, this.title, this.image, this.number);
}

class Import {
  final String id, title;
  final List<Video> videos;
  const Import(this.id, this.title, this.videos);
}

class Youtube {
  final http.Client client;
  final String key;
  final Map<String, String> androidIdentity;
  Youtube(this.client, this.key, {this.androidIdentity = const {}});

  Future<Map<String, dynamic>> _get(
    String resource,
    Map<String, String> args,
  ) async {
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/$resource', args);
    http.Response res;
    try {
      res = await client
          .get(uri, headers: {...androidIdentity, 'X-Goog-Api-Key': key})
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw const Problem(
        'YouTube took too long. Retry when your connection is stable.',
      );
    } catch (_) {
      throw const Problem(
        'Could not reach YouTube. Check your internet connection.',
      );
    }
    if (res.statusCode != 200) {
      if (res.body.contains('API_KEY_INVALID')) {
        throw const Problem(
          'YouTube could not validate the key. Replace it in Settings.',
        );
      }
      if (res.statusCode == 429 ||
          res.body.contains('quotaExceeded') ||
          res.body.contains('LimitExceeded')) {
        throw const Problem(
          'YouTube API limit reached. Check your project quota or try later.',
        );
      }
      if (res.statusCode == 404 ||
          res.body.contains('playlistItemsNotAccessible')) {
        throw const Problem(
          'Playlist unavailable. Check the link and make it public or unlisted.',
        );
      }
      if (res.statusCode == 403 ||
          res.statusCode == 400 ||
          res.statusCode == 401) {
        throw const Problem(
          'YouTube rejected the request. Check the link, key restrictions and YouTube Data API v3 in Google Cloud.',
        );
      }
      throw Problem(
        'YouTube returned error ${res.statusCode}. Try again later.',
      );
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Import> fetch(String id, void Function(int) progress) async {
    if (key.trim().isEmpty) {
      throw const Problem('Add a YouTube API key in Settings first.');
    }
    try {
      final meta = await _get('playlists', {
        'part': 'snippet',
        'id': id,
        'fields': 'items(snippet(title))',
      });
      final lists = meta['items'] as List;
      if (lists.isEmpty) {
        throw const Problem(
          'Playlist not found. Check the link. Private playlists require additional permission.',
        );
      }
      final title = lists.first['snippet']['title'] as String;
      final result = <Video>[];
      final tokens = <String>{};
      final ids = <String>{};
      String? next;
      do {
        final page = await _get('playlistItems', {
          'part': 'snippet',
          'maxResults': '50',
          'playlistId': id,
          'fields':
              'nextPageToken,items(id,snippet(title,position,resourceId(videoId),thumbnails(medium(url),default(url))))',
          'pageToken': ?next,
        });
        for (final item in page['items'] as List) {
          final s = item['snippet'];
          final itemId = item['id'] as String;
          if (itemId.isEmpty || !ids.add(itemId)) {
            throw const Problem(
              'The playlist changed during import. Please refresh again.',
            );
          }
          final thumbs = s['thumbnails'];
          final img =
              thumbs?['medium']?['url'] ?? thumbs?['default']?['url'] ?? '';
          result.add(
            Video(
              itemId,
              s['resourceId']?['videoId'] ?? '',
              s['title'] as String,
              img,
              (s['position'] as int) + 1,
            ),
          );
        }
        progress(result.length);
        next = page['nextPageToken'] as String?;
        if (next != null && !tokens.add(next)) {
          throw const Problem('YouTube repeated a page. Please try again.');
        }
      } while (next != null && next.isNotEmpty);
      result.sort((a, b) => a.number.compareTo(b.number));
      return Import(id, title, result);
    } on Problem {
      rethrow;
    } catch (_) {
      throw const Problem(
        'Unexpected YouTube data. No changes saved. Retry the import.',
      );
    }
  }
}
