import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/request_models.dart';
import '../utils/log.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';

/// Requests and the cards offered to mechanics. Every rule lives in the
/// database functions (migration 0006); this class only calls them.
abstract interface class RequestRepository {
  /// `create_request`. Returns the new request's id.
  Future<Result<String>> create(NewRequest request);

  /// `accept_request`: the first mechanic wins, the rest are told it was taken.
  Future<Result<void>> accept(String requestId);

  /// `decline_request`.
  Future<Result<void>> decline(String requestId);

  /// `escalate_request`: widen the search, then offer a tow or helpline.
  Future<Result<EscalationResult>> escalate(String requestId);

  /// `cancel_request`.
  Future<Result<void>> cancel(String requestId, {String? reason});

  /// `request_counterpart`: the other party's details, once accepted.
  Future<Result<Counterpart>> counterpart(String requestId);

  /// `demo_bot_act`: a simulated mechanic accepts (demo only).
  Future<Result<void>> botAccept(String requestId);

  /// How many mechanics were offered the request.
  Future<Result<int>> countOffered(String requestId);

  Future<Result<ServiceRequest?>> fetch(String requestId);

  /// One request, kept fresh.
  Stream<ServiceRequest?> watchRequest(String requestId);

  /// The client's open request, or null.
  Stream<ServiceRequest?> watchActiveForClient(String userId);

  /// The mechanic's active job, or null.
  Stream<ServiceRequest?> watchActiveJob(String mechanicId);

  /// Cards waiting for this mechanic to accept or decline.
  Stream<List<RequestCandidate>> watchPendingCards(String mechanicId);
}

class SupabaseRequestRepository implements RequestRepository {
  const SupabaseRequestRepository(this._client);

  final SupabaseClient _client;

  Future<Result<T>> _guard<T>(
    Future<T> Function() body, {
    required String fallback,
  }) async {
    try {
      return Ok(await body());
    } on Object catch (e) {
      return Err(failureFrom(e, tag: 'request', fallback: fallback));
    }
  }

  @override
  Future<Result<String>> create(NewRequest request) => _guard(() async {
    final id = await _client.rpc(
      'create_request',
      params: request.toRpcParams(),
    );
    return id as String;
  }, fallback: 'We could not send your request.');

  @override
  Future<Result<void>> accept(String requestId) => _guard(
    () => _client.rpc('accept_request', params: {'p_request_id': requestId}),
    fallback: 'We could not accept that request.',
  );

  @override
  Future<Result<void>> decline(String requestId) => _guard(
    () => _client.rpc('decline_request', params: {'p_request_id': requestId}),
    fallback: 'We could not skip that request.',
  );

  @override
  Future<Result<EscalationResult>> escalate(String requestId) =>
      _guard(() async {
        final res = await _client.rpc(
          'escalate_request',
          params: {'p_request_id': requestId},
        );
        return EscalationResult.fromJson(Map<String, dynamic>.from(res as Map));
      }, fallback: 'We could not widen the search.');

  @override
  Future<Result<void>> cancel(String requestId, {String? reason}) => _guard(
    () => _client.rpc(
      'cancel_request',
      params: {'p_request_id': requestId, 'p_reason': reason},
    ),
    fallback: 'We could not cancel the request.',
  );

  @override
  Future<Result<Counterpart>> counterpart(String requestId) => _guard(() async {
    final res = await _client.rpc(
      'request_counterpart',
      params: {'p_request_id': requestId},
    );
    final rows = res is List ? res : [res];
    return Counterpart.fromJson(Map<String, dynamic>.from(rows.first as Map));
  }, fallback: 'We could not load the details.');

  @override
  Future<Result<void>> botAccept(String requestId) => _guard(
    () => _client.rpc(
      'demo_bot_act',
      params: {'p_request_id': requestId, 'p_action': 'accept'},
    ),
    fallback: 'The demo mechanic could not accept.',
  );

  @override
  Future<Result<int>> countOffered(String requestId) => _guard(() async {
    final rows = await _client
        .from('request_candidates')
        .select('mechanic_id')
        .eq('request_id', requestId);
    return rows.length;
  }, fallback: 'We could not count the mechanics.');

