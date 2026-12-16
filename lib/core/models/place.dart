import 'package:latlong2/latlong.dart';

/// What a [Place] is. The names match `places_cache.kind`.
enum PlaceKind {
  fuel('fuel', 'Fuel station'),
  charging('charging', 'Charging station'),
  hospital('hospital', 'Hospital');

  const PlaceKind(this.db, this.defaultName);

  final String db;

  /// Shown when OpenStreetMap has no name for the place.
  final String defaultName;

  static PlaceKind? tryParse(Object? raw) {
    for (final k in PlaceKind.values) {
      if (k.db == raw) return k;
    }
    return null;
  }
}

/// What a fuel station sells, and the filter chips on the fuel screen. EV is
/// not sold by a pump: it selects [PlaceKind.charging] places instead.
enum FuelOption {
  petrol('petrol', 'Petrol'),
  diesel('diesel', 'Diesel'),
  cng('cng', 'CNG'),
  ev('ev', 'EV');

  const FuelOption(this.key, this.label);

  final String key;
  final String label;

  static FuelOption? tryParse(Object? raw) {
    for (final f in FuelOption.values) {
      if (f.key == raw) return f;
    }
    return null;
  }
}

/// A fuel station, charger or hospital from OpenStreetMap.
class Place {
  const Place({
    required this.id,
    required this.kind,
    required this.name,
    required this.point,
    this.brand,
    this.fuels = const {},
  });

  /// `node/123`, `way/456`: the OpenStreetMap element.
  final String id;
  final PlaceKind kind;
  final String name;
  final LatLng point;
  final String? brand;

  /// For fuel stations: what is sold (never contains [FuelOption.ev]).
  final Set<FuelOption> fuels;

  bool sells(FuelOption option) => fuels.contains(option);

  /// The compact form stored in `assets/data/pune_places.json`.
  Map<String, dynamic> toJson() => {
    'id': id,
    'k': kind.db,
    'n': name,
    'lat': point.latitude,
    'lng': point.longitude,
    if (brand != null) 'b': brand,
    if (fuels.isNotEmpty) 'f': [for (final f in fuels) f.key]..sort(),
  };

  /// Returns null for a row that is not a usable place.
  static Place? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = PlaceKind.tryParse(raw['k']);
    final lat = raw['lat'];
    final lng = raw['lng'];
    final id = raw['id'];
    if (kind == null || lat is! num || lng is! num || id is! String) {
      return null;
    }
    final name = raw['n'];
    final brand = raw['b'];
    return Place(
      id: id,
      kind: kind,
      name: name is String && name.trim().isNotEmpty
          ? name.trim()
          : kind.defaultName,
      point: LatLng(lat.toDouble(), lng.toDouble()),
      brand: brand is String && brand.trim().isNotEmpty ? brand.trim() : null,
      fuels: {
        for (final f in raw['f'] as List? ?? const []) ?FuelOption.tryParse(f),
      },
    );
  }
}

/// A place with its distance from where the user is.
class PlaceHit {
  const PlaceHit(this.place, this.distanceKm);

  final Place place;
  final double distanceKm;
}
