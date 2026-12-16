import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../models/job_models.dart';
import '../utils/result.dart';
import 'job_repository.dart';
import 'mover_service.dart';
import 'providers.dart';
import 'realtime_service.dart';
import 'routing_service.dart';
import 'session_providers.dart';

final jobRepositoryProvider = Provider<JobRepository>(
  (ref) => SupabaseJobRepository(ref.watch(supabaseClientProvider)),
);

/// How fast simulated time runs: x1, x5 or x10 (DESIGN.md Demo Director). It
/// speeds up the simulated mechanic's trip; the Demo menu sets it.
class TimeWarp extends Notifier<double> {
  @override
  double build() => 1;

  void set(double value) => state = value;
}

final timeWarpProvider = NotifierProvider<TimeWarp, double>(TimeWarp.new);

final moverServiceProvider = Provider<MoverService>((ref) => const SimMover());

/// The route of a live job. One call per trip, so both profiles try the
/// street route and quietly use a straight line if the server is unreachable.
final jobRoutingServiceProvider = Provider<RoutingService>(
  (ref) => FallbackRoutingService(
    OsrmRoutingService(),
    const StraightLineRoutingService(),
  ),
);

/// The street route (or a straight line) a mechanic drives to the client.
final jobRouteProvider = FutureProvider.autoDispose
    .family<RouteResult, ({LatLng from, LatLng to})>(
      (ref, ends) =>
          ref.read(jobRoutingServiceProvider).route(ends.from, ends.to),
    );

// Live position ---------------------------------------------------------------

/// Positions sent on `loc:{request_id}` by the other device.
Stream<LocationFix> _fixes(RealtimeService rt, String requestId, String role) =>
    rt
        .subscribe(locChannel(requestId))
        .map(LocationFix.tryParse)
        .where((f) => f != null && f.role == role)
        .cast<LocationFix>();

/// The channel name of one job's live positions.
String locChannel(String requestId) => 'loc:$requestId';

/// The mechanic's live position, as the client sees it.
final mechanicFixProvider = StreamProvider.autoDispose
    .family<LocationFix, String>(
      (ref, id) => _fixes(ref.watch(realtimeServiceProvider), id, 'mechanic'),
    );

/// The client's live position, as the mechanic sees it.
final clientFixProvider = StreamProvider.autoDispose
    .family<LocationFix, String>(
      (ref, id) => _fixes(ref.watch(realtimeServiceProvider), id, 'client'),
    );

// Chat ---------------------------------------------------------------------------

final messagesProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, String>(
      (ref, id) => ref.watch(jobRepositoryProvider).watchMessages(id),
    );

/// Unread messages from the other party on one job (the badge on the chat pill).
final unreadCountProvider = Provider.autoDispose.family<int, String>((ref, id) {
  final me = ref.watch(sessionUserIdProvider).value;
  final messages = ref.watch(messagesProvider(id)).value;
  if (me == null || messages == null) return 0;
  return unreadFrom(messages, me);
});

// Quote, payment, review ---------------------------------------------------------

/// The job's latest quote.
final quoteProvider = StreamProvider.autoDispose.family<Quote?, String>(
  (ref, id) => ref.watch(jobRepositoryProvider).watchQuote(id),
);

final paymentProvider = StreamProvider.autoDispose
    .family<PaymentRecord?, String>(
      (ref, id) => ref.watch(jobRepositoryProvider).watchPayment(id),
    );

/// The client's start code for a job, or null.
final startCodeProvider = FutureProvider.autoDispose.family<String?, String>((
  ref,
  id,
) async {
  final result = await ref.read(jobRepositoryProvider).startCode(id);
  return result.valueOrNull;
});

/// The rating the client gave, or null if the job is not reviewed yet.
final reviewRatingProvider = FutureProvider.autoDispose.family<int?, String>((
  ref,
  id,
) async {
  final result = await ref.read(jobRepositoryProvider).reviewRating(id);
  return result.valueOrNull;
});

// History and earnings ------------------------------------------------------------

/// Finished jobs for one side (true = the mechanic's own history).
final historyProvider = FutureProvider.autoDispose.family<List<JobEntry>, bool>(
  (ref, asMechanic) async {
    final result = await ref
        .read(jobRepositoryProvider)
        .history(asMechanic: asMechanic);
    return result.when(ok: (l) => l, err: (f) => throw HistoryException(f));
  },
);

class HistoryException implements Exception {
  const HistoryException(this.failure);

  final Failure failure;
}

/// One finished job from the history list, or null if it is not there (yet).
final jobEntryProvider = FutureProvider.autoDispose
    .family<JobEntry?, ({String id, bool asMechanic})>((ref, key) async {
      final list = await ref.watch(historyProvider(key.asMechanic).future);
      for (final e in list) {
        if (e.requestId == key.id) return e;
      }
      return null;
    });

/// The newest completed job the client has not paid for, or null. Home uses it
/// to offer "Pay now" when the client left the app before paying.
final payableJobProvider = FutureProvider.autoDispose<JobEntry?>((ref) async {
  final list = await ref.watch(historyProvider(false).future);
  for (final e in list) {
    if (e.needsPayment) return e;
  }
  return null;
});

/// What customers paid this mechanic today.
final earningsTodayProvider = FutureProvider.autoDispose<double>((ref) async {
  final result = await ref.read(jobRepositoryProvider).earningsToday();
  return result.valueOrNull ?? 0;
});
