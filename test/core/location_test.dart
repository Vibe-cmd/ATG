import 'dart:async';

import 'package:atg/core/data/pune_areas.dart';
import 'package:atg/core/services/location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class FakeGeolocator implements GeolocatorPort {
  bool serviceEnabled = true;
  PermissionState permission = PermissionState.denied;
  PermissionState afterRequest = PermissionState.granted;
  LatLng? fix = const LatLng(18.5074, 73.8077); // Kothrud
  bool fixThrows = false;
  int requests = 0;
  final stream = StreamController<LatLng>.broadcast();

  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;

  @override
  Future<PermissionState> checkPermission() async => permission;

  @override
  Future<PermissionState> requestPermission() async {
    requests++;
    permission = afterRequest;
    return permission;
  }

  @override
  Future<LatLng?> currentPosition() async {
    if (fixThrows) throw TimeoutException('no fix');
    return fix;
  }

  @override
  Stream<LatLng> positionStream() => stream.stream;
}

void main() {
  group('LiveLocationService', () {
    test('reports serviceOff when location is switched off', () async {
      final port = FakeGeolocator()..serviceEnabled = false;
      final s = LiveLocationService(port: port);
      expect(await s.start(), LocationStatus.serviceOff);
      expect(port.requests, 0);
    });

    test('asks for permission, then follows the phone', () async {
      final port = FakeGeolocator();
      final s = LiveLocationService(port: port);
      expect(s.current, defaultPunePosition); // before any fix
      expect(await s.start(), LocationStatus.ready);
      expect(port.requests, 1);
      expect(s.current, const LatLng(18.5074, 73.8077));

      final seen = <LatLng>[];
      final sub = s.changes.listen(seen.add);
      port.stream.add(const LatLng(18.4575, 73.8677));
      await Future<void>.delayed(Duration.zero);
      expect(s.current, const LatLng(18.4575, 73.8677));
      expect(seen, [const LatLng(18.4575, 73.8677)]);
      await sub.cancel();
      s.dispose();
    });

    test('does not ask again when permission is already granted', () async {
      final port = FakeGeolocator()..permission = PermissionState.granted;
      final s = LiveLocationService(port: port);
      expect(await s.start(), LocationStatus.ready);
      expect(port.requests, 0);
      s.dispose();
    });

    test('a refusal is "denied"; a permanent one is "deniedForever"', () async {
      var port = FakeGeolocator()..afterRequest = PermissionState.denied;
      expect(
        await LiveLocationService(port: port).start(),
        LocationStatus.denied,
      );

      port = FakeGeolocator()..afterRequest = PermissionState.deniedForever;
      expect(
        await LiveLocationService(port: port).start(),
        LocationStatus.deniedForever,
      );

      port = FakeGeolocator()..permission = PermissionState.deniedForever;
      final s = LiveLocationService(port: port);
      expect(await s.start(), LocationStatus.deniedForever);
      expect(port.requests, 0); // never nags after "don't ask again"
    });

    test('no quick fix is fine: the stream keeps trying', () async {
      final port = FakeGeolocator()
        ..permission = PermissionState.granted
        ..fixThrows = true;
      final s = LiveLocationService(port: port);
      expect(await s.start(), LocationStatus.ready);
      expect(s.current, defaultPunePosition);
      s.dispose();
    });

    test('starting twice does not double the subscription', () async {
      final port = FakeGeolocator()..permission = PermissionState.granted;
      final s = LiveLocationService(port: port);
      await s.start();
      await s.start();
      final seen = <LatLng>[];
      final sub = s.changes.listen(seen.add);
      port.stream.add(const LatLng(18.5, 73.8));
      await Future<void>.delayed(Duration.zero);
      expect(seen, hasLength(1));
      await sub.cancel();
      s.dispose();
    });
  });

  group('SimLocationService.start', () {
    test('is always ready', () async {
      expect(await SimLocationService().start(), LocationStatus.ready);
    });
  });

  group('areaLabel', () {
    test('names the nearest Pune area', () {
      expect(areaLabel(defaultPunePosition), 'Baner, Pune');
      expect(areaLabel(const LatLng(18.4600, 73.8700)), 'Katraj, Pune');
    });

    test('says "Outside Pune" far from every listed area', () {
      expect(
        areaLabel(const LatLng(19.0760, 72.8777)),
        'Outside Pune',
      ); // Mumbai
      expect(areaLabel(const LatLng(0, 0)), 'Outside Pune');
    });

    test('nearestPuneArea picks by real distance', () {
      expect(
        nearestPuneArea(const LatLng(18.5300, 73.8480)).name,
        'Shivajinagar',
      );
    });
  });
}
