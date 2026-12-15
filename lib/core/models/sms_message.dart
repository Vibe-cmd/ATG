/// Mirrors the `sms_kind_t` Postgres enum.
enum SmsKind {
  otp,
  alert,
  receipt,
  info;

  static SmsKind parse(Object? raw) => SmsKind.values.firstWhere(
    (k) => k.name == raw,
    orElse: () => SmsKind.info,
  );
}

/// One simulated SMS (a row of `sms_outbox`).
class SmsMessage {
  const SmsMessage({
    required this.id,
    required this.toUserId,
    required this.body,
    required this.kind,
    required this.createdAt,
    this.toPhone,
    this.read = false,
  });

  final String id;
  final String toUserId;
  final String? toPhone;
  final String body;
  final SmsKind kind;
  final bool read;
  final DateTime createdAt;

  factory SmsMessage.fromJson(Map<String, dynamic> json) => SmsMessage(
    id: json['id'] as String,
    toUserId: json['to_user_id'] as String,
    toPhone: json['to_phone'] as String?,
    body: (json['body'] as String?) ?? '',
    kind: SmsKind.parse(json['kind']),
    read: (json['read'] as bool?) ?? false,
    createdAt:
        DateTime.tryParse((json['created_at'] as String?) ?? '')?.toLocal() ??
        DateTime.now(),
  );

  SmsMessage copyWith({bool? read}) => SmsMessage(
    id: id,
    toUserId: toUserId,
    toPhone: toPhone,
    body: body,
    kind: kind,
    createdAt: createdAt,
    read: read ?? this.read,
  );
}
