import 'vehicle.dart';

/// Mirrors the `verification_t` Postgres enum.
enum Verification {
  pending('pending', 'Pending review'),
  approved('approved', 'Verified'),
  rejected('rejected', 'Needs changes'),
  suspended('suspended', 'Suspended');

  const Verification(this.db, this.label);

  final String db;
  final String label;

  static Verification? tryParse(Object? raw) {
    for (final v in Verification.values) {
      if (v.db == raw) return v;
    }
    return null;
  }
}

/// Mirrors the `review_status_t` Postgres enum.
enum ReviewStatus {
  pending('pending', 'Waiting'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected');

  const ReviewStatus(this.db, this.label);

  final String db;
  final String label;

  static ReviewStatus? tryParse(Object? raw) {
    for (final v in ReviewStatus.values) {
      if (v.db == raw) return v;
    }
    return null;
  }
}

/// Mirrors the `doc_type_t` Postgres enum. The three [required] documents must
/// all be approved before a mechanic can be verified.
enum DocType {
  govtId('govt_id', 'Government ID', true),
  tradeCert('trade_cert', 'Trade certificate', true),
  selfie('selfie', 'Selfie', true),
  workshopLicence('workshop_licence', 'Workshop licence', false);

  const DocType(this.db, this.label, this.required);

  final String db;
  final String label;
  final bool required;

  static DocType? tryParse(Object? raw) {
    for (final v in DocType.values) {
      if (v.db == raw) return v;
    }
    return null;
  }

  static List<DocType> get requiredTypes =>
      DocType.values.where((d) => d.required).toList();
}

/// What a mechanic can say they fix. The slugs match `problem_t` values so
/// request matching in Phase 3 can compare them directly.
class Speciality {
  const Speciality(this.slug, this.label);

  final String slug;
  final String label;
}

const specialities = <Speciality>[
  Speciality('flat_tyre', 'Flat tyre'),
  Speciality('dead_battery', 'Battery'),
  Speciality('engine_trouble', 'Engine'),
  Speciality('lockout', 'Lockout'),
  Speciality('towing', 'Towing'),
  Speciality('warning_light', 'Warning lights'),
];

String specialityLabel(String slug) {
  for (final s in specialities) {
    if (s.slug == slug) return s.label;
  }
  return slug;
}

/// One row of `mechanic_profiles`, plus (for the admin queue) who the owner is
/// and how many documents are approved.
class MechanicProfile {
  const MechanicProfile({
    required this.userId,
    required this.workshopName,
    required this.verification,
    this.address,
    this.area,
    this.experienceYears = 0,
    this.specialitySlugs = const [],
    this.vehicleKinds = const [],
    this.serviceRadiusKm = 5,
    this.rejectReason,
    this.isOnline = false,
    this.lat,
    this.lng,
    this.ratingAvg = 0,
    this.jobsCount = 0,
    this.offersFuelDelivery = false,
    this.submittedAt,
    this.ownerName,
    this.ownerPhone,
    this.ownerEmail,
    this.docsApproved = 0,
    this.docsSubmitted = 0,
  });

  final String userId;
  final String workshopName;
  final Verification verification;
  final String? address;
  final String? area;
  final int experienceYears;
  final List<String> specialitySlugs;
  final List<VehicleKind> vehicleKinds;
  final double serviceRadiusKm;
  final String? rejectReason;
  final bool isOnline;
  final double? lat;
  final double? lng;
  final double ratingAvg;
  final int jobsCount;
  final bool offersFuelDelivery;
  final DateTime? submittedAt;

  // Filled only when an admin loads the row (joined from `profiles`).
  final String? ownerName;
  final String? ownerPhone;
  final String? ownerEmail;
  final int docsApproved;
  final int docsSubmitted;

  bool get canGoOnline => verification == Verification.approved;

  String get specialitiesText =>
      specialitySlugs.map(specialityLabel).join(', ');

