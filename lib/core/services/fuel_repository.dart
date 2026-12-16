import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/fuel.dart';
import '../models/place.dart' show FuelOption;
import '../utils/result.dart';
import 'failure_mapper.dart';

/// The demo fuel rates (migration 0010). The order itself is placed through
/// `RequestRepository.createFuel`.
abstract interface class FuelRepository {
  /// Petrol and diesel, as the admin last set them.
  Future<Result<List<FuelRate>>> rates();

  /// `admin_set_fuel_price` (admins only).
  Future<Result<void>> setRate(
    FuelOption fuel, {
    required double pricePerLitre,
    required double deliveryFee,
  });
}

class SupabaseFuelRepository implements FuelRepository {
  const SupabaseFuelRepository(this._client);

  final SupabaseClient _client;

  Future<Result<T>> _guard<T>(
    Future<T> Function() body, {
    required String fallback,
  }) async {
    try {
      return Ok(await body());
    } on Object catch (e) {
      return Err(failureFrom(e, tag: 'fuel', fallback: fallback));
    }
  }

  @override
  Future<Result<List<FuelRate>>> rates() => _guard(() async {
    final rows = await _client
        .from('fuel_prices')
        .select('fuel_type, price_per_litre, delivery_fee')
        .order('fuel_type', ascending: false);
    return [for (final r in rows) ?FuelRate.fromJson(r)];
  }, fallback: 'We could not load the fuel rates.');

  @override
  Future<Result<void>> setRate(
    FuelOption fuel, {
    required double pricePerLitre,
    required double deliveryFee,
  }) => _guard(
    () => _client.rpc(
      'admin_set_fuel_price',
      params: {
        'p_fuel': fuel.key,
        'p_price': pricePerLitre,
        'p_fee': deliveryFee,
      },
    ),
    fallback: 'We could not save that rate.',
  );
}
