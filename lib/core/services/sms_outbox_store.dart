import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sms_message.dart';
import '../utils/log.dart';
import 'sms_service.dart';

/// Supabase-backed [SmsOutboxStore]. Row level security limits every query to
/// the signed-in user's own rows.
class SupabaseSmsOutboxStore implements SmsOutboxStore {
  const SupabaseSmsOutboxStore(this._client);

  final SupabaseClient _client;

  @override
  Future<void> insert({
    required String toUserId,
    String? toPhone,
    required String body,
    required SmsKind kind,
  }) async {
    await _client.from('sms_outbox').insert({
      'to_user_id': toUserId,
      'to_phone': toPhone,
      'body': body,
      'kind': kind.name,
    });
  }

  /// Loads the inbox, then reloads whenever the table changes. It also
  /// reloads once the Realtime subscription is confirmed, because a row
  /// inserted while Realtime was still connecting would otherwise be missed.
  /// If Realtime cannot connect, a slow timer keeps the inbox fresh.
  @override
  Stream<List<SmsMessage>> watch(String userId) {
    late final StreamController<List<SmsMessage>> controller;
    RealtimeChannel? channel;
    Timer? fallback;

    Future<void> load() async {
      try {
        final rows = await _client
            .from('sms_outbox')
            .select()
            .eq('to_user_id', userId)
            .order('created_at', ascending: false);
        if (!controller.isClosed) {
          controller.add(rows.map(SmsMessage.fromJson).toList());
        }
      } on Object catch (e) {
        log('sms', 'inbox load failed: ${e.runtimeType}');
        if (!controller.isClosed) controller.addError(e);
      }
    }

    controller = StreamController<List<SmsMessage>>(
      onListen: () {
        load();
        channel = _client
            .channel('sms_outbox_$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'sms_outbox',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'to_user_id',
                value: userId,
              ),
              callback: (_) => load(),
            )
            .subscribe((status, error) {
              if (status == RealtimeSubscribeStatus.subscribed) {
                fallback?.cancel();
                fallback = null;
                load();
              } else if (status == RealtimeSubscribeStatus.channelError ||
                  status == RealtimeSubscribeStatus.timedOut) {
                fallback ??= Timer.periodic(
                  const Duration(seconds: 5),
                  (_) => load(),
                );
              }
            });
      },
      onCancel: () async {
        fallback?.cancel();
        final c = channel;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return controller.stream;
  }

  @override
  Future<void> markRead(String id) async {
    await _client.from('sms_outbox').update({'read': true}).eq('id', id);
  }
}
