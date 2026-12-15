import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/mechanic.dart';
import 'package:atg/core/models/profile.dart';
import 'package:atg/core/models/sms_message.dart';
import 'package:atg/core/models/vehicle.dart';
import 'package:atg/core/services/admin_repository.dart';
import 'package:atg/core/services/auth_repository.dart';
import 'package:atg/core/services/backend_service.dart';
import 'package:atg/core/services/document_image_source.dart';
import 'package:atg/core/services/mechanic_repository.dart';
import 'package:atg/core/services/profile_repository.dart';
import 'package:atg/core/services/sms_service.dart';
import 'package:atg/core/services/vehicle_repository.dart';
import 'package:atg/core/utils/result.dart';

/// An in-memory stand-in for the whole Supabase backend: accounts, profiles
/// and the SMS outbox. The three fakes below are views onto it.
class FakeBackend {
  final passwords = <String, String>{}; // email -> password
  final idsByEmail = <String, String>{};
  final profiles = <String, Profile>{};
  final sms = <SmsMessage>[];
  final vehicles = <Vehicle>[];
  final mechanics = <String, MechanicProfile>{};
  final documents = <MechanicDocument>[];

  /// One line per admin action, like the `admin_actions` table.
  final adminActions = <String>[];
  final _userChanges = StreamController<String?>.broadcast();
  final _smsChanges = StreamController<void>.broadcast();

  String? currentUserId;
  int _next = 0;

  /// Failure to return from the next sign-in or sign-up, if any.
  Failure? nextAuthFailure;

  String addAccount({
    required String email,
    required String password,
    String fullName = 'Test User',
    String? phone = '+919876543210',
    bool phoneVerified = false,
    List<AppRole> roles = const [AppRole.client],
    AppRole activeRole = AppRole.client,
  }) {
    final id = 'user-${_next++}';
    passwords[email] = password;
    idsByEmail[email] = id;
    profiles[id] = Profile(
      id: id,
      fullName: fullName,
      phone: phone,
      phoneVerified: phoneVerified,
      email: email,
      roles: roles,
      activeRole: activeRole,
    );
    return id;
  }

  void emitUser(String? id) {
    currentUserId = id;
    _userChanges.add(id);
  }

  void notifySms() => _smsChanges.add(null);

  List<SmsMessage> smsFor(String userId) =>
      (sms.where((m) => m.toUserId == userId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  /// The six digit code in the most recent OTP SMS for [userId].
  String? lastOtpFor(String userId) {
    final otp = smsFor(userId).where((m) => m.kind == SmsKind.otp);
    if (otp.isEmpty) return null;
    return RegExp(r'\d{6}').firstMatch(otp.first.body)?.group(0);
  }
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository(this.backend);

  final FakeBackend backend;

  @override
  String? get currentUserId => backend.currentUserId;

  @override
  Stream<String?> get userIdChanges => backend._userChanges.stream;

  @override
  Future<Result<String>> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    final failure = backend.nextAuthFailure;
    if (failure != null) {
      backend.nextAuthFailure = null;
      return Err(failure);
    }
    if (backend.passwords.containsKey(email)) {
      return const Err(Failure(FailureKind.emailTaken, 'Email already used.'));
    }
    final id = backend.addAccount(
      email: email,
      password: password,
      fullName: fullName,
      phone: phone,
    );
    backend.emitUser(id);
    return Ok(id);
  }

  @override
  Future<Result<String>> signIn({
    required String email,
    required String password,
  }) async {
    final failure = backend.nextAuthFailure;
    if (failure != null) {
      backend.nextAuthFailure = null;
      return Err(failure);
    }
    if (backend.passwords[email] != password) {
      return const Err(
        Failure(
          FailureKind.invalidCredentials,
          'That email and password do not match.',
        ),
      );
    }
    final id = backend.idsByEmail[email]!;
    backend.emitUser(id);
    return Ok(id);
  }

  @override
  Future<void> signOut() async => backend.emitUser(null);
}

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.backend);

  final FakeBackend backend;

  /// Set to make the next fetch fail.
  Failure? nextFetchFailure;

  @override
  Future<Result<Profile>> fetchMine(String userId) async {
    final failure = nextFetchFailure;
    if (failure != null) {
      nextFetchFailure = null;
      return Err(failure);
    }
    final profile = backend.profiles[userId];
    return profile == null
        ? const Err(Failure(FailureKind.notFound, 'Profile not found.'))
        : Ok(profile);
  }

  @override
  Future<Result<Profile>> updateDetails(
    String userId, {
    String? fullName,
    String? phone,
    bool? phoneVerified,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    final current = backend.profiles[userId]!;
    final updated = current.copyWith(
      fullName: fullName,
      phone: phone,
      phoneVerified: phoneVerified,
      emergencyContactName: emergencyContactName,
      emergencyContactPhone: emergencyContactPhone,
    );
    backend.profiles[userId] = updated;
    return Ok(updated);
  }

  @override
  Future<Result<Profile>> setActiveRole(String userId, AppRole role) async {
    final current = backend.profiles[userId]!;
    if (!current.roles.contains(role)) {
      return const Err(
        Failure(FailureKind.permission, 'You cannot switch to that role.'),
      );
    }
    final updated = current.copyWith(activeRole: role);
    backend.profiles[userId] = updated;
    return Ok(updated);
  }
}

