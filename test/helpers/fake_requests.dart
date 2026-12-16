import 'dart:async';

import 'package:atg/core/models/fuel.dart';
import 'package:atg/core/models/nearby_mechanic.dart';
import 'package:atg/core/models/place.dart' show FuelOption;
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/nearby_repository.dart';
import 'package:atg/core/services/request_repository.dart';
import 'package:atg/core/utils/geo.dart';
import 'package:atg/core/utils/result.dart';
import 'package:latlong2/latlong.dart';

import 'fakes.dart';

/// Three simulated mechanics near Baner Road, like the seed's characters.
List<NearbyMechanic> sampleMechanics() => List.of(const [
  NearbyMechanic(
    userId: 'mech-rahul',
    fullName: 'Rahul Patil',
    workshopName: 'Shivaji Nagar Garage',
    area: 'Aundh',
    point: LatLng(18.5612, 73.8045),
    phone: '+91 90000 00001',
    specialities: ['flat_tyre', 'dead_battery', 'engine_trouble'],
    experienceYears: 9,
    ratingAvg: 4.9,
    jobsCount: 120,
  ),
  NearbyMechanic(
    userId: 'mech-imran',
    fullName: 'Imran Shaikh',
    workshopName: 'Baner Auto Care',
    area: 'Baner',
    point: LatLng(18.5640, 73.7660),
    phone: '+91 90000 00002',
    specialities: ['flat_tyre', 'towing', 'accident'],
    experienceYears: 6,
    ratingAvg: 4.7,
    jobsCount: 60,
  ),
  NearbyMechanic(
    userId: 'mech-suresh',
    fullName: 'Suresh Kale',
    workshopName: 'Wakad Motors',
    area: 'Wakad',
    point: LatLng(18.5924, 73.7616),
    phone: '+91 90000 00003',
    specialities: ['flat_tyre', 'dead_battery', 'engine_trouble'],
    experienceYears: 11,
    ratingAvg: 4.8,
    jobsCount: 200,
    offersFuelDelivery: true,
  ),
]);

/// Mechanics returned by `nearby_mechanics`, filtered by radius like the SQL.
class FakeNearbyRepository implements NearbyRepository {
  FakeNearbyRepository(this.mechanics);

  final List<NearbyMechanic> mechanics;
  Failure? nextFailure;
  int calls = 0;

  @override
  Future<Result<List<NearbyMechanic>>> nearby(
    LatLng at, {
    double radiusKm = 5,
    Problem? problem,
  }) async {
    calls++;
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      return Err(failure);
    }
    return Ok([
      for (final m in mechanics)
        if (haversineKm(at, m.point) <= radiusKm) m,
    ]);
  }
}

class _Row {
  _Row(this.request);
  ServiceRequest request;
  String? startCode;
}

class _Cand {
  _Cand(this.requestId, this.mechanicId, this.card);
  final String requestId;
  final String mechanicId;
  final RequestCard card;
  CandidateResponse response = CandidateResponse.pending;
}

/// The request rules of migration 0006 in memory: one winner per accept, one
/// open request per client, candidates read only their card, details unlock
/// only after accept. The SQL tests are the real proof; this keeps the
/// screens honest about the same behaviour.
class FakeRequestRepository implements RequestRepository {
  FakeRequestRepository(this.backend, this.mechanics);

  final FakeBackend backend;
  final List<NearbyMechanic> mechanics;
  final _rows = <_Row>[];
  final _cands = <_Cand>[];
  final _changes = StreamController<void>.broadcast();
  int _n = 0;

  /// Calls of `escalate`, to assert the timer fired.
  int escalateCalls = 0;
  Failure? nextCreateFailure;

  String get _uid => backend.currentUserId!;

  void _notify() => _changes.add(null);

  Stream<T> _stream<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  ServiceRequest? requestById(String id) {
    for (final r in _rows) {
      if (r.request.id == id) return r.request;
    }
    return null;
  }

  List<String> candidateIdsOf(String requestId) => [
    for (final c in _cands)
      if (c.requestId == requestId) c.mechanicId,
  ];

