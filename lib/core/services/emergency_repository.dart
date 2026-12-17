import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/emergency.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';

/// The emergency numbers and the log of emergency calls (migration 0009).
/// Rules live in the database functions; this class only calls them.
abstract interface class EmergencyRepository {
  /// The master list, in screen order.
  Future<Result<List<EmergencyNumber>>> numbers();

  /// `log_emergency_event`: one row per tap on an emergency tile. The position
  /// is optional because a tile must work with no location.
  Future<Result<void>> logEvent(
    EmergencyKind kind, {
    LatLng? position,
    EmergencySource source = EmergencySource.manual,
  });

  /// `admin_set_emergency_number` (admins only).
  Future<Result<void>> setNumber(
    EmergencyKind kind, {
    required String label,
    required String number,
  });
}

class SupabaseEmergencyRepository implements EmergencyRepository {
  const SupabaseEmergencyRepository(this._client);

  final SupabaseClient _client;

  Future<Result<T>> _guard<T>(
    Future<T> Function() body, {
    required String fallback,
  }) async {
    try {
      return Ok(await body());
    } on Object catch (e) {
      return Err(failureFrom(e, tag: 'emergency', fallback: fallback));
    }
  }

  @override
  Future<Result<List<EmergencyNumber>>> numbers() => _guard(() async {
    final rows = await _client
        .from('emergency_numbers')
        .select('kind, label, number, region')
        .order('sort_order');
    return [for (final r in rows) ?EmergencyNumber.fromJson(r)];
  }, fallback: 'We could not load the emergency numbers.');

  @override
  Future<Result<void>> logEvent(
    EmergencyKind kind, {
    LatLng? position,
    EmergencySource source = EmergencySource.manual,
  }) => _guard(
    () => _client.rpc(
      'log_emergency_event',
      params: {
        'p_kind': kind.db,
        'p_lat': position?.latitude,
        'p_lng': position?.longitude,
        'p_source': source.db,
      },
    ),
    fallback: 'We could not save that call.',
  );

  @override
  Future<Result<void>> setNumber(
    EmergencyKind kind, {
    required String label,
    required String number,
  }) => _guard(
    () => _client.rpc(
      'admin_set_emergency_number',
      params: {'p_kind': kind.db, 'p_label': label, 'p_number': number},
    ),
    fallback: 'We could not save that number.',
  );
}
