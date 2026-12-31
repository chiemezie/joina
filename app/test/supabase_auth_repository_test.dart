// The real Supabase sign-in code against a stand-in server: no network, no keys.
// Covers what the in-memory version cannot: that a reset code or a reset link is noticed, and that
// the person is held until a new password is saved (T014).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:joina/auth/auth_repository.dart';
import 'package:joina/auth/supabase_auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

const _userId = '11111111-1111-4111-8111-111111111111';

String _b64(Object json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

/// Shaped like a real access token. Nothing checks the signature here.
String _token() {
  final exp = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
  return '${_b64({'alg': 'HS256', 'typ': 'JWT'})}.${_b64({'sub': _userId, 'exp': exp, 'aal': 'aal1'})}.sig';
}

final _user = {
  'id': _userId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'ada@example.com',
  'email_confirmed_at': '2026-12-30T10:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': {'full_name': 'Ada Okafor'},
  'created_at': '2026-12-30T10:00:00Z',
  'updated_at': '2026-12-30T10:00:00Z',
};

Map<String, dynamic> _session() => {
  'access_token': _token(),
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh',
  'user': _user,
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// What the stand-in server was asked, as "METHOD /path".
final _calls = <String>[];

/// When set, saving a new password is refused with this Supabase error code.
String? _refusePasswordWith;

SupabaseClient _client() => SupabaseClient(
  'https://example.supabase.co',
  'key',
  // As in main.dart.
  authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit, autoRefreshToken: false),
  httpClient: MockClient((request) async {
    final path = request.url.path.replaceFirst('/auth/v1', '');
    _calls.add('${request.method} $path');
    switch ('${request.method} $path') {
      case 'POST /verify':
      case 'POST /token':
        return _json(_session());
      case 'GET /user':
        return _json(_user);
      case 'PUT /user':
        final code = _refusePasswordWith;
        if (code != null) return _json({'code': 422, 'error_code': code, 'msg': code}, 422);
        return _json(_user);
      case 'POST /recover':
        return _json(<String, dynamic>{});
      case 'POST /logout':
        return http.Response('', 204);
    }
    return _json({'msg': 'not found'}, 404);
  }),
);

/// Lets the sign-in events reach the repository.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late SharedPreferences prefs;
  late SupabaseClient client;

  setUp(() async {
    _calls.clear();
    _refusePasswordWith = null;
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    client = _client();
  });

  tearDown(() => client.dispose());

  test('a reset code signs the person in and holds them until the new password is saved', () async {
    final repo = SupabaseAuthRepository(client, prefs);
    addTearDown(repo.dispose);
    final seen = <AuthUser?>[];
    final sub = repo.changes.listen(seen.add);
    addTearDown(sub.cancel);
    expect(repo.mustSetPassword, isFalse);

    await repo.sendPasswordResetCode(email: 'ada@example.com');
    await repo.confirmPasswordResetCode(email: 'ada@example.com', code: '123456');
    await _settle();
    expect(repo.currentUser?.email, 'ada@example.com');
    expect(repo.mustSetPassword, isTrue);
    expect(prefs.getString('joina.must_set_password'), _userId, reason: 'kept on the device, so it survives a restart');
    expect(seen.last?.id, _userId);

    await repo.setNewPassword('newpass2027');
    await _settle();
    expect(repo.mustSetPassword, isFalse);
    expect(prefs.getString('joina.must_set_password'), isNull);
    expect(repo.currentUser, isNotNull, reason: 'still signed in');
    expect(_calls, containsAllInOrder(['POST /recover', 'POST /verify', 'PUT /user']));
  });

  test('a reset link opened on the website is noticed, even though it is handled before the app starts', () async {
    // What Supabase does with the address the email link opens, while the app is still starting.
    await client.auth.getSessionFromUrl(Uri.parse(
      'https://joina-test.pages.dev/#access_token=${_token()}&expires_in=3600&refresh_token=refresh'
      '&token_type=bearer&type=recovery',
    ));

    final repo = SupabaseAuthRepository(client, prefs);
    addTearDown(repo.dispose);
    await _settle();
    expect(repo.currentUser?.email, 'ada@example.com');
    expect(repo.mustSetPassword, isTrue);
  });

  test('a link that is not a reset link (email confirmation) does not ask for a new password', () async {
    await client.auth.getSessionFromUrl(Uri.parse(
      'https://joina-test.pages.dev/#access_token=${_token()}&expires_in=3600&refresh_token=refresh'
      '&token_type=bearer&type=signup',
    ));
    final repo = SupabaseAuthRepository(client, prefs);
    addTearDown(repo.dispose);
    await _settle();
    expect(repo.currentUser, isNotNull);
    expect(repo.mustSetPassword, isFalse);
  });

  test('a refused password keeps the reset open and says why', () async {
    final repo = SupabaseAuthRepository(client, prefs);
    addTearDown(repo.dispose);
    await repo.confirmPasswordResetCode(email: 'ada@example.com', code: '123456');
    await _settle();

    _refusePasswordWith = 'same_password';
    await expectLater(
      repo.setNewPassword('joina2026'),
      throwsA(isA<AuthFailure>().having((f) => f.message, 'message', contains("haven't used"))),
    );
    expect(repo.mustSetPassword, isTrue);

    // An admin who has not entered the authenticator code yet.
    _refusePasswordWith = 'insufficient_aal';
    await expectLater(
      repo.setNewPassword('newpass2027'),
      throwsA(isA<AuthFailure>().having((f) => f.message, 'message', contains('authenticator code'))),
    );
    expect(repo.mustSetPassword, isTrue);
  });

  test('logging out, or logging in the ordinary way, ends an unfinished reset', () async {
    final repo = SupabaseAuthRepository(client, prefs);
    addTearDown(repo.dispose);
    await repo.confirmPasswordResetCode(email: 'ada@example.com', code: '123456');
    await _settle();
    expect(repo.mustSetPassword, isTrue);

    await repo.logOut();
    await _settle();
    expect(repo.currentUser, isNull);
    expect(repo.mustSetPassword, isFalse);
    expect(prefs.getString('joina.must_set_password'), isNull);

    // Left over from a reset that was never finished on this device.
    await prefs.setString('joina.must_set_password', _userId);
    await repo.logIn(email: 'ada@example.com', password: 'joina2026');
    await _settle();
    expect(repo.currentUser, isNotNull);
    expect(repo.mustSetPassword, isFalse);
  });
}
