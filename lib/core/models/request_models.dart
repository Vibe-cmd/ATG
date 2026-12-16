import 'package:latlong2/latlong.dart';

import 'fuel.dart';

/// Mirrors the `problem_t` Postgres enum.
enum Problem {
  flatTyre('flat_tyre', 'Flat tyre'),
  deadBattery('dead_battery', 'Dead battery'),
  wontStart('wont_start', 'Won’t start'),
  engineTrouble('engine_trouble', 'Engine trouble'),
  outOfFuel('out_of_fuel', 'Out of fuel'),
  accident('accident', 'Accident'),
  lockout('lockout', 'Locked out'),
  towing('towing', 'Towing'),
  warningLight('warning_light', 'Warning light'),
  other('other', 'Something else');

  const Problem(this.db, this.label);

  final String db;
  final String label;

  static Problem? tryParse(Object? raw) {
    for (final p in Problem.values) {
      if (p.db == raw) return p;
    }
    return null;
  }
}

/// Mirrors the `request_kind_t` Postgres enum.
enum RequestKind {
  sos('sos', 'SOS'),
  booking('booking', 'Booking'),
  fuelDelivery('fuel_delivery', 'Fuel delivery');

  const RequestKind(this.db, this.label);

  final String db;
  final String label;

  static RequestKind? tryParse(Object? raw) {
    for (final k in RequestKind.values) {
      if (k.db == raw) return k;
    }
    return null;
  }
}

/// Mirrors the `request_status_t` Postgres enum.
enum RequestStatus {
  searching('searching', 'Searching'),
  accepted('accepted', 'Accepted'),
  enRoute('en_route', 'On the way'),
  arrived('arrived', 'Arrived'),
  inService('in_service', 'Working on it'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled'),
  expired('expired', 'Expired');

  const RequestStatus(this.db, this.label);

  final String db;
  final String label;

  static RequestStatus? tryParse(Object? raw) {
    for (final s in RequestStatus.values) {
      if (s.db == raw) return s;
    }
    return null;
  }

  /// A request that still needs attention: the client has one at a time.
  bool get isOpen => switch (this) {
    searching || accepted || enRoute || arrived || inService => true,
    _ => false,
  };

  /// A mechanic has taken the job and the client's details are unlocked.
  bool get isAssigned => switch (this) {
    accepted || enRoute || arrived || inService => true,
    _ => false,
  };

  static const openDb = [
    'searching',
    'accepted',
    'en_route',
    'arrived',
    'in_service',
  ];
}

/// Mirrors the `candidate_resp_t` Postgres enum.
enum CandidateResponse {
  pending('pending'),
  accepted('accepted'),
  declined('declined'),
  expired('expired');

  const CandidateResponse(this.db);

  final String db;

  static CandidateResponse? tryParse(Object? raw) {
    for (final r in CandidateResponse.values) {
      if (r.db == raw) return r;
    }
    return null;
  }
}

/// The columns of `service_requests` the app reads. Listed out because the
/// start code is not a column (it lives in `request_start_codes`).
const serviceRequestColumns =
    'id, client_id, vehicle_id, mechanic_id, kind, problem, description, '
    'triage_note, client_lat, client_lng, address_text, status, '
    'search_radius_km, escalation_level, est_min, est_max, created_at, '
    'accepted_at, arrived_at, started_at, completed_at, cancelled_reason, '
    'fuel_type, fuel_litres, fuel_amount, photo_path, voice_path';

/// One row of `service_requests`, as the client or the assigned mechanic reads
/// it. Candidates never read this row; they read a [RequestCard].
class ServiceRequest {
  const ServiceRequest({
    required this.id,
    required this.clientId,
    required this.kind,
    required this.problem,
    required this.status,
    required this.position,
    this.mechanicId,
    this.vehicleId,
    this.description,
    this.triage = const {},
    this.addressText,
    this.searchRadiusKm = 5,
    this.escalationLevel = 0,
    this.estMin,
    this.estMax,
    this.createdAt,
    this.acceptedAt,
    this.arrivedAt,
    this.startedAt,
    this.completedAt,
    this.cancelledReason,
    this.fuel,
    this.photoPath,
    this.voicePath,
  });

