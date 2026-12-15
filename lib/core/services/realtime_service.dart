import 'dart:async';

/// Live messages between devices (location broadcast, chat). Built on
/// Supabase Realtime in Phase 4; the in-memory version serves tests.
abstract interface class RealtimeService {
  Stream<Map<String, dynamic>> subscribe(String channel);
  Future<void> broadcast(String channel, Map<String, dynamic> payload);
}

class InMemoryRealtimeService implements RealtimeService {
  final _channels = <String, StreamController<Map<String, dynamic>>>{};

  StreamController<Map<String, dynamic>> _of(String channel) => _channels
      .putIfAbsent(channel, StreamController<Map<String, dynamic>>.broadcast);

  @override
  Stream<Map<String, dynamic>> subscribe(String channel) => _of(channel).stream;

  @override
  Future<void> broadcast(String channel, Map<String, dynamic> payload) async =>
      _of(channel).add(payload);
}

/// Supabase Realtime. Built in Phase 4.
class SupabaseRealtimeService implements RealtimeService {
  @override
  Stream<Map<String, dynamic>> subscribe(String channel) =>
      throw UnimplementedError('Supabase Realtime is wired in Phase 4.');

  @override
  Future<void> broadcast(String channel, Map<String, dynamic> payload) =>
      throw UnimplementedError('Supabase Realtime is wired in Phase 4.');
}
