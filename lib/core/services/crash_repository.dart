import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/crash.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';

/// Crash settings and the log of detected crashes (migration 0012). Rules and
/// ranges live in the database functions; this class only calls them.
abstract interface class CrashRepository {
  /// The caller's settings, or [CrashSettings.defaults] if none are saved.
  Future<Result<CrashSettings>> fetchSettings();

  /// `save_crash_settings`.
  Future<Result<void>> saveSettings(CrashSettings settings);

  /// `log_crash_event`: what a detected crash became.
  Future<Result<void>> logEvent({
    required double peakG,
    required bool stillnessOk,
    required CrashOutcome outcome,
    String? requestId,
  });
}

class SupabaseCrashRepository implements CrashRepository {
  const SupabaseCrashRepository(this._client);

  final SupabaseClient _client;

  Future<Result<T>> _guard<T>(
    Future<T> Function() body, {
    required String fallback,
  }) async {
    try {
      return Ok(await body());
    } on Object catch (e) {
      return Err(failureFrom(e, tag: 'crash', fallback: fallback));
    }
  }

  @override
  Future<Result<CrashSettings>> fetchSettings() => _guard(() async {
    final row = await _client.from('crash_settings').select().maybeSingle();
    return row == null ? CrashSettings.defaults : CrashSettings.fromJson(row);
  }, fallback: 'We could not load your crash settings.');

  @override
  Future<Result<void>> saveSettings(CrashSettings settings) => _guard(
    () => _client.rpc('save_crash_settings', params: settings.toRpcParams()),
    fallback: 'We could not save your crash settings.',
  );

  @override
  Future<Result<void>> logEvent({
    required double peakG,
    required bool stillnessOk,
    required CrashOutcome outcome,
    String? requestId,
  }) => _guard(
    () => _client.rpc(
      'log_crash_event',
      params: {
        'p_peak_g': peakG.clamp(0.1, 50),
        'p_stillness_ok': stillnessOk,
        'p_outcome': outcome.db,
        'p_request_id': requestId,
      },
    ),
    fallback: 'We could not record the crash.',
  );
}
