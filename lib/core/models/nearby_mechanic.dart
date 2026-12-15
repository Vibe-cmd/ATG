import 'package:latlong2/latlong.dart';

/// One row of `nearby_mechanics()`: the public card of an approved, online
/// mechanic. Clients never read `mechanic_profiles` directly, so this carries
/// no email, documents or verification detail.
class NearbyMechanic {
  const NearbyMechanic({
    required this.userId,
    required this.fullName,
    required this.workshopName,
    required this.point,
    this.area,
    this.photoUrl,
    this.phone,
    this.specialities = const [],
    this.experienceYears = 0,
    this.ratingAvg = 0,
    this.jobsCount = 0,
    this.offersFuelDelivery = false,
    this.responseSpeed = 0.5,
  });

  final String userId;
  final String fullName;
  final String workshopName;
  final LatLng point;
  final String? area;
  final String? photoUrl;
  final String? phone;
  final List<String> specialities;
  final int experienceYears;
  final double ratingAvg;
  final int jobsCount;
  final bool offersFuelDelivery;

  /// 0 to 1 from how fast this mechanic answered earlier cards; 0.5 with no
  /// history. Computed by the server.
  final double responseSpeed;

  /// "Rahul", for "Send request to Rahul".
  String get firstName {
    final first = fullName.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'the mechanic' : first;
  }

  /// "Workshop, Area" for the card's address line.
  String get addressLine => [
    workshopName,
    area,
  ].whereType<String>().where((s) => s.trim().isNotEmpty).join(', ');

  factory NearbyMechanic.fromJson(Map<String, dynamic> json) => NearbyMechanic(
    userId: json['user_id'] as String,
    fullName: (json['full_name'] as String?) ?? '',
    workshopName: (json['workshop_name'] as String?) ?? '',
    point: LatLng(
      (json['lat'] as num).toDouble(),
      (json['lng'] as num).toDouble(),
    ),
    area: json['area'] as String?,
    photoUrl: json['photo_url'] as String?,
    phone: json['phone'] as String?,
    specialities: ((json['specialities'] as List?) ?? const [])
        .whereType<String>()
        .toList(),
    experienceYears: (json['experience_years'] as num?)?.toInt() ?? 0,
    ratingAvg: (json['rating_avg'] as num?)?.toDouble() ?? 0,
    jobsCount: (json['jobs_count'] as num?)?.toInt() ?? 0,
    offersFuelDelivery: (json['offers_fuel_delivery'] as bool?) ?? false,
    responseSpeed: (json['response_speed'] as num?)?.toDouble() ?? 0.5,
  );
}
