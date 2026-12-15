import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_role.dart';
import '../models/profile.dart';
import '../utils/result.dart';
import 'auth_repository.dart';
import 'backend_service.dart';
import 'profile_repository.dart';
import 'providers.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider)),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => SupabaseProfileRepository(ref.watch(supabaseClientProvider)),
);

final backendServiceProvider = Provider<BackendService>(
  (ref) => SupabaseBackendService(ref.watch(supabaseClientProvider)),
);

/// The signed-in user id (null when signed out). Starts with the restored
/// session, so a returning user does not flash the welcome screen.
final sessionUserIdProvider = StreamProvider<String?>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.currentUserId;
  yield* repo.userIdChanges.distinct();
});

/// Thrown into the provider state when the profile cannot be loaded.
class ProfileLoadException implements Exception {
  const ProfileLoadException(this.failure);
  final Failure failure;

  @override
  String toString() => failure.message;
}

/// The signed-in user's profile, or null when signed out.
class ProfileController extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final uid = await ref.watch(sessionUserIdProvider.future);
    if (uid == null) return null;
    final result = await ref.read(profileRepositoryProvider).fetchMine(uid);
    return result.when(
      ok: (profile) => profile,
      err: (failure) => throw ProfileLoadException(failure),
    );
  }

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  /// Re-reads the profile without a loading state, so the router does not
  /// bounce through the splash screen (used after the roles change).
  Future<void> refresh() async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) return;
    final result = await ref.read(profileRepositoryProvider).fetchMine(uid);
    if (!ref.mounted) return;
    if (result case Ok(:final value)) state = AsyncData(value);
  }

  /// Saves edits and publishes the updated profile.
  Future<Result<Profile>> updateDetails({
    String? fullName,
    String? phone,
    bool? phoneVerified,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) {
      return const Err(Failure(FailureKind.permission, 'You are signed out.'));
    }
    final result = await ref
        .read(profileRepositoryProvider)
        .updateDetails(
          uid,
          fullName: fullName,
          phone: phone,
          phoneVerified: phoneVerified,
          emergencyContactName: emergencyContactName,
          emergencyContactPhone: emergencyContactPhone,
        );
    if (result case Ok(:final value)) state = AsyncData(value);
    return result;
  }

  Future<Result<Profile>> switchRole(AppRole role) async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) {
      return const Err(Failure(FailureKind.permission, 'You are signed out.'));
    }
    final result = await ref
        .read(profileRepositoryProvider)
        .setActiveRole(uid, role);
    if (result case Ok(:final value)) state = AsyncData(value);
    return result;
  }
}

final profileProvider = AsyncNotifierProvider<ProfileController, Profile?>(
  ProfileController.new,
);
