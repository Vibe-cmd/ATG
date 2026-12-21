import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/log.dart';

/// Live messages between devices: the location broadcast of a job
/// (`loc:{request_id}`). The in-memory version serves tests.
abstract interface class RealtimeService {
  /// Payloads sent by other devices on [channel]. The channel is joined when
  /// the first listener arrives and left when the last one goes.
  Stream<Map<String, dynamic>> subscribe(String channel);

  /// Sends [payload] to the other devices on [channel].
  Future<void> broadcast(String channel, Map<String, dynamic> payload);

  /// Leaves [channel] (a device that only sends has no listener to do it).
  Future<void> leave(String channel);
}

class InMemoryRealtimeService implements RealtimeService {
  final _channels = <String, StreamController<Map<String, dynamic>>>{};

  /// Every payload ever sent, in order, for tests.
  final sent = <({String channel, Map<String, dynamic> payload})>[];

  StreamController<Map<String, dynamic>> _of(String channel) => _channels
      .putIfAbsent(channel, StreamController<Map<String, dynamic>>.broadcast);

  @override
  Stream<Map<String, dynamic>> subscribe(String channel) => _of(channel).stream;

  @override
  Future<void> broadcast(String channel, Map<String, dynamic> payload) async {
    sent.add((channel: channel, payload: payload));
    _of(channel).add(payload);
  }

  @override
  Future<void> leave(String channel) async {}
}

const _event = 'pos';

/// How a job's channel is joined. `self: true` matters on one phone: the
/// presenter's own bot sends the mechanic's positions from the same app that
/// draws the client's map, and with `self: false` the server never echoes a
/// message back to the connection that sent it, so the marker stayed still,
/// the ETA froze and "Signal lost" showed (found in Phase 7a on a release
/// build). Echoes of a device's own role are dropped by the role filter in
/// `_fixes`, so two phones behave as before.
const realtimeChannelOptions = RealtimeChannelConfig(self: true, ack: false);

class _Open {
  _Open(this.channel);

  final RealtimeChannel channel;
  final controller = StreamController<Map<String, dynamic>>.broadcast();
  int listeners = 0;
}

/// Supabase Realtime broadcast. A job's channel is public, but its name holds
/// the request id, which only the two parties know (limitation L-022 in the
/// blackbook: not a private channel with its own policies). Nothing here is
/// written to the database.
class SupabaseRealtimeService implements RealtimeService {
  SupabaseRealtimeService(this._client);

  final SupabaseClient _client;
  final _open = <String, _Open>{};

  _Open _join(String name) => _open.putIfAbsent(name, () {
    final channel = _client.channel(name, opts: realtimeChannelOptions);
    final entry = _Open(channel);
    channel.onBroadcast(
      event: _event,
      callback: (payload) {
        // The server wraps what was sent in {event, type, payload}.
        final inner = payload['payload'];
        entry.controller.add(
          inner is Map ? Map<String, dynamic>.from(inner) : payload,
        );
      },
    );
    channel.subscribe();
    return entry;
  });

  @override
  Stream<Map<String, dynamic>> subscribe(String channel) {
    late final StreamController<Map<String, dynamic>> out;
    StreamSubscription<Map<String, dynamic>>? sub;
    out = StreamController<Map<String, dynamic>>(
      onListen: () {
        final entry = _join(channel);
        entry.listeners++;
        sub = entry.controller.stream.listen(out.add);
      },
      onCancel: () async {
        await sub?.cancel();
        final entry = _open[channel];
        if (entry != null && --entry.listeners <= 0) await leave(channel);
      },
    );
    return out.stream;
  }

  @override
  Future<void> broadcast(String channel, Map<String, dynamic> payload) async {
    try {
      await _join(channel).channel.sendBroadcastMessage(
        event: _event,
        payload: Map<String, dynamic>.from(payload),
      );
    } on Object catch (e) {
      // A dropped position is harmless: the next one follows in 2 seconds.
      log('realtime', 'broadcast failed: ${e.runtimeType}');
    }
  }

  @override
  Future<void> leave(String channel) async {
    final entry = _open.remove(channel);
    if (entry == null) return;
    await entry.controller.close();
    await _client.removeChannel(entry.channel);
  }
}