  CandidateResponse? responseOf(String requestId, String mechanicId) {
    for (final c in _cands) {
      if (c.requestId == requestId && c.mechanicId == mechanicId) {
        return c.response;
      }
    }
    return null;
  }

  RequestCard _card(ServiceRequest r, NearbyMechanic m) {
    final client = backend.profiles[r.clientId];
    final vehicle = backend.vehicles
        .where((v) => v.id == r.vehicleId)
        .firstOrNull;
    final km = haversineKm(r.position, m.point);
    return RequestCard(
      clientName: (client?.fullName ?? 'Client').split(' ').first,
      kind: r.kind,
      problem: r.problem,
      distanceKm: (km * 10).round() / 10,
      etaMin: (km / 25 * 60).ceil(),
      vehicleMake: vehicle?.make,
      vehicleModel: vehicle?.model,
      vehicleFuel: vehicle?.fuel.db,
      description: r.description,
      triageChips: triageChipsFrom(r.triage),
      area: r.addressText,
      estMin: r.estMin,
      estMax: r.estMax,
      fuel: r.fuel,
      approxPoint: LatLng(
        (r.position.latitude * 100).round() / 100,
        (r.position.longitude * 100).round() / 100,
      ),
    );
  }

  void _addCandidates(ServiceRequest r, {bool fuelOnly = false}) {
    final radius = r.searchRadiusKm;
    final ranked =
        [
          for (final m in mechanics)
            if (haversineKm(r.position, m.point) <= radius &&
                (!fuelOnly || m.offersFuelDelivery) &&
                !_cands.any(
                  (c) => c.requestId == r.id && c.mechanicId == m.userId,
                ))
              m,
        ]..sort(
          (a, b) => haversineKm(
            r.position,
            a.point,
          ).compareTo(haversineKm(r.position, b.point)),
        );
    for (final m in ranked.take(10)) {
      _cands.add(_Cand(r.id, m.userId, _card(r, m)));
    }
  }

  @override
  Future<Result<String>> create(NewRequest request) async {
    final failure = nextCreateFailure;
    if (failure != null) {
      nextCreateFailure = null;
      return Err(failure);
    }
    if (_rows.any(
      (r) => r.request.clientId == _uid && r.request.status.isOpen,
    )) {
      return const Err(
        Failure(
          FailureKind.invalid,
          'You already have a request in progress. Cancel it first.',
        ),
      );
    }
    final id = 'req-${_n++}';
    final r = ServiceRequest(
      id: id,
      clientId: _uid,
      kind: request.kind,
      problem: request.problem,
      status: RequestStatus.searching,
      position: request.position,
      vehicleId: request.vehicleId,
      description: request.description,
      triage: request.triage,
      addressText: request.addressText,
      estMin: request.estMin,
      estMax: request.estMax,
      searchRadiusKm: request.searchRadiusKm,
      createdAt: DateTime.now(),
    );
    _rows.add(_Row(r));
    if (request.targetMechanicId != null) {
      final m = mechanics.firstWhere(
        (m) => m.userId == request.targetMechanicId,
      );
      _cands.add(_Cand(id, m.userId, _card(r, m)));
    } else {
      _addCandidates(r);
    }
    _notify();
    return Ok(id);
  }

  /// Demo rates, like the seed of migration 0010.
  final rates = <FuelOption, FuelRate>{
    FuelOption.petrol: const FuelRate(
      fuel: FuelOption.petrol,
      pricePerLitre: 104.50,
      deliveryFee: 50,
    ),
    FuelOption.diesel: const FuelRate(
      fuel: FuelOption.diesel,
      pricePerLitre: 92,
      deliveryFee: 50,
    ),
  };

