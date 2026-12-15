import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/mechanic.dart';
import '../utils/result.dart';
import 'admin_repository.dart';
import 'document_image_source.dart';
import 'location_providers.dart';
import 'mechanic_repository.dart';
import 'providers.dart';
import 'session_providers.dart';

final mechanicRepositoryProvider = Provider<MechanicRepository>(
  (ref) => SupabaseMechanicRepository(ref.watch(supabaseClientProvider)),
);

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => SupabaseAdminRepository(ref.watch(supabaseClientProvider)),
);

const _signedOut = Failure(FailureKind.permission, 'You are signed out.');

/// The signed-in user's own mechanic application (null if they never applied).
class MechanicController extends AsyncNotifier<MechanicProfile?> {
  @override
  Future<MechanicProfile?> build() async {
    final uid = await ref.watch(sessionUserIdProvider.future);
    if (uid == null) return null;
    final result = await ref.read(mechanicRepositoryProvider).fetchMine(uid);
    return result.when(ok: (m) => m, err: (f) => throw ProfileLoadException(f));
  }

  /// Re-reads quietly (no spinner), for pull-to-refresh and after submitting.
  Future<void> refresh() async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) return;
    final result = await ref.read(mechanicRepositoryProvider).fetchMine(uid);
    if (!ref.mounted) return;
    if (result case Ok(:final value)) state = AsyncData(value);
    ref.invalidate(myDocumentsProvider);
  }

  /// Sends the details and every chosen document, then re-reads everything.
  /// Documents the mechanic did not change are not sent again.
  Future<Result<void>> submit(
    MechanicApplication application,
    Map<DocType, PickedImage> images,
  ) async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) return const Err(_signedOut);
    final repo = ref.read(mechanicRepositoryProvider);

    final sent = await repo.submitApplication(application);
    if (sent case Err(:final failure)) return Err(failure);

    for (final entry in images.entries) {
      final doc = await repo.submitDocument(uid, entry.key, entry.value);
      if (doc case Err(:final failure)) {
        await refresh();
        return Err(failure);
      }
    }

    // The account now holds the mechanic role: refresh it without a spinner
    // so the router does not bounce through the splash screen.
    await ref.read(profileProvider.notifier).refresh();
    await refresh();
    return const Ok(null);
  }

  Future<Result<void>> setOnline(bool online) async {
    final location = ref.read(locationProvider);
    final result = await ref
        .read(mechanicRepositoryProvider)
        .setOnline(
          online,
          lat: online ? location.position.latitude : null,
          lng: online ? location.position.longitude : null,
        );
    if (result is Ok) await refresh();
    return result;
  }
}

final mechanicProvider =
    AsyncNotifierProvider<MechanicController, MechanicProfile?>(
      MechanicController.new,
    );

/// The mechanic's own uploaded documents and how each was reviewed.
final myDocumentsProvider = FutureProvider<List<MechanicDocument>>((ref) async {
  final uid = await ref.watch(sessionUserIdProvider.future);
  if (uid == null) return const [];
  final result = await ref
      .read(mechanicRepositoryProvider)
      .fetchMyDocuments(uid);
  return result.when(
    ok: (docs) => docs,
    err: (f) => throw ProfileLoadException(f),
  );
});

// Admin -------------------------------------------------------------------

/// Every mechanic application, for the verification queue.
class AdminQueueController extends AsyncNotifier<List<MechanicProfile>> {
  @override
  Future<List<MechanicProfile>> build() async {
    final result = await ref.read(adminRepositoryProvider).listMechanics();
    return result.when(
      ok: (list) => list,
      err: (f) => throw ProfileLoadException(f),
    );
  }

  Future<void> refresh() async {
    final result = await ref.read(adminRepositoryProvider).listMechanics();
    if (!ref.mounted) return;
    if (result case Ok(:final value)) state = AsyncData(value);
  }
}

final adminQueueProvider =
    AsyncNotifierProvider<AdminQueueController, List<MechanicProfile>>(
      AdminQueueController.new,
    );

/// One mechanic's details as the admin sees them: the profile row plus the
/// documents with signed links.
class AdminMechanicView {
  const AdminMechanicView({required this.mechanic, required this.documents});

  final MechanicProfile mechanic;
  final List<MechanicDocument> documents;

  bool get requiredDocsApproved => DocType.requiredTypes.every(
    (t) => documents.any(
      (d) => d.docType == t && d.reviewStatus == ReviewStatus.approved,
    ),
  );
}

class AdminMechanicController extends AsyncNotifier<AdminMechanicView> {
  AdminMechanicController(this.mechanicId);

  final String mechanicId;

  @override
  Future<AdminMechanicView> build() => _load();

  Future<AdminMechanicView> _load() async {
    final repo = ref.read(adminRepositoryProvider);
    final mechanic = await repo.fetchMechanic(mechanicId);
    final docs = await repo.fetchDocuments(mechanicId);
    if (mechanic case Err(:final failure)) throw ProfileLoadException(failure);
    if (docs case Err(:final failure)) throw ProfileLoadException(failure);
    return AdminMechanicView(
      mechanic: (mechanic as Ok<MechanicProfile>).value,
      documents: (docs as Ok<List<MechanicDocument>>).value,
    );
  }

  Future<void> _refresh() async {
    try {
      final view = await _load();
      if (!ref.mounted) return;
      state = AsyncData(view);
    } on Object {
      // Keep showing what we have; the decision itself already succeeded.
    }
    ref.read(adminQueueProvider.notifier).refresh();
  }

  Future<Result<void>> reviewDocument(
    String documentId,
    ReviewStatus status, {
    String? note,
  }) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .reviewDocument(documentId, status, note: note);
    if (result is Ok) await _refresh();
    return result;
  }

  Future<Result<void>> decide(
    Verification verification, {
    String? reason,
  }) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .setVerification(mechanicId, verification, reason: reason);
    if (result is Ok) await _refresh();
    return result;
  }
}

final adminMechanicProvider =
    AsyncNotifierProvider.family<
      AdminMechanicController,
      AdminMechanicView,
      String
    >(AdminMechanicController.new);
