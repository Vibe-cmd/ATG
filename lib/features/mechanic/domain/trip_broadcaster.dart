import 'package:latlong2/latlong.dart';

import '../../../core/models/job_models.dart';
import '../../../core/services/mover_service.dart';

/// Decides when a moving mechanic's position goes out (DESIGN.md section 6):
/// a broadcast on `loc:{request_id}` every 2 seconds, and the last point saved
/// to the database every 15 seconds. The mover ticks more often (smooth on the
/// mechanic's own screen); this throttles it. The clock is injected so a test
/// controls time.
class TripBroadcaster {
  TripBroadcaster({
    required this.send,
    required this.save,
    this.sendEvery = const Duration(seconds: 2),
    this.saveEvery = const Duration(seconds: 15),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Future<void> Function(LocationFix fix) send;
  final Future<void> Function(LatLng point) save;
  final Duration sendEvery;
  final Duration saveEvery;
  final DateTime Function() _clock;

  DateTime? _lastSend;
  DateTime? _lastSave;

  /// Handles one fix. The first fix and the last (`done`) always go out.
  /// [timeWarp] is the current simulated speed-up, so the ETA the client shows
  /// is the real time left.
  void onFix(MoverFix fix, {double timeWarp = 1}) {
    final now = _clock();
    final last = _lastSend;
    if (last == null || fix.done || now.difference(last) >= sendEvery) {
      _lastSend = now;
      send(
        LocationFix(
          role: 'mechanic',
          point: fix.point,
          at: now.toUtc(),
          speedKmh: fix.speedKmh * timeWarp,
          etaMin: etaMinutes(fix.remainingKm, fix.speedKmh, timeWarp: timeWarp),
          leftKm: fix.remainingKm,
        ),
      );
    }
    final lastSaved = _lastSave;
    if (lastSaved == null ||
        fix.done ||
        now.difference(lastSaved) >= saveEvery) {
      _lastSave = now;
      save(fix.point);
    }
  }
}
