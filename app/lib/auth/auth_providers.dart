import 'dart:typed_data';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../admin/admin_repository.dart';
import '../admin/in_memory_admin_repository.dart';
import '../admin/supabase_admin_repository.dart';
import '../config/env.dart';
import '../profile/in_memory_profile_repository.dart';
import '../profile/profile.dart';
import '../profile/supabase_profile_repository.dart';
import 'auth_repository.dart';
import 'in_memory_auth_repository.dart';
import 'native_identity_providers.dart';
import 'supabase_auth_repository.dart';

/// Small settings kept on the device. Loaded in main() before the app starts.
final preferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError('preferencesProvider is set in main()'),
);

/// True when the website was opened from an email link that had expired or was already used.
/// Set in main(). Log in then says so, instead of leaving the person at a plain log-in page.
final emailLinkFailedProvider = Provider<bool>((ref) => false);

/// Supabase when the build has keys; otherwise the in-memory version (codes are 123456), so a local
/// build can still be clicked through.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (Env.hasSupabase) {
    final repo = SupabaseAuthRepository(
      Supabase.instance.client,
      ref.watch(preferencesProvider),
      NativeIdentityProviders(),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }
  return InMemoryAuthRepository();
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  if (Env.hasSupabase) return SupabaseProfileRepository(Supabase.instance.client);
  return InMemoryProfileRepository(ref.watch(authRepositoryProvider));
});

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  if (Env.hasSupabase) return SupabaseAdminRepository(Supabase.instance.client);
  final repo = InMemoryAdminRepository(
    ref.watch(authRepositoryProvider),
    ref.watch(profileRepositoryProvider) as InMemoryProfileRepository,
  );
  ref.onDispose(repo.dispose);
  return repo;
});

/// Who is signed in, where they are in onboarding, and whether they are an admin.
/// The router listens to this.
class Session extends ChangeNotifier {
  Session(this.auth, this.profiles, this.admin) {
    _sub = auth.changes.listen((_) => refresh());
    refresh();
  }

  final AuthRepository auth;
  final ProfileRepository profiles;
  final AdminRepository admin;
  late final StreamSubscription<AuthUser?> _sub;

  Profile? profile;
  AdminAccess adminAccess = AdminAccess.notAdmin;
  bool loadFailed = false;

  AuthUser? get user => auth.currentUser;

  /// Got in with a reset code or link and has not chosen a new password yet.
  bool get mustSetPassword => auth.mustSetPassword;

  /// Keeps the person on the new-password page while it shows "Password changed", until they
  /// tap Continue. Not kept if the app is closed: by then the password is already changed.
  bool get showingPasswordChanged => _showingPasswordChanged;
  bool _showingPasswordChanged = false;

  set showingPasswordChanged(bool value) {
    if (_showingPasswordChanged == value) return;
    _showingPasswordChanged = value;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (auth.currentUser == null) {
      profile = null;
      adminAccess = AdminAccess.notAdmin;
      loadFailed = false;
      _showingPasswordChanged = false;
      notifyListeners();
      return;
    }
    try {
      profile = await profiles.load();
      adminAccess = await admin.access();
      loadFailed = false;
    } catch (_) {
      loadFailed = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final sessionProvider = Provider<Session>((ref) {
  final session = Session(
    ref.watch(authRepositoryProvider),
    ref.watch(profileRepositoryProvider),
    ref.watch(adminRepositoryProvider),
  );
  ref.onDispose(session.dispose);
  return session;
});

/// A photo the person picked: its file name (for the type check) and bytes.
class PickedPhoto {
  const PickedPhoto(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

typedef PhotoPicker = Future<PickedPhoto?> Function({required bool camera});

/// Opens the camera or the photo library. Tests replace it.
final photoPickerProvider = Provider<PhotoPicker>((ref) {
  return ({required bool camera}) async {
    final file = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    return PickedPhoto(file.name, await file.readAsBytes());
  };
});