class FakeSmsStore implements SmsOutboxStore {
  FakeSmsStore(this.backend);

  final FakeBackend backend;
  int _n = 0;

  @override
  Future<void> insert({
    required String toUserId,
    String? toPhone,
    required String body,
    required SmsKind kind,
  }) async {
    backend.sms.add(
      SmsMessage(
        id: 'sms-${_n++}',
        toUserId: toUserId,
        toPhone: toPhone,
        body: body,
        kind: kind,
        createdAt: DateTime.now(),
      ),
    );
    backend.notifySms();
  }

  @override
  Stream<List<SmsMessage>> watch(String userId) async* {
    yield backend.smsFor(userId);
    yield* backend._smsChanges.stream.map((_) => backend.smsFor(userId));
  }

  @override
  Future<void> markRead(String id) async {
    final i = backend.sms.indexWhere((m) => m.id == id);
    if (i >= 0) backend.sms[i] = backend.sms[i].copyWith(read: true);
    backend.notifySms();
  }
}

class FakeBackendService implements BackendService {
  @override
  Future<Result<PingResult>> ping() async => Ok(
    PingResult(
      serverTime: DateTime(2026, 12, 15),
      latency: const Duration(milliseconds: 42),
    ),
  );
}

/// An SMS service that records what it was asked to send.
class RecordingSmsService implements SmsService {
  final sent = <({String userId, String? phone, String body, SmsKind kind})>[];
  Object? failWith;

  @override
  Future<void> send({
    required String toUserId,
    String? toPhone,
    required String body,
    SmsKind kind = SmsKind.info,
  }) async {
    if (failWith != null) throw failWith!;
    sent.add((userId: toUserId, phone: toPhone, body: body, kind: kind));
  }
}

/// The garage rules of migration 0003: the first vehicle is the default, one
/// default per owner, deleting the default promotes another, duplicate plates
/// are refused.
class FakeVehicleRepository implements VehicleRepository {
  FakeVehicleRepository(this.backend);

  final FakeBackend backend;
  int _n = 0;

  /// Set to make the next call fail.
  Failure? nextFailure;

  Result<T>? _fail<T>() {
    final f = nextFailure;
    if (f == null) return null;
    nextFailure = null;
    return Err(f);
  }

  static String _plate(String reg) =>
      reg.toUpperCase().replaceAll(RegExp(r'\s+'), '');

  @override
  Future<Result<List<Vehicle>>> list(String ownerId) async =>
      _fail<List<Vehicle>>() ??
      Ok(backend.vehicles.where((v) => v.ownerId == ownerId).toList());

  Vehicle _build(String id, String ownerId, VehicleDraft d, bool isDefault) =>
      Vehicle(
        id: id,
        ownerId: ownerId,
        kind: d.kind,
        make: d.make.trim(),
        model: d.model.trim(),
        year: d.year,
        fuel: d.fuel,
        regNumber: d.regNumber.trim().toUpperCase(),
        color: d.color,
        isDefault: isDefault,
        insuranceExpiry: d.insuranceExpiry,
        pucExpiry: d.pucExpiry,
        serviceDueDate: d.serviceDueDate,
      );

