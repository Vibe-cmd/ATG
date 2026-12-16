import 'package:latlong2/latlong.dart';

import 'place.dart' show FuelOption;

/// The litres a client can order. The server accepts only these too.
const fuelLitreChoices = [2, 5, 10];

/// The fuels that can be delivered.
const deliverableFuels = [FuelOption.petrol, FuelOption.diesel];

double _money(double v) => (v * 100).round() / 100;

/// One row of `fuel_prices`: a DEMO rate, not a real pump price.
class FuelRate {
  const FuelRate({
    required this.fuel,
    required this.pricePerLitre,
    required this.deliveryFee,
  });

  final FuelOption fuel;
  final double pricePerLitre;
  final double deliveryFee;

  /// Litres at the rate: the first line of the price breakdown.
  double fuelCost(int litres) => _money(litres * pricePerLitre);

  /// What the client pays. The server works the same sum out when it places the
  /// order; this is only the preview.
  double total(int litres) => _money(litres * pricePerLitre + deliveryFee);

  static FuelRate? fromJson(Map<String, dynamic> json) {
    final fuel = FuelOption.tryParse(json['fuel_type']);
    final price = (json['price_per_litre'] as num?)?.toDouble();
    if (fuel == null || price == null) return null;
    return FuelRate(
      fuel: fuel,
      pricePerLitre: price,
      deliveryFee: (json['delivery_fee'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// What a fuel order says: shown on the mechanic's card and the job screens.
class FuelOrder {
  const FuelOrder({
    required this.fuel,
    required this.litres,
    required this.amount,
  });

  final FuelOption fuel;
  final int litres;
  final double amount;

  /// "5 L of petrol".
  String get label => '$litres L of ${fuel.label.toLowerCase()}';

  static FuelOrder? tryParse({
    required Object? type,
    required Object? litres,
    required Object? amount,
  }) {
    final fuel = FuelOption.tryParse(type);
    final l = (litres as num?)?.toInt();
    final a = (amount as num?)?.toDouble();
    if (fuel == null || l == null || a == null) return null;
    return FuelOrder(fuel: fuel, litres: l, amount: a);
  }
}

/// What the fuel delivery screen sends to `create_fuel_request`.
class NewFuelRequest {
  const NewFuelRequest({
    required this.fuel,
    required this.litres,
    required this.position,
    this.vehicleId,
    this.addressText,
    this.triage = const {},
  });

  final FuelOption fuel;
  final int litres;
  final LatLng position;
  final String? vehicleId;

  /// The locality text only ("Baner, Pune").
  final String? addressText;
  final Map<String, dynamic> triage;

  Map<String, dynamic> toRpcParams() => {
    'p_fuel': fuel.key,
    'p_litres': litres,
    'p_lat': position.latitude,
    'p_lng': position.longitude,
    'p_vehicle_id': vehicleId,
    'p_address_text': addressText,
    'p_triage': triage,
  };
}
