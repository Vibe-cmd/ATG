import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const double _earthRadiusKm = 6371.0088;

/// Great-circle distance in kilometres. Mirrors the SQL `haversine_km`
/// added in Phase 3, so the app and the database agree.
double haversineKm(LatLng a, LatLng b) {
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * _earthRadiusKm * math.asin(math.min(1, math.sqrt(h)));
}