  @override
  Future<Result<Vehicle>> add(String ownerId, VehicleDraft draft) async {
    final failed = _fail<Vehicle>();
    if (failed != null) return failed;
    final mine = backend.vehicles.where((v) => v.ownerId == ownerId);
    if (mine.any((v) => _plate(v.regNumber) == _plate(draft.regNumber))) {
      return const Err(
        Failure(
          FailureKind.conflict,
          'A vehicle with that registration number is already in your garage.',
        ),
      );
    }
    final v = _build('veh-${_n++}', ownerId, draft, mine.isEmpty);
    backend.vehicles.add(v);
    return Ok(v);
  }

  @override
  Future<Result<Vehicle>> update(String vehicleId, VehicleDraft draft) async {
    final failed = _fail<Vehicle>();
    if (failed != null) return failed;
    final i = backend.vehicles.indexWhere((v) => v.id == vehicleId);
    final old = backend.vehicles[i];
    final v = _build(old.id, old.ownerId, draft, old.isDefault);
    backend.vehicles[i] = v;
    return Ok(v);
  }

  @override
  Future<Result<void>> delete(String vehicleId) async {
    final failed = _fail<void>();
    if (failed != null) return failed;
    final gone = backend.vehicles.firstWhere((v) => v.id == vehicleId);
    backend.vehicles.removeWhere((v) => v.id == vehicleId);
    if (gone.isDefault) {
      final rest = backend.vehicles.where((v) => v.ownerId == gone.ownerId);
      if (rest.isNotEmpty) {
        final i = backend.vehicles.indexOf(rest.first);
        backend.vehicles[i] = rest.first.copyWith(isDefault: true);
      }
    }
    return const Ok(null);
  }

  @override
  Future<Result<void>> setDefault(String vehicleId) async {
    final failed = _fail<void>();
    if (failed != null) return failed;
    final owner = backend.vehicles.firstWhere((v) => v.id == vehicleId).ownerId;
    for (var i = 0; i < backend.vehicles.length; i++) {
      final v = backend.vehicles[i];
      if (v.ownerId == owner) {
        backend.vehicles[i] = v.copyWith(isDefault: v.id == vehicleId);
      }
    }
    return const Ok(null);
  }
}

/// The mechanic's side of migration 0004.
class FakeMechanicRepository implements MechanicRepository {
  FakeMechanicRepository(this.backend, this.userId);

  final FakeBackend backend;

  /// The signed-in user, so [setOnline] and [submitApplication] know whose
  /// row to touch (the real server uses `auth.uid()`).
  final String? userId;
  int _n = 0;

  String get _uid => backend.currentUserId ?? userId!;

  @override
  Future<Result<MechanicProfile?>> fetchMine(String id) async =>
      Ok(backend.mechanics[id]);

  @override
  Future<Result<List<MechanicDocument>>> fetchMyDocuments(String id) async =>
      Ok(backend.documents.where((d) => d.mechanicId == id).toList());

  @override
  Future<Result<void>> submitApplication(MechanicApplication a) async {
    final uid = _uid;
    final existing = backend.mechanics[uid];
    if (existing != null &&
        (existing.verification == Verification.approved ||
            existing.verification == Verification.suspended)) {
      return const Err(
        Failure(
          FailureKind.permission,
          'this application can no longer be changed',
        ),
      );
    }
    backend.mechanics[uid] = MechanicProfile(
      userId: uid,
      workshopName: a.workshopName.trim(),
      verification: Verification.pending,
      address: a.address,
      area: a.area,
      experienceYears: a.experienceYears,
      specialitySlugs: a.specialitySlugs,
      vehicleKinds: a.vehicleKinds,
      serviceRadiusKm: a.serviceRadiusKm,
      offersFuelDelivery: a.offersFuelDelivery,
      submittedAt: DateTime(2026, 12, 15),
    );
    final p = backend.profiles[uid]!;
    if (!p.roles.contains(AppRole.mechanic)) {
      backend.profiles[uid] = p.copyWith(roles: [...p.roles, AppRole.mechanic]);
    }
    return const Ok(null);
  }

  @override
  Future<Result<void>> submitDocument(
    String id,
    DocType type,
    PickedImage image,
  ) async {
    backend.documents.removeWhere(
      (d) => d.mechanicId == id && d.docType == type,
    );
    backend.documents.add(
      MechanicDocument(
        id: 'doc-${_n++}',
        mechanicId: id,
        docType: type,
        filePath: documentPath(id, type, image.extension),
        reviewStatus: ReviewStatus.pending,
      ),
    );
    return const Ok(null);
  }

