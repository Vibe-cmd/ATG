import 'package:latlong2/latlong.dart';

import '../utils/geo.dart';

class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceKm,
    required this.durationMin,
  });

  final List<LatLng> points;
  final double distanceKm;
  final double durationMin;
}

/// Route and ETA between two points.
abstract interface class RoutingService {
  Future<RouteResult> route(LatLng from, LatLng to);
}

/// Straight line at a typical urban speed. Also the fallback when OSRM is
/// unreachable, so the map screen never breaks in the demo.
class StraightLineRoutingService implements RoutingService {
  const StraightLineRoutingService({this.speedKmh = 25});

  final double speedKmh;

  @override
  Future<RouteResult> route(LatLng from, LatLng to) async {
    final km = haversineKm(from, to);
    return RouteResult(
      points: [from, to],
      distanceKm: km,
      durationMin: km / speedKmh * 60,
    );
  }
}

/// OSRM public server. Built in Phase 3.
class OsrmRoutingService implements RoutingService {
  @override
  Future<RouteResult> route(LatLng from, LatLng to) =>
      throw UnimplementedError('OSRM routing is built in Phase 3.');
}
