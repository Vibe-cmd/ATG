import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/result.dart';

/// Result of the connection check (`ping()` RPC).
class PingResult {
  const PingResult({required this.serverTime, required this.latency});

  final DateTime serverTime;
  final Duration latency;
}

abstract interface class BackendService {
  /// Calls the `ping()` RPC (works without signing in) and times it.
  Future<Result<PingResult>> ping();
}

class SupabaseBackendService implements BackendService {
  const SupabaseBackendService(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<PingResult>> ping() async {
    final started = DateTime.now();
    try {
      final res = await _client.rpc('ping');
      final latency = DateTime.now().difference(started);
      final map = res is Map ? Map<String, dynamic>.from(res) : null;
      final time = DateTime.tryParse('${map?['server_time']}');
      if (map == null || map['ok'] != true || time == null) {
        return const Err(
          Failure(
            FailureKind.unknown,
            'The server answered, but not as expected.',
          ),
        );
      }
      return Ok(PingResult(serverTime: time.toLocal(), latency: latency));
    } on PostgrestException catch (e) {
      final missing = e.code == 'PGRST202' || e.code == '42883';
      return Err(
        Failure(
          missing ? FailureKind.notFound : FailureKind.unknown,
          missing
              ? 'Connected, but ping() is missing. Apply the migrations in supabase/migrations.'
              : 'The server rejected the request.',
        ),
      );
    } on Exception {
      return const Err(
        Failure(
          FailureKind.network,
          'We could not reach the server. Check the URL and your connection.',
        ),
      );
    }
  }
}
