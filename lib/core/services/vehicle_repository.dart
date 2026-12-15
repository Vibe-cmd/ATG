import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/vehicle.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';

/// The garage. Row level security limits every call to the signed-in owner.
abstract interface class VehicleRepository {
  /// Newest last, so the first vehicle added stays first.
  Future<Result<List<Vehicle>>> list(String ownerId);

  Future<Result<Vehicle>> add(String ownerId, VehicleDraft draft);

  Future<Result<Vehicle>> update(String vehicleId, VehicleDraft draft);

  Future<Result<void>> delete(String vehicleId);

  /// Calls the `set_default_vehicle` RPC, the only way to move the default.
  Future<Result<void>> setDefault(String vehicleId);
}

class SupabaseVehicleRepository implements VehicleRepository {
  const SupabaseVehicleRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<List<Vehicle>>> list(String ownerId) async {
    try {
      final rows = await _client
          .from('vehicles')
          .select()
          .eq('owner_id', ownerId)
          .order('created_at');
      return Ok(rows.map(Vehicle.fromJson).toList());
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'vehicles',
          fallback: 'Could not load your garage.',
        ),
      );
    }
  }

  @override
  Future<Result<Vehicle>> add(String ownerId, VehicleDraft draft) async {
    try {
      final row = await _client
          .from('vehicles')
          .insert({'owner_id': ownerId, ...draft.toJson()})
          .select()
          .single();
      return Ok(Vehicle.fromJson(row));
    } on Object catch (e) {
      return Err(_vehicleFailure(e, 'Could not save the vehicle.'));
    }
  }

  @override
  Future<Result<Vehicle>> update(String vehicleId, VehicleDraft draft) async {
    try {
      final row = await _client
          .from('vehicles')
          .update(draft.toJson())
          .eq('id', vehicleId)
          .select()
          .single();
      return Ok(Vehicle.fromJson(row));
    } on Object catch (e) {
      return Err(_vehicleFailure(e, 'Could not save the vehicle.'));
    }
  }

  @override
  Future<Result<void>> delete(String vehicleId) async {
    try {
      await _client.from('vehicles').delete().eq('id', vehicleId);
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'vehicles',
          fallback: 'Could not remove the vehicle.',
        ),
      );
    }
  }

  @override
  Future<Result<void>> setDefault(String vehicleId) async {
    try {
      await _client.rpc(
        'set_default_vehicle',
        params: {'p_vehicle_id': vehicleId},
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'vehicles',
          fallback: 'Could not change your default vehicle.',
        ),
      );
    }
  }

  Failure _vehicleFailure(Object e, String fallback) {
    final f = failureFrom(e, tag: 'vehicles', fallback: fallback);
    return f.kind == FailureKind.conflict
        ? const Failure(
            FailureKind.conflict,
            'A vehicle with that registration number is already in your garage.',
          )
        : f;
  }
}
