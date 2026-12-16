import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'providers.dart';
import 'routing_service.dart';

/// A road route between two points, for the Fuel and Emergency maps. The live
/// profile asks OSRM and falls back to a straight line, so this always answers.
final placeRouteProvider = FutureProvider.autoDispose
    .family<RouteResult, (LatLng, LatLng)>((ref, ends) {
      return ref.watch(routingServiceProvider).route(ends.$1, ends.$2);
    });