  final String id;
  final String clientId;
  final String? mechanicId;
  final String? vehicleId;
  final RequestKind kind;
  final Problem problem;
  final RequestStatus status;
  final LatLng position;
  final String? description;
  final Map<String, dynamic> triage;
  final String? addressText;
  final double searchRadiusKm;
  final int escalationLevel;
  final int? estMin;
  final int? estMax;
  final DateTime? createdAt;
  final DateTime? acceptedAt;
  final DateTime? arrivedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? cancelledReason;

  /// Set for a fuel delivery: what was ordered and the price fixed when it was
  /// placed. The mechanic cannot quote one.
  final FuelOrder? fuel;

  /// Storage paths in `request-media`. Readable by the client, and by the
  /// assigned mechanic once the request is accepted.
  final String? photoPath;
  final String? voicePath;

  bool get isFuelDelivery => kind == RequestKind.fuelDelivery;

  bool get hasMedia => photoPath != null || voicePath != null;

  bool get isSearching => status == RequestStatus.searching;

  /// A copy with a few fields changed. Fields not named stay as they are.
  ServiceRequest copyWith({
    RequestStatus? status,
    String? mechanicId,
    double? searchRadiusKm,
    int? escalationLevel,
    DateTime? acceptedAt,
    DateTime? arrivedAt,
    DateTime? startedAt,
    DateTime? completedAt,
    String? photoPath,
    String? voicePath,
  }) => ServiceRequest(
    id: id,
    clientId: clientId,
    kind: kind,
    problem: problem,
    status: status ?? this.status,
    position: position,
    mechanicId: mechanicId ?? this.mechanicId,
    vehicleId: vehicleId,
    description: description,
    triage: triage,
    addressText: addressText,
    searchRadiusKm: searchRadiusKm ?? this.searchRadiusKm,
    escalationLevel: escalationLevel ?? this.escalationLevel,
    estMin: estMin,
    estMax: estMax,
    createdAt: createdAt,
    acceptedAt: acceptedAt ?? this.acceptedAt,
    arrivedAt: arrivedAt ?? this.arrivedAt,
    startedAt: startedAt ?? this.startedAt,
    completedAt: completedAt ?? this.completedAt,
    cancelledReason: cancelledReason,
    fuel: fuel,
    photoPath: photoPath ?? this.photoPath,
    voicePath: voicePath ?? this.voicePath,
  );

  factory ServiceRequest.fromJson(Map<String, dynamic> json) => ServiceRequest(
    id: json['id'] as String,
    clientId: json['client_id'] as String,
    mechanicId: json['mechanic_id'] as String?,
    vehicleId: json['vehicle_id'] as String?,
    kind: RequestKind.tryParse(json['kind']) ?? RequestKind.sos,
    problem: Problem.tryParse(json['problem']) ?? Problem.other,
    status: RequestStatus.tryParse(json['status']) ?? RequestStatus.searching,
    position: LatLng(
      (json['client_lat'] as num).toDouble(),
      (json['client_lng'] as num).toDouble(),
    ),
    description: json['description'] as String?,
    triage: json['triage_note'] is Map
        ? Map<String, dynamic>.from(json['triage_note'] as Map)
        : const {},
    addressText: json['address_text'] as String?,
    searchRadiusKm: (json['search_radius_km'] as num?)?.toDouble() ?? 5,
    escalationLevel: (json['escalation_level'] as num?)?.toInt() ?? 0,
    estMin: (json['est_min'] as num?)?.toInt(),
    estMax: (json['est_max'] as num?)?.toInt(),
    createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal(),
    acceptedAt: DateTime.tryParse('${json['accepted_at']}')?.toLocal(),
    arrivedAt: DateTime.tryParse('${json['arrived_at']}')?.toLocal(),
    startedAt: DateTime.tryParse('${json['started_at']}')?.toLocal(),
    completedAt: DateTime.tryParse('${json['completed_at']}')?.toLocal(),
    cancelledReason: json['cancelled_reason'] as String?,
    fuel: FuelOrder.tryParse(
      type: json['fuel_type'],
      litres: json['fuel_litres'],
      amount: json['fuel_amount'],
    ),
    photoPath: json['photo_path'] as String?,
    voicePath: json['voice_path'] as String?,
  );
}

/// The approximate card a candidate mechanic sees (`request_candidates.card`).
/// There is deliberately no registration number, phone, exact position or
/// photo here: those unlock only after accept (DESIGN.md section 2).
class RequestCard {
  const RequestCard({
    required this.clientName,
    required this.kind,
    required this.problem,
    required this.distanceKm,
    required this.etaMin,
    this.vehicleMake,
    this.vehicleModel,
    this.vehicleFuel,
    this.description,
    this.triageChips = const [],
    this.area,
    this.estMin,
    this.estMax,
    this.approxPoint,
    this.fuel,
  });

