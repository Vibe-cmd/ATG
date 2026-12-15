import 'package:latlong2/latlong.dart';

/// Moves a marker along a route at a speed with a time-warp factor.
/// There is no live version. `SimMover` (with unit tests) is built in Phase 4.
abstract interface class MoverService {
  Stream<LatLng> follow(
    List<LatLng> route, {
    required double speedKmh,
    double timeWarp = 1,
  });
}
