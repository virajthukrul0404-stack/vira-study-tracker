import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'snapshot.dart';
import 'sync.dart';
import 'youtube.dart';

const driveScope = 'https://www.googleapis.com/auth/drive.appdata';
const expired = Problem('Google access expired. Sign in again and retry.');
const invalidDrive = Problem(
  'Drive returned incomplete data. Retry sync before making more changes.',
);

class Drive implements Store {
  final http.Client client;
  final String _token;
  Drive(this.client, this._token);
  @override
  late final String owner;
  late final String account;
  Map<String, String> get _headers => {'Authorization': 'Bearer $_token'};
  Uri _api(String path, Map<String, String> args) =>
      Uri.https('www.googleapis.com', '/drive/v3/$path', args);
  Future<http.Response> _call(Future<http.Response> request) async {
    try {
      final r = await request.timeout(const Duration(seconds: 60));
      if (r.statusCode == 401) throw expired;
      if (r.statusCode == 429 ||
          r.statusCode == 403 && r.body.contains('"rateLimitExceeded"')) {
        throw const Problem(
          'Drive is busy. Wait a moment before syncing again.',
        );
      }
      if (r.statusCode == 403) {
        throw const Problem(
          'Drive denied access. Check Drive API setup, app data consent and available space.',
        );
      }
      if (r.statusCode == 404) {
        throw const Problem(
          'A Drive revision is unavailable. Retry sync. Your local data is unchanged.',
        );
      }
      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw Problem('Drive returned HTTP ${r.statusCode}. Retry sync.');
      }
      return r;
    } on Problem {
      rethrow;
    } catch (_) {
      throw const Problem(
        'Could not reach Drive. Your data is still on this device. Retry when online.',
      );
    }
  }

  dynamic _json(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));

  Future<void> identify() async {
    final u = _json(
      await _call(
        client.get(
          _api('about', {
            'fields': 'user(permissionId,emailAddress,displayName)',
          }),
          headers: _headers,
        ),
      ),
    )['user'];
    owner = u['permissionId'] as String;
    if (owner.isEmpty) throw invalidDrive;
    account = u['emailAddress'] ?? u['displayName'] ?? 'Google account';
  }

  static const prefix = 'vira_study-v2-';
  @override
  Future<List<RevisionRef>> list() async {
    final refs = <RevisionRef>[];
    final tokens = <String>{};
    String? token;
    do {
      final response = await _call(
        client.get(
          _api('files', {
            'spaces': 'appDataFolder',
            'q': "name contains '$prefix' and trashed = false",
            'orderBy': 'createdTime desc',
            'pageSize': '100',
            'fields': 'nextPageToken,incompleteSearch,files(id,name)',
            'pageToken': ?token,
          }),
          headers: _headers,
        ),
      );
      final body = _json(response);
      if (body['incompleteSearch'] == true) throw invalidDrive;
      for (final f in body['files'] as List) {
        final name = f['name'] as String;
        if (!name.startsWith(prefix) || !name.endsWith('.json')) continue;
        final id = name.substring(prefix.length, name.length - 5);
        if (!validRevision(id) || !validId(f['id'])) throw invalidDrive;
        refs.add(RevisionRef(id, f['id']));
      }
      token = body['nextPageToken'];
      if (token != null && !tokens.add(token)) throw invalidDrive;
    } while (token != null && token.isNotEmpty);
    return refs;
  }

  @override
  Future<String> read(RevisionRef ref) async {
    if (!validId(ref.file)) throw invalidDrive;
    final r = await _call(
      client.get(
        _api('files/${ref.file}', {'alt': 'media'}),
        headers: _headers,
      ),
    );
    if (r.bodyBytes.length > maxBytes) throw badFile;
    return utf8.decode(r.bodyBytes);
  }

  @override
  Future<RevisionRef> create(String id, String text) async {
    final bytes = utf8.encode(text);
    final meta = {
      'name': '$prefix$id.json',
      'parents': ['appDataFolder'],
      'mimeType': 'application/json',
    };
    final init = await _call(
      client.post(
        Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
          'uploadType': 'resumable',
          'fields': 'id',
        }),
        headers: {
          ..._headers,
          'Content-Type': 'application/json; charset=UTF-8',
          'X-Upload-Content-Type': 'application/json',
          'X-Upload-Content-Length': '${bytes.length}',
        },
        body: jsonEncode(meta),
      ),
    );
    final upload = Uri.tryParse(init.headers['location'] ?? '');
    if (upload == null ||
        upload.scheme != 'https' ||
        !{
          'www.googleapis.com',
          'drive.googleapis.com',
          'content.googleapis.com',
        }.contains(upload.host) ||
        !upload.path.startsWith('/upload/drive/')) {
      throw invalidDrive;
    }
    final response = await _call(
      client.put(
        upload,
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: bytes,
      ),
    );
    final file = _json(response)['id'] as String;
    if (!validId(file)) throw invalidDrive;
    return RevisionRef(id, file);
  }
}
