import 'dart:convert';
import 'dart:js_interop';
import 'drive.dart';
import 'youtube.dart';

@JS('vira_studyAccess')
external JSPromise<JSString> _access(
  JSString id,
  JSString scope,
  JSString saved,
);

Future<(String, String)> authorize(String id, String? saved) async {
  try {
    final result = jsonDecode(
      (await _access(
        id.toJS,
        driveScope.toJS,
        (saved ?? '').toJS,
      ).toDart.timeout(const Duration(minutes: 3))).toDart,
    );
    return (result['access'] as String, result['grant'] as String);
  } catch (_) {
    throw Problem(
      saved == null
          ? 'Google sign-in did not finish. Check your connection, pop-ups and Google app permissions.'
          : 'Could not renew Google access. Retry when online or sign in again.',
    );
  }
}

Future<void> clear(String token) async {}
Future<void> logout(String token) async {}