  final String clientName;
  final RequestKind kind;
  final Problem problem;
  final double distanceKm;
  final int etaMin;
  final String? vehicleMake;
  final String? vehicleModel;
  final String? vehicleFuel;
  final String? description;

  /// Short phrases from the triage note: the likely cause first, then symptoms.
  final List<String> triageChips;
  final String? area;
  final int? estMin;
  final int? estMax;

  /// The client's position rounded to about 1 km. Never the exact pin.
  final LatLng? approxPoint;

  /// A fuel order's contents (`card.fuel`); null on ordinary requests.
  final FuelOrder? fuel;

  /// "Swift" or "Maruti Swift"; empty when the client has no vehicle saved.
  String get vehicleLabel => vehicleModel ?? vehicleMake ?? '';

  factory RequestCard.fromJson(Map<String, dynamic> json) {
    final vehicle = json['vehicle'];
    final v = vehicle is Map ? vehicle : const {};
    final triage = json['triage'];
    final lat = (json['approx_lat'] as num?)?.toDouble();
    final lng = (json['approx_lng'] as num?)?.toDouble();
    return RequestCard(
      clientName: (json['client_name'] as String?) ?? 'Client',
      kind: RequestKind.tryParse(json['kind']) ?? RequestKind.sos,
      problem: Problem.tryParse(json['problem']) ?? Problem.other,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
      etaMin: (json['eta_min'] as num?)?.toInt() ?? 0,
      vehicleMake: v['make'] as String?,
      vehicleModel: v['model'] as String?,
      vehicleFuel: v['fuel'] as String?,
      description: json['description'] as String?,
      triageChips: triage is Map ? triageChipsFrom(triage) : const [],
      area: json['area'] as String?,
      estMin: (json['est_min'] as num?)?.toInt(),
      estMax: (json['est_max'] as num?)?.toInt(),
      approxPoint: lat == null || lng == null ? null : LatLng(lat, lng),
      fuel: json['fuel'] is Map
          ? FuelOrder.tryParse(
              type: (json['fuel'] as Map)['type'],
              litres: (json['fuel'] as Map)['litres'],
              amount: (json['fuel'] as Map)['amount'],
            )
          : null,
    );
  }
}

/// Turns a triage note (`{likely_cause, symptoms[]}`) into chip text.
List<String> triageChipsFrom(Map<dynamic, dynamic> triage) {
  final chips = <String>[];
  final cause = triage['likely_cause'];
  if (cause is String && cause.trim().isNotEmpty) chips.add(cause.trim());
  final symptoms = triage['symptoms'];
  if (symptoms is List) {
    for (final s in symptoms) {
      if (s is String && s.trim().isNotEmpty) chips.add(s.trim());
    }
  }
  return chips;
}

/// One row of `request_candidates` as the mechanic reads it.
class RequestCandidate {
  const RequestCandidate({
    required this.requestId,
    required this.mechanicId,
    required this.card,
    required this.response,
    this.score = 0,
    this.notifiedAt,
  });

  final String requestId;
  final String mechanicId;
  final RequestCard card;
  final CandidateResponse response;
  final double score;
  final DateTime? notifiedAt;

  bool get isPending => response == CandidateResponse.pending;