  factory MechanicProfile.fromJson(Map<String, dynamic> json) {
    final owner = json['profiles'];
    final docs = json['mechanic_documents'];
    final docList = docs is List ? docs.whereType<Map>().toList() : const [];
    return MechanicProfile(
      userId: json['user_id'] as String,
      workshopName: (json['workshop_name'] as String?) ?? '',
      verification:
          Verification.tryParse(json['verification']) ?? Verification.pending,
      address: json['address'] as String?,
      area: json['area'] as String?,
      experienceYears: (json['experience_years'] as num?)?.toInt() ?? 0,
      specialitySlugs: ((json['specialities'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      vehicleKinds: ((json['vehicle_kinds'] as List?) ?? const [])
          .map(VehicleKind.tryParse)
          .whereType<VehicleKind>()
          .toList(),
      serviceRadiusKm: (json['service_radius_km'] as num?)?.toDouble() ?? 5,
      rejectReason: json['reject_reason'] as String?,
      isOnline: (json['is_online'] as bool?) ?? false,
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      ratingAvg: (json['rating_avg'] as num?)?.toDouble() ?? 0,
      jobsCount: (json['jobs_count'] as num?)?.toInt() ?? 0,
      offersFuelDelivery: (json['offers_fuel_delivery'] as bool?) ?? false,
      submittedAt: DateTime.tryParse('${json['submitted_at']}')?.toLocal(),
      ownerName: owner is Map ? owner['full_name'] as String? : null,
      ownerPhone: owner is Map ? owner['phone'] as String? : null,
      ownerEmail: owner is Map ? owner['email'] as String? : null,
      docsApproved: docList
          .where((d) => d['review_status'] == ReviewStatus.approved.db)
          .length,
      docsSubmitted: docList.length,
    );
  }

  MechanicProfile copyWith({
    Verification? verification,
    String? rejectReason,
    bool clearRejectReason = false,
    bool? isOnline,
  }) => MechanicProfile(
    userId: userId,
    workshopName: workshopName,
    verification: verification ?? this.verification,
    address: address,
    area: area,
    experienceYears: experienceYears,
    specialitySlugs: specialitySlugs,
    vehicleKinds: vehicleKinds,
    serviceRadiusKm: serviceRadiusKm,
    rejectReason: clearRejectReason
        ? null
        : (rejectReason ?? this.rejectReason),
    isOnline: isOnline ?? this.isOnline,
    lat: lat,
    lng: lng,
    ratingAvg: ratingAvg,
    jobsCount: jobsCount,
    offersFuelDelivery: offersFuelDelivery,
    submittedAt: submittedAt,
    ownerName: ownerName,
    ownerPhone: ownerPhone,
    ownerEmail: ownerEmail,
    docsApproved: docsApproved,
    docsSubmitted: docsSubmitted,
  );
}

/// One row of `mechanic_documents`. [signedUrl] is filled for admins, who view
/// the private files through short-lived links.
class MechanicDocument {
  const MechanicDocument({
    required this.id,
    required this.mechanicId,
    required this.docType,
    required this.filePath,
    required this.reviewStatus,
    this.note,
    this.uploadedAt,
    this.signedUrl,
  });

  final String id;
  final String mechanicId;
  final DocType docType;
  final String filePath;
  final ReviewStatus reviewStatus;
  final String? note;
  final DateTime? uploadedAt;
  final String? signedUrl;

  factory MechanicDocument.fromJson(Map<String, dynamic> json) =>
      MechanicDocument(
        id: json['id'] as String,
        mechanicId: json['mechanic_id'] as String,
        docType: DocType.tryParse(json['doc_type']) ?? DocType.govtId,
        filePath: (json['file_path'] as String?) ?? '',
        reviewStatus:
            ReviewStatus.tryParse(json['review_status']) ??
            ReviewStatus.pending,
        note: json['note'] as String?,
        uploadedAt: DateTime.tryParse('${json['uploaded_at']}')?.toLocal(),
      );

  MechanicDocument copyWith({
    ReviewStatus? reviewStatus,
    String? note,
    String? signedUrl,
  }) => MechanicDocument(
    id: id,
    mechanicId: mechanicId,
    docType: docType,
    filePath: filePath,
    reviewStatus: reviewStatus ?? this.reviewStatus,
    note: note ?? this.note,
    uploadedAt: uploadedAt,
    signedUrl: signedUrl ?? this.signedUrl,
  );
}

/// What the onboarding wizard collects (sent to `submit_mechanic_application`).
class MechanicApplication {
  const MechanicApplication({
    required this.workshopName,
    required this.area,
    required this.experienceYears,
    required this.specialitySlugs,
    required this.vehicleKinds,
    required this.serviceRadiusKm,
    required this.offersFuelDelivery,
    this.address,
  });

  final String workshopName;
  final String? address;
  final String area;
  final int experienceYears;
  final List<String> specialitySlugs;
  final List<VehicleKind> vehicleKinds;
  final double serviceRadiusKm;
  final bool offersFuelDelivery;

  Map<String, dynamic> toRpcParams() => {
    'p_workshop_name': workshopName.trim(),
    'p_address': (address ?? '').trim(),
    'p_area': area,
    'p_experience_years': experienceYears,
    'p_specialities': specialitySlugs,
    'p_vehicle_kinds': vehicleKinds.map((k) => k.db).toList(),
    'p_service_radius_km': serviceRadiusKm,
    'p_offers_fuel_delivery': offersFuelDelivery,
  };
}
