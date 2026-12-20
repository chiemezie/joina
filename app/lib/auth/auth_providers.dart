import 'dart:typed_data';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../config/env.dart';
import '../profile/in_memory_profile_repository.dart';
import '../profile/profile.dart';
import '../profile/supabase_profile_repository.dart';
import 'auth_repository.dart';
import 'in_memory_auth_repository.dart';
import 'supabase_auth_repository.dart';

/// Supabase when the build has keys; otherwise the in-memory version (codes are 123456), so a local
/// build can still be clicked through.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (Env.hasSupabase) return SupabaseAuthRepository(Supabase.instance.client);
  return InMemoryAuthRepository();
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  if (Env.hasSupabase) return SupabaseProfileRepository(Supabase.instance.client);
  return InMemoryProfileRepository(ref.watch(authRepositoryProvider));
});

/// Who is signed in and where they are in onboarding. The router listens to this.
class Session extends ChangeNotifier {
  Session(this.auth, this.profiles) {
    _sub = auth.changes.listen((_) => refresh());
    refresh();
  }

  final AuthRepository auth;
  final ProfileRepository profiles;
  late final StreamSubscription<AuthUser?> _sub;

  Profile? profile;
  bool loadFailed = false;

  AuthUser? get user => auth.currentUser;

  Future<void> refresh() async {
    if (auth.currentUser == null) {
      profile = null;
      loadFailed = false;
      notifyListeners();
      return;
    }
    try {
      profile = await profiles.load();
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
  final session = Session(ref.watch(authRepositoryProvider), ref.watch(profileRepositoryProvider));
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
