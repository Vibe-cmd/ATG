import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sms_message.dart';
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

  @override
  Stream<List<SmsMessage>> watch(String userId) => _client
      .from('sms_outbox')
      .stream(primaryKey: ['id'])
      .eq('to_user_id', userId)
      .order('created_at', ascending: false)
      .map((rows) => rows.map(SmsMessage.fromJson).toList());

  @override
  Future<void> markRead(String id) async {
    await _client.from('sms_outbox').update({'read': true}).eq('id', id);
  }
}
