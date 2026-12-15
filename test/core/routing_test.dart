import 'package:atg/core/services/routing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const a = LatLng(18.5590, 73.7868);
const b = LatLng(18.5680, 73.7868);

const _osrmOk = '''
{"code":"Ok","routes":[{"distance":1500.0,"duration":240.0,
 "geometry":{"type":"LineString","coordinates":[[73.7868,18.5590],[73.7868,18.5680]]}}]}
''';

class _Broken implements RoutingService {
  @override
  Future<RouteResult> route(LatLng from, LatLng to) async =>
      throw Exception('blocked');
}

void main() {
  group('StraightLineRoutingService', () {
    test(
      'estimates distance and time at 25 km/h and says it is a guess',
      () async {
        final r = await const StraightLineRoutingService().route(a, b);
        expect(r.distanceKm, closeTo(1.0008, 0.001));
        expect(r.durationMin, closeTo(1.0008 / 25 * 60, 0.01));
        expect(r.isEstimate, isTrue);
        expect(r.points, [a, b]);
      },
    );
  });

  group('parseOsrmRoute', () {
    test('reads distance, time and the line', () {
      final r = parseOsrmRoute(_osrmOk);
      expect(r.distanceKm, 1.5);
      expect(r.durationMin, 4);
      expect(r.points.first, a);
      expect(r.points.length, 2);
      expect(r.isEstimate, isFalse);
    });

    test('refuses an answer without a route', () {
      expect(
        () => parseOsrmRoute('{"code":"NoRoute","routes":[]}'),
        throwsFormatException,
      );
      expect(() => parseOsrmRoute('not json'), throwsFormatException);
      expect(
        () => parseOsrmRoute('{"code":"Ok","routes":[]}'),
        throwsFormatException,
      );
    });
  });

  group('OsrmRoutingService', () {
    test('asks for lng,lat pairs and parses the answer', () async {
      Uri? asked;
      final osrm = OsrmRoutingService(
        get: (uri) async {
          asked = uri;
          return _osrmOk;
        },
      );
      final r = await osrm.route(a, b);
      expect(r.distanceKm, 1.5);
      expect(asked!.path, contains('73.7868,18.559;73.7868,18.568'));
      expect(asked!.queryParameters['geometries'], 'geojson');
    });
  });

  group('FallbackRoutingService', () {
    test('uses the primary when it works', () async {
      final svc = FallbackRoutingService(
        OsrmRoutingService(get: (_) async => _osrmOk),
        const StraightLineRoutingService(),
      );
      expect((await svc.route(a, b)).isEstimate, isFalse);
    });

    test('falls back to a straight line when OSRM is blocked', () async {
      final svc = FallbackRoutingService(
        _Broken(),
        const StraightLineRoutingService(),
      );
      final r = await svc.route(a, b);
      expect(r.isEstimate, isTrue);
      expect(r.durationMin, greaterThan(0));
    });

    test('falls back when OSRM answers garbage', () async {
      final svc = FallbackRoutingService(
        OsrmRoutingService(get: (_) async => '<html>blocked</html>'),
        const StraightLineRoutingService(),
      );
      expect((await svc.route(a, b)).isEstimate, isTrue);
    });
  });
}
