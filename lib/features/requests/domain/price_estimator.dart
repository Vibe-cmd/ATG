import '../../../core/models/request_models.dart';
import '../../../core/models/vehicle.dart';

/// A rough price range shown as "Estimate" on the request builder and on the
/// mechanic's card. Demo values (DESIGN.md section 6): the team tunes them.
class PriceRange {
  const PriceRange(this.min, this.max);

  final int min;
  final int max;

  /// "₹400–700".
  String get label => '₹$min–$max';
}

const _ranges = <Problem, PriceRange>{
  Problem.flatTyre: PriceRange(200, 500),
  Problem.deadBattery: PriceRange(400, 700),
  Problem.wontStart: PriceRange(500, 1200),
  Problem.engineTrouble: PriceRange(800, 2500),
  Problem.outOfFuel: PriceRange(300, 600),
  Problem.accident: PriceRange(1500, 4000),
  Problem.lockout: PriceRange(300, 800),
  Problem.towing: PriceRange(1200, 3500),
  Problem.warningLight: PriceRange(400, 1500),
  Problem.other: PriceRange(300, 1500),
};

/// Two-wheelers cost less to fix. Rounded to the nearest 50.
const _bikeFactor = 0.6;

int _round50(double v) => (v / 50).round() * 50;

PriceRange estimatePrice(Problem problem, {VehicleKind? vehicleKind}) {
  final base = _ranges[problem] ?? _ranges[Problem.other]!;
  if (vehicleKind != VehicleKind.bike) return base;
  return PriceRange(
    _round50(base.min * _bikeFactor).clamp(100, 1 << 30),
    _round50(base.max * _bikeFactor),
  );
}
