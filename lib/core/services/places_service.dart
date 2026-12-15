import 'package:latlong2/latlong.dart';

enum PlaceKind { fuel, charging, hospital }

class Place {
  const Place({
    required this.id,
    required this.kind,
    required this.name,
    required this.point,
  });

  final String id;
  final PlaceKind kind;
  final String name;
  final LatLng point;
}

/// Fuel stations, chargers and hospitals.
abstract interface class PlacesService {
  Future<List<Place>> nearby(PlaceKind kind, LatLng center, {double radiusKm});
}

/// Reads a bundled list (`assets/data/pune_places.json`, built in Phase 5) so
/// it works with the network off. Empty until Phase 5 fills the data.
class CachedPlacesService implements PlacesService {
  const CachedPlacesService([this._places = const []]);

  final List<Place> _places;

  @override
  Future<List<Place>> nearby(
    PlaceKind kind,
    LatLng center, {
    double radiusKm = 5,
  }) async => _places.where((p) => p.kind == kind).toList();
}

/// Overpass API. Built in Phase 5.
class OverpassPlacesService implements PlacesService {
  @override
  Future<List<Place>> nearby(
    PlaceKind kind,
    LatLng center, {
    double radiusKm = 5,
  }) => throw UnimplementedError('Overpass places are built in Phase 5.');
}
