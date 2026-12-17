import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// Works out how fast the phone is moving from successive position fixes, for
/// the crash detector's driving gate.
///
/// A fix arrives about every 20 m, so a parked phone sends nothing: a speed is
/// treated as stale after [staleAfter] and reads zero. That is also what makes
/// it work at a crash: the last fix before the impact still counts for a few
/// seconds, then the stopped car reads zero.
class SpeedTracker {
  SpeedTracker({
    this.staleAfter = const Duration(seconds: 12),
    this.maxPlausibleKmh = 250,
  });

  final Duration staleAfter;

  /// Faster than this between two fixes is a GPS glitch.
  final double maxPlausibleKmh;

  LatLng? _lastPoint;
  DateTime? _lastAt;
  double? _speedKmh;
  DateTime? _speedAt;

  void onFix(LatLng point, DateTime at) {
    final prev = _lastPoint;
    final prevAt = _lastAt;
    _lastPoint = point;
    _lastAt = at;
    if (prev == null || prevAt == null) return;
    final seconds = at.difference(prevAt).inMilliseconds / 1000;
    if (seconds <= 0) return;
    final kmh = haversineKm(prev, point) / seconds * 3600;
    if (kmh > maxPlausibleKmh) return;
    _speedKmh = kmh;
    _speedAt = at;
  }

  /// The speed in km/h at [now]: null until two fixes have arrived, zero once
  /// the last speed is stale.
  double? speedKmhAt(DateTime now) {
    final speed = _speedKmh;
    final at = _speedAt;
    if (speed == null || at == null) return null;
    return now.difference(at) > staleAfter ? 0 : speed;
  }

  void reset() {
    _lastPoint = null;
    _lastAt = null;
    _speedKmh = null;
    _speedAt = null;
  }
}
