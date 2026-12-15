import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/log.dart';
import '../utils/result.dart';

/// Email and password sign-in through Supabase Auth. The phone OTP is
/// simulated separately (see `OtpService`).
abstract interface class AuthRepository {
  String? get currentUserId;

  /// Emits the signed-in user id, or null after sign-out.
  Stream<String?> get userIdChanges;

  Future<Result<String>> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  });

  Future<Result<String>> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  const SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Stream<String?> get userIdChanges =>
      _client.auth.onAuthStateChange.map((s) => s.session?.user.id);

  @override
  Future<Result<String>> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    try {
      final res = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim(), 'phone': phone},
      );
      final user = res.user;
      if (user != null && (user.identities?.isEmpty ?? false)) {
        return const Err(
          Failure(
            FailureKind.emailTaken,
            'An account with this email already exists. Try logging in.',
          ),
        );
      }
      if (res.session == null || user == null) {
        return const Err(
          Failure(
            FailureKind.emailConfirmationRequired,
            'Sign-up worked, but email confirmation is still switched on in '
            'Supabase. Turn off "Confirm email" (see supabase/README.md).',
          ),
        );
      }
      return Ok(user.id);
    } on AuthException catch (e) {
      log('auth', 'signUp failed: ${e.code ?? e.statusCode}');
      return Err(_map(e));
    } on SocketException {
      return const Err(_offline);
    } on TimeoutException {
      return const Err(_offline);
    } on Exception catch (e) {
      log('auth', 'signUp unexpected: ${e.runtimeType}');
      return const Err(_unknown);
    }
  }

  @override
  Future<Result<String>> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      if (user == null) return const Err(_unknown);
      return Ok(user.id);
    } on AuthException catch (e) {
      log('auth', 'signIn failed: ${e.code ?? e.statusCode}');
      return Err(_map(e));
    } on SocketException {
      return const Err(_offline);
    } on TimeoutException {
      return const Err(_offline);
    } on Exception catch (e) {
      log('auth', 'signIn unexpected: ${e.runtimeType}');
      return const Err(_unknown);
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  static const _offline = Failure(
    FailureKind.network,
    'We could not reach the server. Check your internet connection and try again.',
  );
  static const _unknown = Failure(
    FailureKind.unknown,
    'Something went wrong. Please try again.',
  );

  Failure _map(AuthException e) {
    switch (e.code) {
      case 'invalid_credentials':
        return const Failure(
          FailureKind.invalidCredentials,
          'That email and password do not match.',
        );
      case 'user_already_exists':
      case 'email_exists':
        return const Failure(
          FailureKind.emailTaken,
          'An account with this email already exists. Try logging in.',
        );
      case 'weak_password':
        return const Failure(
          FailureKind.weakPassword,
          'Choose a stronger password (at least 8 characters).',
        );
      case 'email_address_invalid':
        return const Failure(
          FailureKind.unknown,
          'That email address was not accepted. Check it, or use a different one.',
        );
      case 'email_not_confirmed':
        return const Failure(
          FailureKind.emailConfirmationRequired,
          'Email confirmation is switched on in Supabase. Turn off '
          '"Confirm email" (see supabase/README.md).',
        );
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return const Failure(
          FailureKind.unknown,
          'Too many attempts. Please wait a minute and try again.',
        );
    }
    final message = e.message.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return const Failure(
        FailureKind.invalidCredentials,
        'That email and password do not match.',
      );
    }
    if (message.contains('already registered')) {
      return const Failure(
        FailureKind.emailTaken,
        'An account with this email already exists. Try logging in.',
      );
    }
    return _unknown;
  }
}
