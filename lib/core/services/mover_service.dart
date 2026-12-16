import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../utils/geo.dart';

/// One step of a trip: where the marker is and how much road is left.
class MoverFix {
  const MoverFix({
    required this.point,
    required this.traveledKm,
    required this.remainingKm,
    required this.speedKmh,
    this.done = false,
  });

  final LatLng point;
  final double traveledKm;
  final double remainingKm;

  /// The speed on the road (without time warp).
  final double speedKmh;

  /// True on the last fix, at the end of the route.
  final bool done;
}

/// Moves a marker along a route at a speed with a time-warp factor
/// (DESIGN.md section 6). The live app uses the phone's GPS instead; this is
/// the simulated mover for the demo.
abstract interface class MoverService {
  /// Emits a fix at the start, one per tick, and a last one with `done` at the
  /// end. [timeWarp] is read on every tick, so the Demo menu can change it
  /// while a trip is running.
  Stream<MoverFix> follow(
    List<LatLng> route, {
    required double speedKmh,
    double Function()? timeWarp,
  });
}

/// A polyline measured in kilometres, so a distance along the road maps to a
/// point on the map.
class RouteWalker {
  RouteWalker(List<LatLng> points)
    : points = List.unmodifiable(points),
      _cumulative = _measure(points);

  final List<LatLng> points;
  final List<double> _cumulative;

  static List<double> _measure(List<LatLng> pts) {
    final out = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      out.add(out.last + haversineKm(pts[i - 1], pts[i]));
    }
    return out;
  }

  double get totalKm => _cumulative.isEmpty ? 0 : _cumulative.last;

  /// The point [km] along the route, clamped to its two ends.
  LatLng pointAt(double km) {
    if (points.isEmpty) return const LatLng(0, 0);
    if (km <= 0 || points.length == 1) return points.first;
    if (km >= totalKm) return points.last;
    var i = 1;
    while (i < _cumulative.length - 1 && _cumulative[i] < km) {
      i++;
    }
    final segment = _cumulative[i] - _cumulative[i - 1];
    if (segment <= 0) return points[i];
    final t = (km - _cumulative[i - 1]) / segment;
    final a = points[i - 1];
    final b = points[i];
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }
}

/// Minutes left for [remainingKm] at [speedKmh] with [timeWarp]: real time, so
/// at x5 the clock falls five times as fast. Never below zero.
double etaMinutes(double remainingKm, double speedKmh, {double timeWarp = 1}) {
  final v = speedKmh * timeWarp;
  if (v <= 0 || remainingKm <= 0) return 0;
  return remainingKm / v * 60;
}

/// The simulated mover. Each [tick] it advances `speed x warp x tick` along
/// the route. Time is counted in ticks, not read from a clock, so a test with
/// fake time is exact.
class SimMover implements MoverService {
  const SimMover({this.tick = const Duration(seconds: 1)});

  final Duration tick;

  @override
  Stream<MoverFix> follow(
    List<LatLng> route, {
    required double speedKmh,
    double Function()? timeWarp,
  }) {
    final walker = RouteWalker(route);
    late final StreamController<MoverFix> controller;
    Timer? timer;
    var traveled = 0.0;

    MoverFix fix({bool done = false}) => MoverFix(
      point: walker.pointAt(traveled),
      traveledKm: traveled,
      remainingKm: (walker.totalKm - traveled).clamp(0, double.infinity),
      speedKmh: speedKmh,
      done: done,
    );

    controller = StreamController<MoverFix>(
      onListen: () {
        if (route.length < 2 || walker.totalKm <= 0 || speedKmh <= 0) {
          controller.add(fix(done: true));
          controller.close();
          return;
        }
        controller.add(fix());
        timer = Timer.periodic(tick, (_) {
          final warp = (timeWarp?.call() ?? 1).clamp(0.0, 100.0);
          traveled += speedKmh * warp * tick.inMilliseconds / 3600000;
          if (traveled >= walker.totalKm) {
            traveled = walker.totalKm;
            timer?.cancel();
            controller.add(fix(done: true));
            controller.close();
          } else {
            controller.add(fix());
          }
        });
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }
}
