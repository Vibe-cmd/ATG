import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/demo.dart';
import '../models/job_models.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';

/// The Demo Director's server calls (migration 0013). Rules live in the
/// database functions: `demo_seed` and `demo_reset` are admin only, and
/// `demo_bot_act` drives only simulated mechanics.
abstract interface class DemoRepository {
  /// Registers the simulated mechanics as bots and brings them online.
  Future<Result<DemoSeedResult>> seed();

  /// Puts the demo back to its starting state.
  Future<Result<DemoResetResult>> reset();

  /// One step of the bot on [requestId]. [items] is for [BotAction.quote].
  Future<Result<void>> botAct(
    String requestId,
    BotAction action, {
    List<QuoteItem>? items,
  });
}

class SupabaseDemoRepository implements DemoRepository {
  const SupabaseDemoRepository(this._client);

  final SupabaseClient _client;

  Future<Result<T>> _guard<T>(
    Future<T> Function() body, {
    required String fallback,
  }) async {
    try {
      return Ok(await body());
    } on Object catch (e) {
      return Err(failureFrom(e, tag: 'demo', fallback: fallback));
    }
  }

  @override
  Future<Result<DemoSeedResult>> seed() => _guard(() async {
    final res = await _client.rpc('demo_seed');
    return DemoSeedResult.fromJson(Map<String, dynamic>.from(res as Map));
  }, fallback: 'We could not set up the demo. Only an admin can.');

  @override
  Future<Result<DemoResetResult>> reset() => _guard(() async {
    final res = await _client.rpc('demo_reset');
    return DemoResetResult.fromJson(Map<String, dynamic>.from(res as Map));
  }, fallback: 'We could not reset the demo. Only an admin can.');

  @override
  Future<Result<void>> botAct(
    String requestId,
    BotAction action, {
    List<QuoteItem>? items,
  }) => _guard(
    () => _client.rpc(
      'demo_bot_act',
      params: {
        'p_request_id': requestId,
        'p_action': action.db,
        if (items != null)
          'p_payload': {
            'items': [for (final i in items) i.toJson()],
          },
      },
    ),
    fallback: 'The demo mechanic could not do that step.',
  );
}
