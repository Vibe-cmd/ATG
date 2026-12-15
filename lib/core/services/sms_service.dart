import '../models/sms_message.dart';

/// Storage behind the simulated SMS inbox (`sms_outbox`).
abstract interface class SmsOutboxStore {
  Future<void> insert({
    required String toUserId,
    String? toPhone,
    required String body,
    required SmsKind kind,
  });

  /// Newest first. Emits again whenever the table changes.
  Stream<List<SmsMessage>> watch(String userId);

  Future<void> markRead(String id);
}

/// Sends an SMS. In the demo it only writes a row the in-app inbox shows.
abstract interface class SmsService {
  Future<void> send({
    required String toUserId,
    String? toPhone,
    required String body,
    SmsKind kind = SmsKind.info,
  });
}

class SimulatedSmsService implements SmsService {
  const SimulatedSmsService(this._store);

  final SmsOutboxStore _store;

  @override
  Future<void> send({
    required String toUserId,
    String? toPhone,
    required String body,
    SmsKind kind = SmsKind.info,
  }) => _store.insert(
    toUserId: toUserId,
    toPhone: toPhone,
    body: body,
    kind: kind,
  );
}

/// A real SMS gateway. Not built (see DESIGN.md "Later").
class LiveSmsService implements SmsService {
  @override
  Future<void> send({
    required String toUserId,
    String? toPhone,
    required String body,
    SmsKind kind = SmsKind.info,
  }) => throw UnimplementedError('Real SMS is not built.');
}