  @override
  Future<Result<String>> createFuel(NewFuelRequest request) async {
    if (!deliverableFuels.contains(request.fuel) ||
        !fuelLitreChoices.contains(request.litres)) {
      return const Err(
        Failure(FailureKind.invalid, 'Choose 2, 5 or 10 litres.'),
      );
    }
    if (_rows.any(
      (r) => r.request.clientId == _uid && r.request.status.isOpen,
    )) {
      return const Err(
        Failure(
          FailureKind.invalid,
          'You already have a request in progress. Cancel it first.',
        ),
      );
    }
    final rate = rates[request.fuel]!;
    final amount = rate.total(request.litres);
    final id = 'req-${_n++}';
    final r = ServiceRequest(
      id: id,
      clientId: _uid,
      kind: RequestKind.fuelDelivery,
      problem: Problem.outOfFuel,
      status: RequestStatus.searching,
      position: request.position,
      vehicleId: request.vehicleId,
      triage: request.triage,
      addressText: request.addressText,
      estMin: amount.round(),
      estMax: amount.round(),
      createdAt: DateTime.now(),
      fuel: FuelOrder(
        fuel: request.fuel,
        litres: request.litres,
        amount: amount,
      ),
    );
    _rows.add(_Row(r));
    // Only mechanics who deliver fuel are offered an order.
    _addCandidates(r, fuelOnly: true);
    _notify();
    return Ok(id);
  }

  /// `attach_request_media`, for the tests that need a request with media.
  void attachMedia(String requestId, {String? photo, String? voice}) {
    final row = _row(requestId);
    row.request = row.request.copyWith(photoPath: photo, voicePath: voice);
    _notify();
  }

  _Row _row(String id) => _rows.firstWhere((r) => r.request.id == id);

  /// Every request this fake holds, for the job fake's history.
  List<ServiceRequest> get allRequests => [for (final r in _rows) r.request];

  /// The start code of one request, as the client's card would show it.
  String? startCodeOf(String requestId) => _row(requestId).startCode;

  /// Moves a request to [status] (the job rules live in `FakeJobRepository`).
  void moveTo(String requestId, RequestStatus status) {
    final row = _row(requestId);
    final old = row.request;
    final now = DateTime.now();
    row.request = old.copyWith(
      status: status,
      arrivedAt: status == RequestStatus.arrived ? now : null,
      startedAt: status == RequestStatus.inService ? now : null,
      completedAt: status == RequestStatus.completed ? now : null,
    );
    _notify();
  }

  /// Accepts as [mechanicId] (tests act as other mechanics through this).
  Result<void> acceptAs(String requestId, String mechanicId) {
    final row = _row(requestId);
    final cand = _cands
        .where((c) => c.requestId == requestId && c.mechanicId == mechanicId)
        .firstOrNull;
    if (cand == null) {
      return const Err(
        Failure(FailureKind.permission, 'This request was not offered to you.'),
      );
    }
    if (row.request.status != RequestStatus.searching) {
      return const Err(
        Failure(
          FailureKind.invalid,
          'Another mechanic has already accepted this request.',
        ),
      );
    }
    if (_rows.any(
      (r) => r.request.mechanicId == mechanicId && r.request.status.isAssigned,
    )) {
      return const Err(
        Failure(
          FailureKind.invalid,
          'You already have an active job. Finish it first.',
        ),
      );
    }
    final old = row.request;
    row.request = old.copyWith(
      mechanicId: mechanicId,
      status: RequestStatus.accepted,
      acceptedAt: DateTime.now(),
    );
    row.startCode = '4821';
    for (final c in _cands.where((c) => c.requestId == requestId)) {
      c.response = c.mechanicId == mechanicId
          ? CandidateResponse.accepted
          : CandidateResponse.expired;
    }
    _notify();
    return const Ok(null);
  }

  @override
  Future<Result<void>> accept(String requestId) async =>
      acceptAs(requestId, _uid);

  @override
  Future<Result<void>> decline(String requestId) async {
    for (final c in _cands) {
      if (c.requestId == requestId && c.mechanicId == _uid) {
        c.response = CandidateResponse.declined;
      }
    }
    _notify();
    return const Ok(null);
  }

