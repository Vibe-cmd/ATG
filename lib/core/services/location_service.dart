import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../data/pune_areas.dart';

/// Where the user is. Simulated in the demo profile (fixed Pune point that can
/// be moved by the Demo menu); the live version uses `geolocator` (Phase 2).
abstract interface class LocationService {
  LatLng get current;
  Stream<LatLng> get changes;
}

class SimLocationService implements LocationService {
  SimLocationService({LatLng start = defaultPunePosition}) : _current = start;

  final _controller = StreamController<LatLng>.broadcast();
  LatLng _current;

  @override
  LatLng get current => _current;

  @override
  Stream<LatLng> get changes => _controller.stream;

  void setPosition(LatLng point) {
    _current = point;
    _controller.add(point);
  }

  void dispose() => _controller.close();
}

/// Real GPS. Built in Phase 2 with `geolocator` and runtime permissions.
class LiveLocationService implements LocationService {
  @override
  LatLng get current =>
      throw UnimplementedError('Live location is built in Phase 2.');

  @override
  Stream<LatLng> get changes =>
      throw UnimplementedError('Live location is built in Phase 2.');
}
