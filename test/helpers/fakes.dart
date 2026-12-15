import 'dart:async';

import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/profile.dart';
import 'package:atg/core/models/sms_message.dart';
import 'package:atg/core/services/auth_repository.dart';
import 'package:atg/core/services/backend_service.dart';
import 'package:atg/core/services/profile_repository.dart';
import 'package:atg/core/services/sms_service.dart';
import 'package:atg/core/utils/result.dart';

/// An in-memory stand-in for the whole Supabase backend: accounts, profiles
/// and the SMS outbox. The three fakes below are views onto it.
class FakeBackend {
  final passwords = <String, String>{}; // email -> password
  final idsByEmail = <String, String>{};
  final profiles = <String, Profile>{};
  final sms = <SmsMessage>[];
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
