/// Mirrors the `vehicle_kind_t` Postgres enum.
enum VehicleKind {
  car('car', 'Car'),
  suv('suv', 'SUV'),
  bike('bike', 'Bike'),
  ev('ev', 'EV');

  const VehicleKind(this.db, this.label);

  /// The value stored in the database.
  final String db;
  final String label;

  static VehicleKind? tryParse(Object? raw) {
    for (final kind in VehicleKind.values) {
      if (kind.db == raw) return kind;
    }
    return null;
  }
}

/// Mirrors the `fuel_t` Postgres enum.
enum FuelType {
  petrol('petrol', 'Petrol'),
  diesel('diesel', 'Diesel'),
  cng('cng', 'CNG'),
  ev('ev', 'Electric'),
  hybrid('hybrid', 'Hybrid');

  const FuelType(this.db, this.label);

  final String db;
  final String label;

  static FuelType? tryParse(Object? raw) {
    for (final fuel in FuelType.values) {
      if (fuel.db == raw) return fuel;
    }
    return null;
  }
}

/// Postgres `date` columns arrive as `2026-12-15`. Dates in the app carry no
/// time of day.
DateTime? parseDateOnly(Object? raw) {
  if (raw is! String || raw.length < 10) return null;
  final parsed = DateTime.tryParse(raw.substring(0, 10));
  if (parsed == null) return null;
  return DateTime(parsed.year, parsed.month, parsed.day);
}

String formatDateOnly(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// One row of `vehicles`.
class Vehicle {
  const Vehicle({
    required this.id,
    required this.ownerId,
    required this.kind,
    required this.make,
    required this.model,
    required this.fuel,
    required this.regNumber,
    this.year,
    this.color,
    this.isDefault = false,
    this.insuranceExpiry,
    this.pucExpiry,
    this.serviceDueDate,
  });

  final String id;
  final String ownerId;
  final VehicleKind kind;
  final String make;
  final String model;
  final int? year;
  final FuelType fuel;
  final String regNumber;
  final String? color;
  final bool isDefault;
  final DateTime? insuranceExpiry;
  final DateTime? pucExpiry;
  final DateTime? serviceDueDate;

  /// "Swift · MH12 AB 4521", as on the Home vehicle chip.
  String get headline => '$model · $regNumber';

  /// "Maruti Swift" with the year when known.
  String get fullName => year == null ? '$make $model' : '$make $model, $year';

  factory Vehicle.fromJson(Map<String, dynamic> json) => Vehicle(
    id: json['id'] as String,
    ownerId: json['owner_id'] as String,
    kind: VehicleKind.tryParse(json['kind']) ?? VehicleKind.car,
    make: (json['make'] as String?) ?? '',
    model: (json['model'] as String?) ?? '',
    year: json['year'] as int?,
    fuel: FuelType.tryParse(json['fuel']) ?? FuelType.petrol,
    regNumber: (json['reg_number'] as String?) ?? '',
    color: json['color'] as String?,
    isDefault: (json['is_default'] as bool?) ?? false,
    insuranceExpiry: parseDateOnly(json['insurance_expiry']),
    pucExpiry: parseDateOnly(json['puc_expiry']),
    serviceDueDate: parseDateOnly(json['service_due_date']),
  );

  Vehicle copyWith({bool? isDefault}) => Vehicle(
    id: id,
    ownerId: ownerId,
    kind: kind,
    make: make,
    model: model,
    year: year,
    fuel: fuel,
    regNumber: regNumber,
    color: color,
    isDefault: isDefault ?? this.isDefault,
    insuranceExpiry: insuranceExpiry,
    pucExpiry: pucExpiry,
    serviceDueDate: serviceDueDate,
  );
}

/// What the garage form collects. Used for both add and edit.
class VehicleDraft {
  const VehicleDraft({
    required this.kind,
    required this.make,
    required this.model,
    required this.fuel,
    required this.regNumber,
    this.year,
    this.color,
    this.insuranceExpiry,
    this.pucExpiry,
    this.serviceDueDate,
  });

  final VehicleKind kind;
  final String make;
  final String model;
  final int? year;
  final FuelType fuel;
  final String regNumber;
  final String? color;
  final DateTime? insuranceExpiry;
  final DateTime? pucExpiry;
  final DateTime? serviceDueDate;

  /// Column values for insert and update. Cleared dates are sent as null so an
  /// edit can remove them.
  Map<String, dynamic> toJson() => {
    'kind': kind.db,
    'make': make.trim(),
    'model': model.trim(),
    'year': year,
    'fuel': fuel.db,
    'reg_number': regNumber.trim(),
    'color': (color ?? '').trim().isEmpty ? null : color!.trim(),
    'insurance_expiry': insuranceExpiry == null
        ? null
        : formatDateOnly(insuranceExpiry!),
    'puc_expiry': pucExpiry == null ? null : formatDateOnly(pucExpiry!),
    'service_due_date': serviceDueDate == null
        ? null
        : formatDateOnly(serviceDueDate!),
  };

  factory VehicleDraft.fromVehicle(Vehicle v) => VehicleDraft(
    kind: v.kind,
    make: v.make,
    model: v.model,
    year: v.year,
    fuel: v.fuel,
    regNumber: v.regNumber,
    color: v.color,
    insuranceExpiry: v.insuranceExpiry,
    pucExpiry: v.pucExpiry,
    serviceDueDate: v.serviceDueDate,
  );
}
