import 'package:google_sign_in_android/google_sign_in_android.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'drive.dart';
import 'youtube.dart';

final _google = GoogleSignInAndroid();
Future<(String, String)> authorize(String id, String? saved) async {
  try {
    await _google.init(InitParameters(serverClientId: id));
    final user = saved != null
        ? null
        : (await _google.authenticate(const AuthenticateParameters())).user;
    final authorization = await _google.clientAuthorizationTokensForScopes(
      ClientAuthorizationTokensForScopesParameters(
        request: AuthorizationRequestDetails(
          scopes: const [driveScope],
          userId: user?.id,
          email: user?.email ?? saved!,
          promptIfUnauthorized: saved == null,
        ),
      ),
    );
    if (authorization == null) {
      throw const Problem('Allow access to Drive app data to sync.');
    }
    return (authorization.accessToken, user?.email ?? saved!);
  } on GoogleSignInException catch (e) {
    if (saved != null) {
      throw const Problem(
        'Could not renew Google access. Check your connection or sign in again.',
      );
    }
    throw Problem(
      'Google sign-in did not finish (${e.code.name}). Check the web client ID, Android package, SHA-1 and test user.',
    );
  }
}

Future<void> clear(String token) async {
  try {
    await _google.clearAuthorizationToken(
      ClearAuthorizationTokenParams(accessToken: token),
    );
  } catch (_) {}
}

Future<void> logout(String token) async {
  await clear(token);
  await _google.signOut(const SignOutParams());
}