  @override
  Future<Result<ServiceRequest?>> fetch(String requestId) => _guard(() async {
    final row = await _client
        .from('service_requests')
        .select(serviceRequestColumns)
        .eq('id', requestId)
        .maybeSingle();
    return row == null ? null : ServiceRequest.fromJson(row);
  }, fallback: 'We could not load the request.');

  Future<ServiceRequest?> _one(
    PostgrestFilterBuilder<List<Map<String, dynamic>>> q,
  ) async {
    final rows = await q.order('created_at', ascending: false).limit(1);
    return rows.isEmpty ? null : ServiceRequest.fromJson(rows.first);
  }

  @override
  Stream<ServiceRequest?> watchRequest(String requestId) => _watch(
    channel: 'request_$requestId',
    table: 'service_requests',
    filterColumn: 'id',
    filterValue: requestId,
    load: () async {
      final row = await _client
          .from('service_requests')
          .select(serviceRequestColumns)
          .eq('id', requestId)
          .maybeSingle();
      return row == null ? null : ServiceRequest.fromJson(row);
    },
  );

  @override
  Stream<ServiceRequest?> watchActiveForClient(String userId) => _watch(
    channel: 'client_requests_$userId',
    table: 'service_requests',
    filterColumn: 'client_id',
    filterValue: userId,
    load: () => _one(
      _client
          .from('service_requests')
          .select(serviceRequestColumns)
          .eq('client_id', userId)
          .inFilter('status', RequestStatus.openDb),
    ),
  );

  @override
  Stream<ServiceRequest?> watchActiveJob(String mechanicId) => _watch(
    channel: 'mechanic_jobs_$mechanicId',
    table: 'service_requests',
    filterColumn: 'mechanic_id',
    filterValue: mechanicId,
    load: () => _one(
      _client
          .from('service_requests')
          .select(serviceRequestColumns)
          .eq('mechanic_id', mechanicId)
          .inFilter('status', const [
            'accepted',
            'en_route',
            'arrived',
            'in_service',
          ]),
    ),
  );

  @override
  Stream<List<RequestCandidate>> watchPendingCards(String mechanicId) => _watch(
    channel: 'cards_$mechanicId',
    table: 'request_candidates',
    filterColumn: 'mechanic_id',
    filterValue: mechanicId,
    load: () async {
      final rows = await _client
          .from('request_candidates')
          .select()
          .eq('mechanic_id', mechanicId)
          .eq('response', 'pending')
          .order('notified_at', ascending: false);
      return rows.map(RequestCandidate.fromJson).toList();
    },
  );

  /// Loads once, reloads on every change to the table, and reloads again when
  /// the Realtime subscription is confirmed (a row written while Realtime was
  /// still connecting would be missed otherwise; see D-016). If Realtime
  /// cannot connect, a slow timer keeps the data fresh.
  Stream<T> _watch<T>({
    required String channel,
    required String table,
    required String filterColumn,
    required String filterValue,
    required Future<T> Function() load,
  }) {
    late final StreamController<T> controller;
    RealtimeChannel? realtime;
    Timer? fallback;

    Future<void> reload() async {
      try {
        final value = await load();
        if (!controller.isClosed) controller.add(value);
      } on Object catch (e) {
        log('request', '$table load failed: ${e.runtimeType}');
        if (!controller.isClosed) controller.addError(e);
      }
    }

    controller = StreamController<T>(
      onListen: () {
        reload();
        realtime = _client
            .channel(channel)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: table,
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: filterColumn,
                value: filterValue,
              ),
              callback: (_) => reload(),
            )
            .subscribe((status, error) {
              if (status == RealtimeSubscribeStatus.subscribed) {
                fallback?.cancel();
                fallback = null;
                reload();
              } else if (status == RealtimeSubscribeStatus.channelError ||
                  status == RealtimeSubscribeStatus.timedOut) {
                fallback ??= Timer.periodic(
                  const Duration(seconds: 4),
                  (_) => reload(),
                );
              }
            });
      },
      onCancel: () async {
        fallback?.cancel();
        final c = realtime;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return controller.stream;
  }
}
