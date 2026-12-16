import 'dart:convert';
import 'dart:io';

import 'package:atg/core/services/overpass_places.dart';
import 'package:atg/core/services/places_service.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const baner = LatLng(18.5590, 73.7868);

Place fuel(String id, double lat, double lng, {Set<FuelOption>? fuels}) =>
    Place(
      id: id,
      kind: PlaceKind.fuel,
      name: id,
      point: LatLng(lat, lng),
      fuels: fuels ?? {FuelOption.petrol, FuelOption.diesel},
    );

String overpassBody(List<Object?> elements) =>
    jsonEncode({'elements': elements});

void main() {
  group('fuelsFromTags', () {
    test('reads petrol, diesel and CNG from fuel:* tags', () {
      expect(fuelsFromTags({'fuel:octane_95': 'yes', 'fuel:diesel': 'yes'}), {
        FuelOption.petrol,
        FuelOption.diesel,
      });
      expect(fuelsFromTags({'fuel:cng': 'yes'}), {FuelOption.cng});
      expect(fuelsFromTags({'fuel:diesel': 'yes'}), {FuelOption.diesel});
    });

    test(
      'a station with no fuel tags is assumed to sell petrol and diesel',
      () {
        expect(fuelsFromTags({'amenity': 'fuel'}), {
          FuelOption.petrol,
          FuelOption.diesel,
        });
      },
    );

    test('no fuel tags and CNG in the name means CNG only', () {
      expect(fuelsFromTags({}, name: 'MNGL CNG Station'), {FuelOption.cng});
      expect(fuelsFromTags({}, name: 'Cngine Motors'), isNot({FuelOption.cng}));
    });

    test(
      'fuel tags that name no fuel sold give an empty set, not the guess',
      () {
        expect(fuelsFromTags({'fuel:lpg': 'yes'}), isEmpty);
        expect(fuelsFromTags({'fuel:diesel': 'no'}), isEmpty);
      },
    );
  });

  group('parseOverpass', () {
    test('reads nodes, and the centre of ways', () {
      final places = parseOverpass(
        overpassBody([
          {
            'type': 'node',
            'id': 11,
            'lat': 18.56,
            'lon': 73.79,
            'tags': {
              'amenity': 'fuel',
              'name': 'Shell Baner',
              'brand': 'Shell',
              'fuel:diesel': 'yes',
            },
          },
          {
            'type': 'way',
            'id': 22,
            'center': {'lat': 18.55, 'lon': 73.80},
            'tags': {'amenity': 'hospital', 'name': 'City Hospital'},
          },
          {
            'type': 'node',
            'id': 33,
            'lat': 18.57,
            'lon': 73.78,
            'tags': {'amenity': 'charging_station'},
          },
        ]),
      );
      expect(places.map((p) => p.id), ['node/11', 'way/22', 'node/33']);
      expect(places[0].kind, PlaceKind.fuel);
      expect(places[0].fuels, {FuelOption.diesel});
      expect(places[0].brand, 'Shell');
      expect(places[1].kind, PlaceKind.hospital);
      expect(places[1].point, const LatLng(18.55, 73.80));
      expect(places[1].fuels, isEmpty);
      // No name in OpenStreetMap: a plain default.
      expect(places[2].name, 'Charging station');
    });

    test('skips elements with no position or an unknown amenity', () {
      final places = parseOverpass(
        overpassBody([
          {
            'type': 'node',
            'id': 1,
            'tags': {'amenity': 'fuel'},
          },
          {
            'type': 'node',
            'id': 2,
            'lat': 1,
            'lon': 1,
            'tags': {'amenity': 'bank'},
          },
          {'type': 'node', 'id': 3, 'lat': 1, 'lon': 1},
          'junk',
          {
            'type': 'node',
            'id': 4,
            'lat': 18.5,
            'lon': 73.8,
            'tags': {'amenity': 'fuel'},
          },
        ]),
      );
      expect(places.map((p) => p.id), ['node/4']);
    });

    test('a brand equal to the name is not repeated', () {
      final p = parseOverpass(
        overpassBody([
          {
            'type': 'node',
            'id': 5,
            'lat': 18.5,
            'lon': 73.8,
            'tags': {'amenity': 'fuel', 'name': 'Shell', 'brand': 'Shell'},
          },
        ]),
      ).single;
      expect(p.name, 'Shell');
      expect(p.brand, isNull);
    });

    test('something that is not an Overpass answer is a FormatException', () {
      expect(() => parseOverpass('<html>busy</html>'), throwsFormatException);
      expect(() => parseOverpass('{"nope": 1}'), throwsFormatException);
    });
  });

  group('queries', () {
    test('around query names the amenity, radius and centre', () {
      expect(
        overpassAroundQuery(PlaceKind.fuel, baner, 5000),
        '[out:json][timeout:20];nwr["amenity"="fuel"](around:5000,18.559,73.7868);out center tags;',
      );
    });

    test('box query lists each kind once', () {
      final q = overpassBoxQuery(
        [PlaceKind.fuel, PlaceKind.hospital],
        south: 1,
        west: 2,
        north: 3,
        east: 4,
      );
      expect(q, contains('"amenity"="fuel"](1.0,2.0,3.0,4.0)'));
      expect(q, contains('"amenity"="hospital"](1.0,2.0,3.0,4.0)'));
      expect(q, isNot(contains('charging_station')));
    });
  });

  group('fetchPlaces', () {
    final servers = [
      Uri.parse('https://a.test/x'),
      Uri.parse('https://b.test/x'),
    ];
    final good = overpassBody([
      {
        'type': 'node',
        'id': 1,
        'lat': 18.5,
        'lon': 73.8,
        'tags': {'amenity': 'fuel'},
      },
    ]);

    test('tries the next server when the first fails', () async {
      final asked = <String>[];
      final places = await fetchPlaces(
        'q',
        endpoints: servers,
        post: (uri, q) async {
          asked.add(uri.host);
          if (uri.host == 'a.test') throw const HttpException('502');
          return good;
        },
      );
      expect(asked, ['a.test', 'b.test']);
      expect(places, hasLength(1));
    });

    test('a busy answer that is not JSON counts as a failure', () async {
      final places = await fetchPlaces(
        'q',
        endpoints: servers,
        post: (uri, q) async => uri.host == 'a.test' ? '<xml/>' : good,
      );
      expect(places, hasLength(1));
    });

    test('waits and doubles the pause between rounds, then gives up', () async {
      final pauses = <Duration>[];
      var calls = 0;
      await expectLater(
        fetchPlaces(
          'q',
          endpoints: servers,
          rounds: 3,
          firstPause: const Duration(seconds: 5),
          sleep: (d) async => pauses.add(d),
          post: (uri, q) async {
            calls++;
            throw const HttpException('502');
          },
        ),
        throwsA(isA<HttpException>()),
      );
      expect(calls, 6);
      expect(pauses, [const Duration(seconds: 5), const Duration(seconds: 10)]);
    });

    test('succeeds in a later round', () async {
      var calls = 0;
      final places = await fetchPlaces(
        'q',
        endpoints: servers,
        rounds: 2,
        sleep: (_) async {},
        post: (uri, q) async {
          if (++calls < 3) throw const HttpException('502');
          return good;
        },
      );
      expect(places, hasLength(1));
    });
  });

  group('nearest first', () {
    test('sorts by distance and drops what is beyond the radius', () {
      final hits = nearestFirst(
        [
          fuel('far', 18.62, 73.80),
          fuel('near', 18.560, 73.787),
          fuel('mid', 18.58, 73.79),
        ],
        baner,
        radiusKm: 5,
      );
      expect(hits.map((h) => h.place.id), ['near', 'mid']);
      expect(hits.first.distanceKm, lessThan(0.2));
    });
  });

  group('services', () {
    test(
      'the cached service filters by kind and radius and reads once',
      () async {
        var loads = 0;
        final service = CachedPlacesService(() async {
          loads++;
          return [
            fuel('a', 18.560, 73.787),
            const Place(
              id: 'h',
              kind: PlaceKind.hospital,
              name: 'H',
              point: LatLng(18.561, 73.788),
            ),
          ];
        });
        final fuels = await service.nearby(PlaceKind.fuel, baner);
        final hospitals = await service.nearby(PlaceKind.hospital, baner);
        expect(fuels.single.place.id, 'a');
        expect(hospitals.single.place.id, 'h');
        expect(await service.nearby(PlaceKind.charging, baner), isEmpty);
        expect(loads, 1);
      },
    );

    test(
      'the fallback answers from the bundle when the live lookup fails',
      () async {
        final service = FallbackPlacesService(
          OverpassPlacesService(
            post: (_, _) async => throw const HttpException('x'),
          ),
          CachedPlacesService.fixed([fuel('cached', 18.56, 73.79)]),
        );
        final hits = await service.nearby(PlaceKind.fuel, baner);
        expect(hits.single.place.id, 'cached');
      },
    );

    test('the fallback is used when the live lookup finds nothing', () async {
      final service = FallbackPlacesService(
        CachedPlacesService.fixed(const []),
        CachedPlacesService.fixed([fuel('cached', 18.56, 73.79)]),
      );
      expect(
        (await service.nearby(PlaceKind.fuel, baner)).single.place.id,
        'cached',
      );
    });

    test('the live answer wins when there is one', () async {
      final service = FallbackPlacesService(
        CachedPlacesService.fixed([fuel('live', 18.56, 73.79)]),
        CachedPlacesService.fixed([fuel('cached', 18.56, 73.79)]),
      );
      expect(
        (await service.nearby(PlaceKind.fuel, baner)).single.place.id,
        'live',
      );
    });

    test('a slow live lookup times out and the bundle answers', () async {
      final service = FallbackPlacesService(
        OverpassPlacesService(
          timeout: const Duration(milliseconds: 20),
          post: (_, _) =>
              Future<String>.delayed(const Duration(seconds: 5), () => '{}'),
        ),
        CachedPlacesService.fixed([fuel('cached', 18.56, 73.79)]),
      );
      expect(
        (await service.nearby(PlaceKind.fuel, baner)).single.place.id,
        'cached',
      );
    });
  });

  testWidgets('the places file is bundled with the app and parses', (
    tester,
  ) async {
    final source = await tester.runAsync(
      () => rootBundle.loadString(placesAsset),
    );
    final places = parsePlacesFile(source!);
    expect(places.length, greaterThan(500));
    // The same service the demo profile uses, with no network involved.
    final hits = await CachedPlacesService.fixed(places)
        .nearby(PlaceKind.fuel, baner, radiusKm: 5);
    expect(hits, isNotEmpty);
  });

  group('the bundled file', () {
    final places = parsePlacesFile(File(placesAsset).readAsStringSync());

    test('has stations, chargers and hospitals', () {
      for (final k in PlaceKind.values) {
        expect(places.where((p) => p.kind == k), isNotEmpty, reason: k.db);
      }
    });

    test('every fuel station sells something, nothing is outside Pune', () {
      for (final p in places) {
        expect(p.point.latitude, inInclusiveRange(18.40, 18.68), reason: p.id);
        expect(p.point.longitude, inInclusiveRange(73.70, 74.02), reason: p.id);
        if (p.kind == PlaceKind.fuel) expect(p.fuels, isNotEmpty, reason: p.id);
        if (p.kind != PlaceKind.fuel) expect(p.fuels, isEmpty, reason: p.id);
      }
    });

    test('ids are unique and the file says where it came from', () {
      expect(places.map((p) => p.id).toSet(), hasLength(places.length));
      final json = jsonDecode(File(placesAsset).readAsStringSync()) as Map;
      expect(json['source'], contains('OpenStreetMap'));
      expect(json['source'], contains('ODbL'));
    });

    test(
      'there is a fuel station and a hospital close to Baner Road',
      () async {
        final service = CachedPlacesService.fixed(places);
        final fuelHits = await service.nearby(
          PlaceKind.fuel,
          baner,
          radiusKm: 5,
        );
        final hospitalHits = await service.nearby(
          PlaceKind.hospital,
          baner,
          radiusKm: 5,
        );
        expect(fuelHits, isNotEmpty);
        expect(hospitalHits, isNotEmpty);
      },
    );

    test('a place survives a round trip through its JSON', () {
      for (final p in places.take(50)) {
        final again = Place.fromJson(p.toJson())!;
        expect(again.id, p.id);
        expect(again.name, p.name);
        expect(again.fuels, p.fuels);
        expect(again.point, p.point);
      }
    });
  });
}
