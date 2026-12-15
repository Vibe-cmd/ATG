import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/nearby_mechanic.dart';
import '../models/request_models.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';

/// The mechanics a client can see on the map: approved and online, inside a
/// radius. Read through the `nearby_mechanics` function, never the table.
abstract interface class NearbyRepository {
  Future<Result<List<NearbyMechanic>>> nearby(
    LatLng at, {
    double radiusKm = 5,
    Problem? problem,
  });
}

class SupabaseNearbyRepository implements NearbyRepository {
  const SupabaseNearbyRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<List<NearbyMechanic>>> nearby(
    LatLng at, {
    double radiusKm = 5,
    Problem? problem,
  }) async {
    try {
      final rows = await _client.rpc(
        'nearby_mechanics',
        params: {
          'p_lat': at.latitude,
          'p_lng': at.longitude,
          'p_radius_km': radiusKm,
          'p_problem': problem?.db,
        },
      );
      final list = rows is List ? rows : const [];
      return Ok([
        for (final row in list.whereType<Map>())
          NearbyMechanic.fromJson(Map<String, dynamic>.from(row)),
      ]);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'nearby',
          fallback: 'We could not load nearby mechanics.',
        ),
      );
    }
  }
}
