// The real Supabase sign-in code for Google and Apple, against a stand-in server and stand-in
// account sheets: no network, no keys, no real Google or Apple.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:joina/auth/auth_repository.dart';
import 'package:joina/auth/identity_providers.dart';
import 'package:joina/auth/supabase_auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

const _userId = '22222222-2222-4222-8222-222222222222';

String _b64(Object json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

String _token() {
  final exp = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
  return '${_b64({'alg': 'HS256', 'typ': 'JWT'})}.${_b64({'sub': _userId, 'exp': exp, 'aal': 'aal1'})}.sig';
}

/// The account as the stand-in server holds it. Apple sign-ups start with no name.
Map<String, dynamic> _metadata = {};

Map<String, dynamic> _user() => {
  'id': _userId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'ada@example.com',
  'email_confirmed_at': '2026-12-31T10:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': _metadata,
  'created_at': '2026-12-31T10:00:00Z',
  'updated_at': '2026-12-31T10:00:00Z',
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// What the stand-in server was asked: "METHOD /path?query", and what was sent with it.
final _calls = <String>[];
final _bodies = <Map<String, dynamic>>[];

/// When set, the server refuses the sign-in with this Supabase error code.
String? _refuseWith;

SupabaseClient _client() => SupabaseClient(
  'https://example.supabase.co',
  'key',
  authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit, autoRefreshToken: false),
  httpClient: MockClient((request) async {
    final path = request.url.path.replaceFirst('/auth/v1', '');
    final query = request.url.query.isEmpty ? '' : '?${request.url.query}';
    _calls.add('${request.method} $path$query');
    _bodies.add(request.body.isEmpty ? {} : jsonDecode(request.body) as Map<String, dynamic>);
    switch ('${request.method} $path') {
      case 'POST /token':
        final code = _refuseWith;
        if (code != null) return _json({'code': 400, 'error_code': code, 'msg': code}, 400);
        return _json({
          'access_token': _token(),
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'refresh',
          'user': _user(),
        });
      case 'PUT /user':
        _metadata = {..._metadata, ...(_bodies.last['data'] as Map<String, dynamic>? ?? {})};
        return _json(_user());
      case 'GET /user':
        return _json(_user());
      case 'POST /logout':
        return http.Response('', 204);
    }
    return _json({'msg': 'not found'}, 404);
  }),
);

/// Stands in for Google's and Apple's account sheets.
class _Sheets implements IdentityProviders {
  IdentityToken? result = const IdentityToken(idToken: 'signed-by-google', rawNonce: 'raw-nonce', fullName: 'Ada O');
  AuthFailure? failure;
  final asked = <SignInMethod>[];
  int signOuts = 0;

  @override
  Set<SignInMethod> get available => {SignInMethod.apple, SignInMethod.google};

  @override
  Future<IdentityToken?> signIn(SignInMethod method) async {
    asked.add(method);
    final f = failure;
    if (f != null) throw f;
    return result;
  }

  @override
  Future<void> signOut() async => signOuts++;
}

void main() {
  late SharedPreferences prefs;
  late SupabaseClient client;
  late _Sheets sheets;
  late SupabaseAuthRepository repo;

  setUp(() async {
    _calls.clear();
    _bodies.clear();
    _refuseWith = null;
    _metadata = {};
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    client = _client();
    sheets = _Sheets();
    repo = SupabaseAuthRepository(client, prefs, sheets);
  });

  tearDown(() {
    repo.dispose();
    client.dispose();
  });

  test('without the account sheets, no Google or Apple is offered', () {
    final plain = SupabaseAuthRepository(client, prefs);
    addTearDown(plain.dispose);
    expect(plain.signInMethods, isEmpty);
    expect(repo.signInMethods, {SignInMethod.apple, SignInMethod.google});
  });

  test('Google: the signed token and the one-off value go to Supabase, which signs the person in', () async {
    _metadata = {'full_name': 'Ada O'};
    expect(await repo.signInWith(SignInMethod.google), isTrue);

    expect(sheets.asked, [SignInMethod.google]);
    expect(_calls, ['POST /token?grant_type=id_token']);
    expect(_bodies.single['provider'], 'google');
    expect(_bodies.single['id_token'], 'signed-by-google');
    expect(_bodies.single['nonce'], 'raw-nonce', reason: 'the plain value; Google was given its SHA-256');
    expect(repo.currentUser?.email, 'ada@example.com');
    expect(repo.currentUser?.fullName, 'Ada O');
    expect(repo.mustSetPassword, isFalse);
  });

  test('Apple: the name comes outside the token, so it is saved on the account the first time', () async {
    sheets.result = const IdentityToken(idToken: 'signed-by-apple', rawNonce: 'raw-nonce', fullName: 'Ada Okafor');
    expect(await repo.signInWith(SignInMethod.apple), isTrue);

    expect(_calls, ['POST /token?grant_type=id_token', 'PUT /user']);
    expect(_bodies.first['provider'], 'apple');
    expect(_bodies.last['data'], {'full_name': 'Ada Okafor'});
    expect(repo.currentUser?.fullName, 'Ada Okafor');
  });

  test('Apple on a later sign-in gives no name, and the one already saved is kept', () async {
    _metadata = {'full_name': 'Ada Okafor'};
    sheets.result = const IdentityToken(idToken: 'signed-by-apple', rawNonce: 'raw-nonce');
    expect(await repo.signInWith(SignInMethod.apple), isTrue);
    expect(_calls, ['POST /token?grant_type=id_token'], reason: 'nothing to save');
    expect(repo.currentUser?.fullName, 'Ada Okafor');
  });

  test('closing the sheet asks the server nothing and signs nobody in', () async {
    sheets.result = null;
    expect(await repo.signInWith(SignInMethod.google), isFalse);
    expect(_calls, isEmpty);
    expect(repo.currentUser, isNull);
  });

  test('a problem in the sheet is passed on in the person\'s words', () async {
    sheets.failure = const AuthFailure('Couldn\'t sign in with Google. Check your connection and try again.');
    await expectLater(
      repo.signInWith(SignInMethod.google),
      throwsA(isA<AuthFailure>().having((f) => f.message, 'message', contains('Couldn\'t sign in with Google'))),
    );
    expect(_calls, isEmpty);
  });

  test('when Google is not switched on in Supabase, the person is told to use their email', () async {
    _refuseWith = 'provider_disabled';
    await expectLater(
      repo.signInWith(SignInMethod.google),
      throwsA(isA<AuthFailure>().having((f) => f.message, 'message', contains('isn\'t switched on yet'))),
    );
    expect(repo.currentUser, isNull);
  });

  test('logging out also forgets the chosen Google account, so the next person is asked which one', () async {
    await repo.signInWith(SignInMethod.google);
    await repo.logOut();
    expect(sheets.signOuts, 1);
    expect(repo.currentUser, isNull);
    expect(_calls.last, startsWith('POST /logout'));
  });
}
