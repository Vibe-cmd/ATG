import 'package:latlong2/latlong.dart';

import '../utils/geo.dart';

/// A named Pune locality used for the simulated position and, later, seed data.
class PuneArea {
  const PuneArea(this.name, this.point);

  final String name;
  final LatLng point;
}

/// Area centres from `DESIGN.md` section 6, checked against OpenStreetMap in
/// Phase 3 (each point reverse-geocoded to its own locality). Three were moved:
/// Wakad (the first guess fell in Tathawade), Kothrud (in Erandwane) and
/// Hadapsar (on a Magarpatta back road, 1.9 km from Hadapsar proper).
const puneAreas = <PuneArea>[
  PuneArea('Baner', LatLng(18.5590, 73.7868)),
  PuneArea('Shivajinagar', LatLng(18.5308, 73.8474)),
  PuneArea('Kothrud', LatLng(18.5073, 73.8057)),
  PuneArea('Aundh', LatLng(18.5580, 73.8075)),
  PuneArea('Viman Nagar', LatLng(18.5679, 73.9143)),
  PuneArea('Kharadi', LatLng(18.5515, 73.9348)),
  PuneArea('Hadapsar', LatLng(18.4995, 73.9405)),
  PuneArea('Swargate', LatLng(18.5018, 73.8636)),
  PuneArea('Katraj', LatLng(18.4575, 73.8677)),
  PuneArea('Hinjewadi', LatLng(18.5912, 73.7389)),
  PuneArea('Wakad', LatLng(18.5924, 73.7616)),
  PuneArea('Pimpri', LatLng(18.6279, 73.8009)),
  PuneArea('Koregaon Park', LatLng(18.5362, 73.8940)),
  PuneArea('Deccan', LatLng(18.5167, 73.8400)),
];

/// Default simulated position: Baner Road, the setting of demo scene 1.
const defaultPunePosition = LatLng(18.5590, 73.7868);

/// The nearest named area to [point] (straight-line), for the "Baner Road"
/// style text on Home.
PuneArea nearestPuneArea(LatLng point) {
  PuneArea best = puneAreas.first;
  var bestKm = double.infinity;
  for (final area in puneAreas) {
    final km = haversineKm(point, area.point);
    if (km < bestKm) {
      bestKm = km;
      best = area;
    }
  }
  return best;
}

/// Farther than this from every listed area and we do not claim to be in Pune.
const maxAreaDistanceKm = 20.0;

/// "Baner, Pune" for Home and the map pill, or "Outside Pune" when the point
/// is far from every listed area (the static list only covers Pune).
String areaLabel(LatLng point) {
  final area = nearestPuneArea(point);
  return haversineKm(point, area.point) <= maxAreaDistanceKm
      ? '${area.name}, Pune'
      : 'Outside Pune';
}
