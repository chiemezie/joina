import 'auth_repository.dart';

/// What Google or Apple hands back once the person has picked their account.
class IdentityToken {
  const IdentityToken({required this.idToken, this.rawNonce, this.fullName});

  /// Signed by Google or Apple. Supabase checks it and signs the person in.
  final String idToken;

  /// A one-off value made on this device. Its SHA-256 goes to Google or Apple, which put it inside
  /// [idToken]; Supabase gets this plain value and checks the two agree, so a token taken from
  /// somewhere else cannot be replayed here.
  final String? rawNonce;

  /// Apple gives the name only the first time, and not inside the token.
  final String? fullName;
}

/// The Google and Apple account sheets. The real one is NativeIdentityProviders; tests use a fake.
abstract class IdentityProviders {
  /// The methods this device and build can offer.
  Set<SignInMethod> get available;

  /// Opens the account sheet. Null when the person closed it.
  /// Throws [AuthFailure] when it could not be shown or did not finish.
  Future<IdentityToken?> signIn(SignInMethod method);

  /// Forgets the chosen Google account, so the next "Continue with Google" asks which one.
  Future<void> signOut();
}

/// No Google or Apple: the website, and builds without the settings for them.
class NoIdentityProviders implements IdentityProviders {
  const NoIdentityProviders();

  @override
  Set<SignInMethod> get available => const {};

  @override
  Future<IdentityToken?> signIn(SignInMethod method) async => null;

  @override
  Future<void> signOut() async {}
}
