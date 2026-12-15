import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';

import '../utils/geo.dart';
import '../utils/log.dart';

class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceKm,
    required this.durationMin,
    this.isEstimate = false,
  });

  final List<LatLng> points;
  final double distanceKm;
  final double durationMin;

  /// True for the straight-line guess, so the UI can say "about".
  final bool isEstimate;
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
      isEstimate: true,
    );
  }
}

typedef HttpGet = Future<String> Function(Uri uri);

Future<String> _plainGet(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4)
    ..userAgent = 'com.atg.anytimegarage';
  try {
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 5));
    final response = await request.close().timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) {
      throw HttpException('routing answered ${response.statusCode}');
    }
    return await response.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
}

/// Reads an OSRM `route` answer (GeoJSON geometry). Throws a
/// [FormatException] when it is not a usable route.
RouteResult parseOsrmRoute(String body) {
  final json = jsonDecode(body);
  if (json is! Map || json['code'] != 'Ok') {
    throw const FormatException('no route');
  }
  final routes = json['routes'];
  if (routes is! List || routes.isEmpty || routes.first is! Map) {
    throw const FormatException('no route');
  }
  final route = routes.first as Map;
  final coordinates = (route['geometry'] as Map?)?['coordinates'];
  if (coordinates is! List || coordinates.length < 2) {
    throw const FormatException('no geometry');
  }
  final points = <LatLng>[
    for (final c in coordinates)
      if (c is List && c.length >= 2)
        LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
  ];
  return RouteResult(
    points: points,
    distanceKm: (route['distance'] as num).toDouble() / 1000,
    durationMin: (route['duration'] as num).toDouble() / 60,
  );
}

/// The OSRM public demo server (keyless). Anything can go wrong on a public
/// server, so wrap it in [FallbackRoutingService].
class OsrmRoutingService implements RoutingService {
  OsrmRoutingService({
    HttpGet? get,
    this.baseUrl = 'https://router.project-osrm.org',
  }) : _get = get ?? _plainGet;

  final HttpGet _get;
  final String baseUrl;

  @override
  Future<RouteResult> route(LatLng from, LatLng to) async {
    final uri = Uri.parse(
      '$baseUrl/route/v1/driving/'
      '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
      '?overview=simplified&geometries=geojson',
    );
    return parseOsrmRoute(await _get(uri));
  }
}

/// Tries [primary], and on any failure (offline, blocked, slow, odd answer)
/// quietly uses [fallback]. The map screen and its ETA never break.
class FallbackRoutingService implements RoutingService {
  const FallbackRoutingService(this.primary, this.fallback);

  final RoutingService primary;
  final RoutingService fallback;

  @override
  Future<RouteResult> route(LatLng from, LatLng to) async {
    try {
      return await primary.route(from, to).timeout(const Duration(seconds: 7));
    } on Object catch (e) {
      log('routing', 'falling back to a straight line: ${e.runtimeType}');
      return fallback.route(from, to);
    }
  }
}