  factory RequestCandidate.fromJson(Map<String, dynamic> json) =>
      RequestCandidate(
        requestId: json['request_id'] as String,
        mechanicId: json['mechanic_id'] as String,
        card: RequestCard.fromJson(
          json['card'] is Map
              ? Map<String, dynamic>.from(json['card'] as Map)
              : const {},
        ),
        response:
            CandidateResponse.tryParse(json['response']) ??
            CandidateResponse.pending,
        score: (json['score'] as num?)?.toDouble() ?? 0,
        notifiedAt: DateTime.tryParse('${json['notified_at']}')?.toLocal(),
      );
}

/// What `request_counterpart` returns: the other party's details, unlocked
/// once a mechanic has accepted. For a mechanic it is the client (name,
/// phone, vehicle, registration, exact pin); for a client it is the mechanic.
class Counterpart {
  const Counterpart({
    required this.isClientSide,
    required this.fullName,
    required this.status,
    this.phone,
    this.workshopName,
    this.ratingAvg,
    this.jobsCount,
    this.vehicleMake,
    this.vehicleModel,
    this.regNumber,
    this.clientPoint,
    this.addressText,
    this.mechanicPoint,
  });

  /// True when the caller is the mechanic and this describes the client.
  final bool isClientSide;
  final String fullName;
  final String? phone;
  final String? workshopName;
  final double? ratingAvg;
  final int? jobsCount;
  final String? vehicleMake;
  final String? vehicleModel;
  final String? regNumber;
  final LatLng? clientPoint;
  final String? addressText;
  final LatLng? mechanicPoint;
  final RequestStatus status;

  String get vehicleLabel => [
    vehicleMake,
    vehicleModel,
  ].whereType<String>().where((s) => s.isNotEmpty).join(' ');

  factory Counterpart.fromJson(Map<String, dynamic> json) {
    LatLng? point(String lat, String lng) {
      final a = (json[lat] as num?)?.toDouble();
      final b = (json[lng] as num?)?.toDouble();
      return a == null || b == null ? null : LatLng(a, b);
    }

    return Counterpart(
      isClientSide: json['side'] == 'client',
      fullName: (json['full_name'] as String?) ?? '',
      phone: json['phone'] as String?,
      workshopName: json['workshop_name'] as String?,
      ratingAvg: (json['rating_avg'] as num?)?.toDouble(),
      jobsCount: (json['jobs_count'] as num?)?.toInt(),
      vehicleMake: json['vehicle_make'] as String?,
      vehicleModel: json['vehicle_model'] as String?,
      regNumber: json['reg_number'] as String?,
      clientPoint: point('client_lat', 'client_lng'),
      addressText: json['address_text'] as String?,
      mechanicPoint: point('mechanic_lat', 'mechanic_lng'),
      status: RequestStatus.tryParse(json['status']) ?? RequestStatus.accepted,
    );
  }
}

/// The result of `escalate_request`.
class EscalationResult {
  const EscalationResult({
    required this.level,
    required this.radiusKm,
    required this.newCandidates,
  });

  final int level;
  final double radiusKm;
  final int newCandidates;

  factory EscalationResult.fromJson(Map<String, dynamic> json) =>
      EscalationResult(
        level: (json['level'] as num?)?.toInt() ?? 0,
        radiusKm: (json['radius_km'] as num?)?.toDouble() ?? 5,
        newCandidates: (json['new_candidates'] as num?)?.toInt() ?? 0,
      );
}

/// What the request builder (or the SOS button) sends to `create_request`.
class NewRequest {
  const NewRequest({
    required this.kind,
    required this.problem,
    required this.position,
    this.vehicleId,
    this.description,
    this.addressText,
    this.triage = const {},
    this.estMin,
    this.estMax,
    this.targetMechanicId,
    this.searchRadiusKm = 5,
  });

  final RequestKind kind;
  final Problem problem;
  final LatLng position;
  final String? vehicleId;
  final String? description;

  /// The locality text only ("Baner, Pune"), never a street address: mechanics
  /// see it on the approximate card.
  final String? addressText;
  final Map<String, dynamic> triage;
  final int? estMin;
  final int? estMax;
  final String? targetMechanicId;
  final double searchRadiusKm;

  Map<String, dynamic> toRpcParams() => {
    'p_kind': kind.db,
    'p_problem': problem.db,
    'p_lat': position.latitude,
    'p_lng': position.longitude,
    'p_vehicle_id': vehicleId,
    'p_description': (description ?? '').trim().isEmpty
        ? null
        : description!.trim(),
    'p_address_text': addressText,
    'p_triage': triage,
    'p_est_min': estMin,
    'p_est_max': estMax,
    'p_target_mechanic_id': targetMechanicId,
    'p_search_radius_km': searchRadiusKm,
  };
}
