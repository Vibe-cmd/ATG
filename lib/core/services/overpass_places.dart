import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import '../utils/geo.dart';

/// Reading OpenStreetMap places through the Overpass API. This file is plain
/// Dart (no Flutter), so the offline fetch tool `tools/fetch_pune_places.dart`
/// and the app use the same parser.
///
/// Data: (c) OpenStreetMap contributors, ODbL. Overpass is a free public
/// service: keep calls rare and send a real user agent.

/// The OSM tag that makes an element this kind of place.
const _amenityOf = {
  PlaceKind.fuel: 'fuel',
  PlaceKind.charging: 'charging_station',
  PlaceKind.hospital: 'hospital',
};

/// An Overpass query for one kind of place within [radiusM] metres of [center].
String overpassAroundQuery(PlaceKind kind, LatLng center, int radiusM) =>
    '[out:json][timeout:20];'
    'nwr["amenity"="${_amenityOf[kind]}"]'
    '(around:$radiusM,${center.latitude},${center.longitude});'
    'out center tags;';

/// An Overpass query for every place of [kinds] inside a bounding box
/// (south, west, north, east), used by the fetch tool.
String overpassBoxQuery(
  Iterable<PlaceKind> kinds, {
  required double south,
  required double west,
  required double north,
  required double east,
}) {
  final box = '$south,$west,$north,$east';
  return '[out:json][timeout:90];('
      '${[for (final k in kinds) 'nwr["amenity"="${_amenityOf[k]}"]($box);'].join()}'
      ');out center tags;';
}

bool _yes(Object? v) => v == 'yes';

/// What a fuel station sells, from its OSM tags.
///
/// Many Indian stations carry no `fuel:*` tags at all. Rather than show them
/// as selling nothing, a station with no fuel tags is assumed to sell petrol
/// and diesel (unless its name says CNG). Stations that do carry fuel tags are
/// taken at their word.
Set<FuelOption> fuelsFromTags(
  Map<String, dynamic> tags, {
  String? name,
  String? brand,
}) {
  final out = <FuelOption>{};
  const petrolKeys = [
    'fuel:petrol',
    'fuel:octane_91',
    'fuel:octane_92',
    'fuel:octane_95',
    'fuel:octane_98',
    'fuel:octane_100',
    'fuel:e10',
    'fuel:e5',
  ];
  if (petrolKeys.any((k) => _yes(tags[k]))) out.add(FuelOption.petrol);
  if (_yes(tags['fuel:diesel']) || _yes(tags['fuel:HGV_diesel'])) {
    out.add(FuelOption.diesel);
  }
  if (_yes(tags['fuel:cng'])) out.add(FuelOption.cng);
  if (out.isNotEmpty) return out;

  final hasFuelTags = tags.keys.any((k) => k.startsWith('fuel:'));
  if (hasFuelTags) return out;
  final label = '${name ?? ''} ${brand ?? ''}'.toLowerCase();
  if (RegExp(r'\bcng\b').hasMatch(label)) return {FuelOption.cng};
  return {FuelOption.petrol, FuelOption.diesel};
}

/// Reads an Overpass JSON answer into places of [kind]. Elements with no
/// position are skipped; a body that is not an Overpass answer throws a
/// [FormatException].
List<Place> parseOverpass(String body, {PlaceKind? kind}) {
  final json = jsonDecode(body);
  if (json is! Map || json['elements'] is! List) {
    throw const FormatException('not an Overpass answer');
  }
  final places = <Place>[];
  for (final e in json['elements'] as List) {
    if (e is! Map) continue;
    final tags = e['tags'] is Map
        ? Map<String, dynamic>.from(e['tags'] as Map)
        : <String, dynamic>{};
    final amenity = tags['amenity'];
    final PlaceKind? k =
        kind ??
        PlaceKind.values
            .where((p) => _amenityOf[p] == amenity)
            .cast<PlaceKind?>()
            .firstOrNull;
    if (k == null || _amenityOf[k] != amenity) continue;

    final center = e['center'];
    final lat = e['lat'] ?? (center is Map ? center['lat'] : null);
    final lon = e['lon'] ?? (center is Map ? center['lon'] : null);
    final type = e['type'];
    final id = e['id'];
    if (lat is! num || lon is! num || type is! String || id is! num) continue;

    String? clean(Object? v) {
      final s = v is String ? v.trim() : '';
      return s.isEmpty ? null : s;
    }

    final brand = clean(tags['brand']) ?? clean(tags['operator']);
    final name = clean(tags['name']) ?? brand ?? k.defaultName;
    places.add(
      Place(
        id: '$type/${id.toInt()}',
        kind: k,
        name: name,
        brand: brand != null && brand != name ? brand : null,
        point: LatLng(lat.toDouble(), lon.toDouble()),
        fuels: k == PlaceKind.fuel
            ? fuelsFromTags(tags, name: name, brand: brand)
            : const {},
      ),
    );
  }
  return places;
}

/// Distance-sorted hits within [radiusKm] of [from], nearest first.
List<PlaceHit> nearestFirst(
  Iterable<Place> places,
  LatLng from, {
  double radiusKm = double.infinity,
}) {
  final hits =
      [for (final p in places) PlaceHit(p, haversineKm(from, p.point))]
          .where((h) => h.distanceKm <= radiusKm)
          .toList()
        ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  return hits;
}

/// Posts a query and returns the body. Injectable so tests never use the network.
typedef OverpassPost = Future<String> Function(Uri endpoint, String query);

Future<String> plainOverpassPost(Uri endpoint, String query) =>
    overpassPostWithin(const Duration(seconds: 25))(endpoint, query);

/// An [OverpassPost] that waits up to [patience] for the answer. The app uses
/// the short default; the fetch tool, which asks for a whole city, waits longer.
OverpassPost overpassPostWithin(Duration patience) => (endpoint, query) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..userAgent = 'com.atg.anytimegarage (diploma project)';
  try {
    final request = await client
        .postUrl(endpoint)
        .timeout(const Duration(seconds: 6));
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    request.write('data=${Uri.encodeQueryComponent(query)}');
    final response = await request.close().timeout(patience);
    if (response.statusCode != 200) {
      throw HttpException('Overpass answered ${response.statusCode}');
    }
    return await response.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
};

/// The public Overpass servers, tried in order.
final overpassEndpoints = <Uri>[
  Uri.parse('https://overpass-api.de/api/interpreter'),
  Uri.parse('https://overpass.kumi.systems/api/interpreter'),
];

/// Runs [query] on the first server that answers with a usable body, retrying
/// the list up to [rounds] times with a doubling pause (the public servers say
/// "at capacity" often). Throws the last error when none answers.
Future<List<Place>> fetchPlaces(
  String query, {
  PlaceKind? kind,
  OverpassPost post = plainOverpassPost,
  List<Uri>? endpoints,
  int rounds = 1,
  Duration firstPause = const Duration(seconds: 5),
  Future<void> Function(Duration pause)? sleep,
  void Function(Uri endpoint, Object error)? onFailure,
}) async {
  final servers = endpoints ?? overpassEndpoints;
  Object? last;
  var pause = firstPause;
  for (var round = 0; round < rounds; round++) {
    for (final server in servers) {
      try {
        return parseOverpass(await post(server, query), kind: kind);
      } on Object catch (e) {
        last = e;
        onFailure?.call(server, e);
      }
    }
    if (round < rounds - 1) {
      await (sleep ?? (d) => Future<void>.delayed(d))(pause);
      pause *= 2;
    }
  }
  throw last ?? StateError('no Overpass server configured');
}
