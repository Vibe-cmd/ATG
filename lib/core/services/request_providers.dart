import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../models/nearby_mechanic.dart';
import '../models/request_models.dart';
import 'nearby_repository.dart';
import 'request_media_repository.dart';
import 'providers.dart';
import 'request_repository.dart';
import 'routing_service.dart';
import 'session_providers.dart';
import '../utils/result.dart';

final nearbyRepositoryProvider = Provider<NearbyRepository>(
  (ref) => SupabaseNearbyRepository(ref.watch(supabaseClientProvider)),
);

final requestMediaRepositoryProvider = Provider<RequestMediaRepository>(
  (ref) => SupabaseRequestMediaRepository(ref.watch(supabaseClientProvider)),
);

final requestRepositoryProvider = Provider<RequestRepository>(
  (ref) => SupabaseRequestRepository(ref.watch(supabaseClientProvider)),
);

/// How long the client waits before the search widens (DESIGN.md section 6:
/// 90 s by default). The Demo menu shortens it so escalation can be shown.
class EscalationInterval extends Notifier<Duration> {
  @override
  Duration build() => const Duration(seconds: 90);

  void set(Duration value) => state = value;
}

final escalationIntervalProvider =
    NotifierProvider<EscalationInterval, Duration>(EscalationInterval.new);

// Nearby mechanics --------------------------------------------------------

/// A nearby search. Equal queries share one result, so moving the simulated
/// position by a few metres does not call the server again: coordinates are
/// rounded to four decimals (about 10 m).
class NearbyQuery {
  NearbyQuery(LatLng at, this.radiusKm)
    : lat = (at.latitude * 10000).round() / 10000,
      lng = (at.longitude * 10000).round() / 10000;

  final double lat;
  final double lng;
  final double radiusKm;

  LatLng get at => LatLng(lat, lng);

  @override
  bool operator ==(Object other) =>
      other is NearbyQuery &&
      other.lat == lat &&
      other.lng == lng &&
      other.radiusKm == radiusKm;

  @override
  int get hashCode => Object.hash(lat, lng, radiusKm);
}

/// Every approved, online mechanic within the radius (all specialities). The
/// screen ranks and filters them with `rankMechanics`.
final nearbyMechanicsProvider = FutureProvider.autoDispose
    .family<List<NearbyMechanic>, NearbyQuery>((ref, query) async {
      final result = await ref
          .read(nearbyRepositoryProvider)
          .nearby(query.at, radiusKm: query.radiusKm);
      return result.when(
        ok: (list) => list,
        err: (f) => throw ProfileLoadException(f),
      );
    });

/// Route (or straight-line guess) between two points, for the ETA pill.
final routeProvider = FutureProvider.autoDispose
    .family<RouteResult, ({LatLng from, LatLng to})>(
      (ref, ends) => ref.read(routingServiceProvider).route(ends.from, ends.to),
    );

// Requests (client side) -----------------------------------------------------

/// The signed-in client's open request, or null. Home uses it to offer a way
/// back to a request in progress; the SOS button uses it to avoid a duplicate.
final activeRequestProvider = StreamProvider<ServiceRequest?>((ref) async* {
  final uid = await ref.watch(sessionUserIdProvider.future);
  if (uid == null) {
    yield null;
    return;
  }
  yield* ref.watch(requestRepositoryProvider).watchActiveForClient(uid);
});

/// One request, kept fresh.
final requestByIdProvider = StreamProvider.family<ServiceRequest?, String>(
  (ref, id) => ref.watch(requestRepositoryProvider).watchRequest(id),
);

/// How many mechanics were offered a request at its current search level.
final offeredCountProvider = FutureProvider.autoDispose
    .family<int, ({String id, int level})>((ref, key) async {
      final result = await ref
          .read(requestRepositoryProvider)
          .countOffered(key.id);
      return result.valueOrNull ?? 0;
    });

/// The mechanic's details for a client, or the client's for a mechanic, once
/// accepted.
final counterpartProvider = FutureProvider.autoDispose
    .family<Counterpart, String>((ref, id) async {
      final result = await ref.read(requestRepositoryProvider).counterpart(id);
      return result.when(
        ok: (c) => c,
        err: (f) => throw ProfileLoadException(f),
      );
    });

// Requests (mechanic side) ---------------------------------------------------

/// Cards waiting for this mechanic. Empty when signed out.
final incomingCardsProvider = StreamProvider<List<RequestCandidate>>((
  ref,
) async* {
  final uid = await ref.watch(sessionUserIdProvider.future);
  if (uid == null) {
    yield const [];
    return;
  }
  yield* ref.watch(requestRepositoryProvider).watchPendingCards(uid);
});

/// The job this mechanic has accepted and not finished, or null.
final activeJobProvider = StreamProvider<ServiceRequest?>((ref) async* {
  final uid = await ref.watch(sessionUserIdProvider.future);
  if (uid == null) {
    yield null;
    return;
  }
  yield* ref.watch(requestRepositoryProvider).watchActiveJob(uid);
});

/// The bytes of a stored photo or voice note, loaded once per path. A failure
/// stays a [Result] so the screen can say so and offer a retry.
final requestMediaProvider = FutureProvider.autoDispose
    .family<Result<Uint8List>, String>(
      (ref, path) => ref.watch(requestMediaRepositoryProvider).download(path),
    );
