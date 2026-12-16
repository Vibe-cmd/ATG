import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/emergency.dart';
import 'emergency_repository.dart';
import 'providers.dart';

final emergencyRepositoryProvider = Provider<EmergencyRepository>(
  (ref) => SupabaseEmergencyRepository(ref.watch(supabaseClientProvider)),
);

/// The numbers to show. When the database cannot be read the built-in list is
/// used, so an emergency tile never fails to appear (and never shows an error).
final emergencyNumbersProvider = FutureProvider<List<EmergencyNumber>>((
  ref,
) async {
  final result = await ref.watch(emergencyRepositoryProvider).numbers();
  final rows = result.valueOrNull;
  return rows == null || rows.isEmpty ? defaultEmergencyNumbers : rows;
});
