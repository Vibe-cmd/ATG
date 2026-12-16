import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/fuel.dart';
import '../utils/result.dart';
import 'fuel_repository.dart';
import 'providers.dart';

final fuelRepositoryProvider = Provider<FuelRepository>(
  (ref) => SupabaseFuelRepository(ref.watch(supabaseClientProvider)),
);

/// The demo rates, as a [Result]. A failure is not hidden behind made-up
/// numbers: the screen shows a retry card, because the price must match what
/// the server charges.
final fuelRatesProvider = FutureProvider.autoDispose<Result<List<FuelRate>>>(
  (ref) => ref.watch(fuelRepositoryProvider).rates(),
);
