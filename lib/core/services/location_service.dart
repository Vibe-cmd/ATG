import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../data/pune_areas.dart';

/// Where location stands. [locating] is the state before the first answer.
enum LocationStatus { locating, ready, serviceOff, denied, deniedForever }

/// Where the user is. Simulated in the demo profile (a Pune point that the
/// Demo menu and the map screen can move); the live version uses `geolocator`
/// with runtime permissions.
abstract interface class LocationService {
  /// The last known position. Before the first fix this is the city centre.
  LatLng get current;
  Stream<LatLng> get changes;

  /// Asks for permission if needed and starts updates. Never throws; a
  /// problem comes back as a [LocationStatus] the UI can explain.
  Future<LocationStatus> start();
}

class SimLocationService implements LocationService {
  SimLocationService({LatLng start = defaultPunePosition}) : _current = start;

  final _controller = StreamController<LatLng>.broadcast();
  LatLng _current;

  @override
  LatLng get current => _current;

  @override
  Stream<LatLng> get changes => _controller.stream;

  @override
  Future<LocationStatus> start() async => LocationStatus.ready;

  void setPosition(LatLng point) {
    _current = point;
    _controller.add(point);
  }

  void dispose() => _controller.close();
}

/// The part of `geolocator` the live service needs, so tests can fake it.
enum PermissionState { denied, deniedForever, granted }

abstract interface class GeolocatorPort {
  Future<bool> isServiceEnabled();
  Future<PermissionState> checkPermission();
  Future<PermissionState> requestPermission();
  Future<LatLng?> currentPosition();
  Stream<LatLng> positionStream();
}

class GeolocatorPlugin implements GeolocatorPort {
  const GeolocatorPlugin();

  static PermissionState _map(LocationPermission p) => switch (p) {
    LocationPermission.always ||
    LocationPermission.whileInUse => PermissionState.granted,
    LocationPermission.deniedForever => PermissionState.deniedForever,
    LocationPermission.denied ||
    LocationPermission.unableToDetermine => PermissionState.denied,
  };

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<PermissionState> checkPermission() async =>
      _map(await Geolocator.checkPermission());

  @override
  Future<PermissionState> requestPermission() async =>
      _map(await Geolocator.requestPermission());

  @override
  Future<LatLng?> currentPosition() async {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return LatLng(p.latitude, p.longitude);
  }

  @override
  Stream<LatLng> positionStream() => Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 20,
    ),
  ).map((p) => LatLng(p.latitude, p.longitude));
}

/// Real GPS through `geolocator` (live profile).
class LiveLocationService implements LocationService {
  LiveLocationService({GeolocatorPort? port})
    : _port = port ?? const GeolocatorPlugin();

  final GeolocatorPort _port;
  final _controller = StreamController<LatLng>.broadcast();
  StreamSubscription<LatLng>? _sub;
  LatLng _current = defaultPunePosition;

  @override
  LatLng get current => _current;

  @override
  Stream<LatLng> get changes => _controller.stream;

  void _set(LatLng point) {
    _current = point;
    _controller.add(point);
  }

  @override
  Future<LocationStatus> start() async {
    try {
      if (!await _port.isServiceEnabled()) return LocationStatus.serviceOff;

      var permission = await _port.checkPermission();
      if (permission == PermissionState.denied) {
        permission = await _port.requestPermission();
      }
      switch (permission) {
        case PermissionState.deniedForever:
          return LocationStatus.deniedForever;
        case PermissionState.denied:
          return LocationStatus.denied;
        case PermissionState.granted:
          break;
      }

      try {
        final fix = await _port.currentPosition();
        if (fix != null) _set(fix);
      } on Object {
        // No quick fix (indoors, slow GPS). The stream below keeps trying.
      }
      _sub ??= _port.positionStream().listen(_set, onError: (_) {});
      return LocationStatus.ready;
    } on Object {
      return LocationStatus.serviceOff;
    }
  }

  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}