  @override
  Future<Result<void>> setOnline(
    bool online, {
    double? lat,
    double? lng,
  }) async {
    final m = backend.mechanics[_uid];
    if (m == null || (online && m.verification != Verification.approved)) {
      return const Err(
        Failure(
          FailureKind.permission,
          'only an approved mechanic can go online',
        ),
      );
    }
    backend.mechanics[_uid] = m.copyWith(isOnline: online);
    return const Ok(null);
  }
}

/// The admin RPCs of migration 0004, including their rules.
class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository(this.backend);

  final FakeBackend backend;

  MechanicProfile _withOwner(MechanicProfile m) {
    final owner = backend.profiles[m.userId];
    final docs = backend.documents.where((d) => d.mechanicId == m.userId);
    return MechanicProfile(
      userId: m.userId,
      workshopName: m.workshopName,
      verification: m.verification,
      address: m.address,
      area: m.area,
      experienceYears: m.experienceYears,
      specialitySlugs: m.specialitySlugs,
      vehicleKinds: m.vehicleKinds,
      serviceRadiusKm: m.serviceRadiusKm,
      rejectReason: m.rejectReason,
      isOnline: m.isOnline,
      offersFuelDelivery: m.offersFuelDelivery,
      submittedAt: m.submittedAt,
      ownerName: owner?.fullName,
      ownerPhone: owner?.phone,
      ownerEmail: owner?.email,
      docsApproved: docs
          .where((d) => d.reviewStatus == ReviewStatus.approved)
          .length,
      docsSubmitted: docs.length,
    );
  }

  @override
  Future<Result<List<MechanicProfile>>> listMechanics() async =>
      Ok(backend.mechanics.values.map(_withOwner).toList());

  @override
  Future<Result<MechanicProfile>> fetchMechanic(String id) async =>
      Ok(_withOwner(backend.mechanics[id]!));

  @override
  Future<Result<List<MechanicDocument>>> fetchDocuments(String id) async =>
      Ok(backend.documents.where((d) => d.mechanicId == id).toList());

  @override
  Future<Result<void>> reviewDocument(
    String documentId,
    ReviewStatus status, {
    String? note,
  }) async {
    if (status == ReviewStatus.rejected && (note ?? '').trim().isEmpty) {
      return const Err(
        Failure(FailureKind.invalid, 'say why the document was rejected'),
      );
    }
    final i = backend.documents.indexWhere((d) => d.id == documentId);
    backend.documents[i] = backend.documents[i].copyWith(
      reviewStatus: status,
      note: note,
    );
    backend.adminActions.add('document_${status.db}');
    return const Ok(null);
  }

  @override
  Future<Result<void>> setVerification(
    String mechanicId,
    Verification verification, {
    String? reason,
  }) async {
    final m = backend.mechanics[mechanicId]!;
    if (verification == Verification.approved) {
      final ok = DocType.requiredTypes.every(
        (t) => backend.documents.any(
          (d) =>
              d.mechanicId == mechanicId &&
              d.docType == t &&
              d.reviewStatus == ReviewStatus.approved,
        ),
      );
      if (!ok) {
        return const Err(
          Failure(
            FailureKind.invalid,
            'approve the ID, trade certificate and selfie first',
          ),
        );
      }
    } else if ((reason ?? '').trim().isEmpty) {
      return const Err(Failure(FailureKind.invalid, 'give a reason'));
    }
    backend.mechanics[mechanicId] = verification == Verification.approved
        ? m.copyWith(verification: verification, clearRejectReason: true)
        : m.copyWith(
            verification: verification,
            rejectReason: reason,
            isOnline: false,
          );
    backend.adminActions.add('verification_${verification.db}');
    return const Ok(null);
  }
}

/// A valid 1x1 PNG, so previews decode without touching the asset bundle.
final _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Hands back the same tiny image for every pick, as the demo source would.
class FakeImageSource implements DocumentImageSource {
  final picked = <DocType>[];

  @override
  List<ImageOrigin> get origins => const [ImageOrigin.sample];

  @override
  Future<PickedImage?> pick(ImageOrigin origin, {bool selfie = false}) async =>
      PickedImage(
        bytes: Uint8List.fromList(_tinyPng),
        extension: 'png',
        name: selfie ? 'selfie.png' : 'doc.png',
      );
}
