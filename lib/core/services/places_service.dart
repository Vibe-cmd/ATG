import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import '../utils/log.dart';
import 'overpass_places.dart';

export '../models/place.dart';

/// Fuel stations, chargers and hospitals near a point, nearest first.
abstract interface class PlacesService {
  Future<List<PlaceHit>> nearby(
    PlaceKind kind,
    LatLng center, {
    double radiusKm = 10,
  });
}

/// Where the bundled list lives (`tools/fetch_pune_places.dart` writes it).
const placesAsset = 'assets/data/pune_places.json';

/// Reads a list of places the app carries with it, so it works with the
/// network off. [loader] returns the whole list; it is read once.
class CachedPlacesService implements PlacesService {
  CachedPlacesService(this._loader);

  /// The list bundled in the app.
  CachedPlacesService.bundled()
    : _loader = (() async =>
          parsePlacesFile(await rootBundle.loadString(placesAsset)));

  /// A fixed list, for tests and previews.
  CachedPlacesService.fixed(List<Place> places)
    : _loader = (() async => places);

  final Future<List<Place>> Function() _loader;
  Future<List<Place>>? _all;

  @override
  Future<List<PlaceHit>> nearby(
    PlaceKind kind,
    LatLng center, {
    double radiusKm = 10,
  }) async {
    final all = await (_all ??= _loader());
    return nearestFirst(
      all.where((p) => p.kind == kind),
      center,
      radiusKm: radiusKm,
    );
  }
}

/// Reads `assets/data/pune_places.json`:
/// `{"source": ..., "places": [ {id, k, n, lat, lng, b?, f?} ]}`.
/// Rows that are not usable places are skipped.
List<Place> parsePlacesFile(String source) {
  final json = jsonDecode(source);
  if (json is! Map || json['places'] is! List) {
    throw const FormatException('not a places file');
  }
  return [for (final row in json['places'] as List) ?Place.fromJson(row)];
}

/// Asks Overpass for places around the point (live profile). Slow or
/// unreachable servers surface as an exception, so wrap it in
/// [FallbackPlacesService].
class OverpassPlacesService implements PlacesService {
  OverpassPlacesService({
    this.post = plainOverpassPost,
    this.timeout = const Duration(seconds: 8),
  });

  final OverpassPost post;
  final Duration timeout;

  @override
  Future<List<PlaceHit>> nearby(
    PlaceKind kind,
    LatLng center, {
    double radiusKm = 10,
  }) async {
    final query = overpassAroundQuery(kind, center, (radiusKm * 1000).round());
    final places = await fetchPlaces(
      query,
      kind: kind,
      post: post,
    ).timeout(timeout);
    return nearestFirst(places, center, radiusKm: radiusKm);
  }
}

/// Tries [primary]; when it fails, or finds nothing, answers from [fallback].
/// The Fuel and Emergency screens never show an error for a slow network.
class FallbackPlacesService implements PlacesService {
  const FallbackPlacesService(this.primary, this.fallback);

  final PlacesService primary;
  final PlacesService fallback;

  @override
  Future<List<PlaceHit>> nearby(
    PlaceKind kind,
    LatLng center, {
    double radiusKm = 10,
  }) async {
    try {
      final hits = await primary.nearby(kind, center, radiusKm: radiusKm);
      if (hits.isNotEmpty) return hits;
    } on Object catch (e) {
      log(
        'places',
        'live lookup failed (${e.runtimeType}); using the bundled list',
      );
    }
    return fallback.nearby(kind, center, radiusKm: radiusKm);
  }
}
