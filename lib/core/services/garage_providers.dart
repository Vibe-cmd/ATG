import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/vehicle.dart';
import '../utils/result.dart';
import 'providers.dart';
import 'session_providers.dart';
import 'vehicle_repository.dart';

final vehicleRepositoryProvider = Provider<VehicleRepository>(
  (ref) => SupabaseVehicleRepository(ref.watch(supabaseClientProvider)),
);

const _signedOut = Failure(FailureKind.permission, 'You are signed out.');

/// The signed-in user's vehicles, default first.
class GarageController extends AsyncNotifier<List<Vehicle>> {
  @override
  Future<List<Vehicle>> build() async {
    final uid = await ref.watch(sessionUserIdProvider.future);
    if (uid == null) return const [];
    final result = await ref.read(vehicleRepositoryProvider).list(uid);
    return result.when(ok: _sorted, err: (f) => throw ProfileLoadException(f));
  }

  static List<Vehicle> _sorted(List<Vehicle> list) => [...list]
    ..sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return 0; // keep the server's order (oldest first) otherwise
    });

  /// Re-reads the garage without flashing a spinner over the current list.
  Future<void> _refresh() async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) return;
    final result = await ref.read(vehicleRepositoryProvider).list(uid);
    if (!ref.mounted) return;
    if (result case Ok(:final value)) state = AsyncData(_sorted(value));
  }

  Future<Result<Vehicle>> add(VehicleDraft draft) async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) return const Err(_signedOut);
    final result = await ref.read(vehicleRepositoryProvider).add(uid, draft);
    if (result is Ok) await _refresh();
    return result;
  }

  Future<Result<Vehicle>> edit(String id, VehicleDraft draft) async {
    final result = await ref.read(vehicleRepositoryProvider).update(id, draft);
    if (result is Ok) await _refresh();
    return result;
  }

  Future<Result<void>> remove(String id) async {
    final result = await ref.read(vehicleRepositoryProvider).delete(id);
    if (result is Ok) await _refresh();
    return result;
  }

  Future<Result<void>> makeDefault(String id) async {
    final result = await ref.read(vehicleRepositoryProvider).setDefault(id);
    if (result is Ok) await _refresh();
    return result;
  }
}

final garageProvider = AsyncNotifierProvider<GarageController, List<Vehicle>>(
  GarageController.new,
);

/// The vehicle shown on Home, or null while loading or when the garage is empty.
final defaultVehicleProvider = Provider<Vehicle?>((ref) {
  final vehicles = ref.watch(garageProvider).value;
  if (vehicles == null) return null;
  for (final v in vehicles) {
    if (v.isDefault) return v;
  }
  return vehicles.isEmpty ? null : vehicles.first;
});
