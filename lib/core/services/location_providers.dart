import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../data/pune_areas.dart';
import 'location_service.dart';
import 'providers.dart';

/// Where the user is and whether we know it yet.
class LocationState {
  const LocationState({required this.position, required this.status});

  final LatLng position;
  final LocationStatus status;

  bool get isReady => status == LocationStatus.ready;

  /// "Baner, Pune" while located; a short hint otherwise.
  String get areaText => switch (status) {
    LocationStatus.ready => areaLabel(position),
    LocationStatus.locating => 'Finding you…',
    LocationStatus.serviceOff => 'Location is off',
    LocationStatus.denied ||
    LocationStatus.deniedForever => 'Location not allowed',
  };
}

/// Follows the active [LocationService]: starts it (asking for permission in
/// the live profile), then tracks every position change.
class LocationController extends Notifier<LocationState> {
  @override
  LocationState build() {
    final service = ref.watch(locationServiceProvider);
    final sub = service.changes.listen((p) {
      state = LocationState(position: p, status: state.status);
    });
    ref.onDispose(sub.cancel);
    Future.microtask(() => _start(service));
    return LocationState(
      position: service.current,
      status: LocationStatus.locating,
    );
  }

  Future<void> _start(LocationService service) async {
    final status = await service.start();
    if (!ref.mounted) return;
    state = LocationState(position: service.current, status: status);
  }

  /// Asks again, for the "Try again" button after a refusal.
  Future<void> retry() async {
    final service = ref.read(locationServiceProvider);
    state = LocationState(
      position: state.position,
      status: LocationStatus.locating,
    );
    await _start(service);
  }
}

final locationProvider = NotifierProvider<LocationController, LocationState>(
  LocationController.new,
);
