import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/sms_message.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/session_providers.dart';

/// The signed-in user's simulated SMS, newest first, kept live by Realtime.
final smsInboxProvider = StreamProvider<List<SmsMessage>>((ref) {
  final uid = ref.watch(sessionUserIdProvider).value;
  if (uid == null) return const Stream.empty();
  return ref.watch(smsOutboxStoreProvider).watch(uid);
});

final unreadSmsCountProvider = Provider<int>((ref) {
  final messages = ref.watch(smsInboxProvider).value ?? const [];
  return messages.where((m) => !m.read).length;
});
