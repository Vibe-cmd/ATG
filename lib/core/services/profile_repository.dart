import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_role.dart';
import '../models/profile.dart';
import '../utils/log.dart';
import '../utils/result.dart';

/// Reads and edits the signed-in user's own profile. Row level security means
/// a user can only ever see their own row.
abstract interface class ProfileRepository {
  Future<Result<Profile>> fetchMine(String userId);

  Future<Result<Profile>> updateDetails(
    String userId, {
    String? fullName,
    String? phone,
    bool? phoneVerified,
    String? emergencyContactName,
    String? emergencyContactPhone,
  });

  /// Calls the `set_active_role` RPC, which refuses roles the user lacks.
  Future<Result<Profile>> setActiveRole(String userId, AppRole role);
}

class SupabaseProfileRepository implements ProfileRepository {
  const SupabaseProfileRepository(this._client);

  final SupabaseClient _client;

  static const _offline = Failure(
    FailureKind.network,
    'We could not reach the server. Check your internet connection and try again.',
  );

  @override
  Future<Result<Profile>> fetchMine(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (row == null) {
        return const Err(
          Failure(
            FailureKind.notFound,
            'Your profile was not found. Please log out and sign in again.',
          ),
        );
      }
      return Ok(Profile.fromJson(row));
    } on SocketException {
      return const Err(_offline);
    } on TimeoutException {
      return const Err(_offline);
    } on PostgrestException catch (e) {
      log('profile', 'fetch failed: ${e.code}');
      return const Err(
        Failure(FailureKind.unknown, 'Could not load your profile.'),
      );
    } on Exception catch (e) {
      log('profile', 'fetch unexpected: ${e.runtimeType}');
      return const Err(_offline);
    }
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
    final patch = <String, dynamic>{
      'full_name': ?fullName,
      'phone': ?phone,
      'phone_verified': ?phoneVerified,
      'emergency_contact_name': ?emergencyContactName,
      'emergency_contact_phone': ?emergencyContactPhone,
    };
    try {
      final row = await _client
          .from('profiles')
          .update(patch)
          .eq('id', userId)
          .select()
          .single();
      return Ok(Profile.fromJson(row));
    } on SocketException {
      return const Err(_offline);
    } on PostgrestException catch (e) {
      log('profile', 'update failed: ${e.code}');
      return const Err(
        Failure(FailureKind.unknown, 'Could not save your changes.'),
      );
    } on Exception catch (e) {
      log('profile', 'update unexpected: ${e.runtimeType}');
      return const Err(_offline);
    }
  }

  @override
  Future<Result<Profile>> setActiveRole(String userId, AppRole role) async {
    try {
      await _client.rpc('set_active_role', params: {'new_role': role.db});
      return await fetchMine(userId);
    } on SocketException {
      return const Err(_offline);
    } on PostgrestException catch (e) {
      log('profile', 'set_active_role failed: ${e.code}');
      return const Err(
        Failure(FailureKind.permission, 'You cannot switch to that role.'),
      );
    } on Exception catch (e) {
      log('profile', 'set_active_role unexpected: ${e.runtimeType}');
      return const Err(_offline);
    }
  }
}