  @override
  Future<Result<EscalationResult>> escalate(String requestId) async {
    escalateCalls++;
    final row = _row(requestId);
    final old = row.request;
    var level = old.escalationLevel;
    var radius = old.searchRadiusKm;
    var added = 0;
    if (old.status == RequestStatus.searching && level < 2) {
      level++;
      if (level == 1) radius = (radius * 2).clamp(0, 25).toDouble();
    }
    row.request = old.copyWith(searchRadiusKm: radius, escalationLevel: level);
    if (level == 1) {
      final before = _cands.length;
      _addCandidates(row.request, fuelOnly: row.request.isFuelDelivery);
      added = _cands.length - before;
    }
    _notify();
    return Ok(
      EscalationResult(level: level, radiusKm: radius, newCandidates: added),
    );
  }

  @override
  Future<Result<void>> cancel(String requestId, {String? reason}) async {
    final row = _row(requestId);
    final old = row.request;
    row.request = old.copyWith(status: RequestStatus.cancelled);
    for (final c in _cands.where((c) => c.requestId == requestId)) {
      if (c.response == CandidateResponse.pending) {
        c.response = CandidateResponse.expired;
      }
    }
    _notify();
    return const Ok(null);
  }

  @override
  Future<Result<Counterpart>> counterpart(String requestId) async {
    final row = _row(requestId);
    final r = row.request;
    if (!r.status.isAssigned) {
      return const Err(
        Failure(FailureKind.invalid, 'Details unlock when a mechanic accepts.'),
      );
    }
    if (_uid == r.clientId) {
      final m = mechanics.firstWhere((m) => m.userId == r.mechanicId);
      return Ok(
        Counterpart(
          isClientSide: false,
          fullName: m.fullName,
          phone: m.phone,
          workshopName: m.workshopName,
          ratingAvg: m.ratingAvg,
          jobsCount: m.jobsCount,
          mechanicPoint: m.point,
          status: r.status,
        ),
      );
    }
    final client = backend.profiles[r.clientId]!;
    final v = backend.vehicles.where((v) => v.id == r.vehicleId).firstOrNull;
    return Ok(
      Counterpart(
        isClientSide: true,
        fullName: client.fullName,
        phone: client.phone,
        vehicleMake: v?.make,
        vehicleModel: v?.model,
        regNumber: v?.regNumber,
        clientPoint: r.position,
        status: r.status,
      ),
    );
  }

  @override
  Future<Result<void>> botAccept(String requestId) async {
    final row = _row(requestId);
    final bot = _cands.firstWhere(
      (c) =>
          c.requestId == requestId && c.response == CandidateResponse.pending,
    );
    return acceptAs(row.request.id, bot.mechanicId);
  }

  @override
  Future<Result<int>> countOffered(String requestId) async =>
      Ok(_cands.where((c) => c.requestId == requestId).length);

  @override
  Future<Result<ServiceRequest?>> fetch(String requestId) async =>
      Ok(_visible(requestById(requestId)));

  /// Candidates never read the request row; only its client and the assigned
  /// mechanic do.
  ServiceRequest? _visible(ServiceRequest? r) {
    if (r == null) return null;
    final me = backend.currentUserId;
    return r.clientId == me || r.mechanicId == me ? r : null;
  }

  @override
  Stream<ServiceRequest?> watchRequest(String requestId) =>
      _stream(() => _visible(requestById(requestId)));

  @override
  Stream<ServiceRequest?> watchActiveForClient(String userId) => _stream(
    () => _rows
        .map((r) => r.request)
        .where((r) => r.clientId == userId && r.status.isOpen)
        .firstOrNull,
  );

  @override
  Stream<ServiceRequest?> watchActiveJob(String mechanicId) => _stream(
    () => _rows
        .map((r) => r.request)
        .where((r) => r.mechanicId == mechanicId && r.status.isAssigned)
        .firstOrNull,
  );

  @override
  Stream<List<RequestCandidate>> watchPendingCards(String mechanicId) =>
      _stream(
        () => [
          for (final c in _cands)
            if (c.mechanicId == mechanicId &&
                c.response == CandidateResponse.pending)
              RequestCandidate(
                requestId: c.requestId,
                mechanicId: c.mechanicId,
                card: c.card,
                response: c.response,
              ),
        ],
      );
}
