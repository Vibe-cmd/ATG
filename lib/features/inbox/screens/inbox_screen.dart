import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/sms_message.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart';
import '../providers/inbox_providers.dart';

/// The simulated SMS inbox. Every "SMS" the app sends (OTP codes, alerts)
/// lands here, because nothing is ever sent to a real phone in the demo.
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(smsInboxProvider);

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GlassPill(
                      label: 'Back',
                      icon: Icons.arrow_back_rounded,
                      onTap: () =>
                          context.canPop() ? context.pop() : context.go('/'),
                    ),
                    const Spacer(),
                    const StatusChip(label: 'Demo', color: AtgColors.violet),
                  ],
                ),
                const SizedBox(height: 22),
                Text('SMS inbox', style: AtgText.headline(34)),
                const SizedBox(height: 6),
                Text(
                  'Messages the app would send to your phone appear here instead.',
                  style: AtgText.caption(size: 14.5),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: inbox.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(color: AtgColors.azure),
                    ),
                    error: (_, _) => Align(
                      alignment: Alignment.topCenter,
                      child: ErrorCard(
                        message: 'Could not load your messages.',
                        onRetry: () => ref.invalidate(smsInboxProvider),
                      ),
                    ),
                    data: (messages) => messages.isEmpty
                        ? const _Empty()
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: messages.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) => _SmsTile(
                              message: messages[i],
                              onOpen: () => ref
                                  .read(smsOutboxStoreProvider)
                                  .markRead(messages[i].id),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: GlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.mark_email_unread_outlined,
              color: AtgColors.azure,
              size: 34,
            ),
            const SizedBox(height: 10),
            Text('No messages yet', style: AtgText.title()),
            const SizedBox(height: 4),
            Text(
              'Verification codes and alerts will show up here.',
              style: AtgText.caption(size: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _SmsTile extends StatelessWidget {
  const _SmsTile({required this.message, required this.onOpen});

  final SmsMessage message;
  final VoidCallback onOpen;

  IconData get _icon => switch (message.kind) {
    SmsKind.otp => Icons.password_rounded,
    SmsKind.alert => Icons.warning_amber_rounded,
    SmsKind.receipt => Icons.receipt_long_rounded,
    SmsKind.info => Icons.chat_bubble_outline_rounded,
  };

  String get _time {
    final t = message.createdAt;
    String two(int n) => n.toString().padLeft(2, '0');
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${two(t.minute)} ${t.hour < 12 ? 'am' : 'pm'}';
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: AtgRadii.cardSm,
      padding: const EdgeInsets.all(14),
      onTap: message.read ? null : onOpen,
      semanticLabel:
          '${message.read ? '' : 'Unread. '}SMS at $_time: ${message.body}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: AtgColors.azure.withValues(alpha: 0.12),
            ),
            child: Icon(_icon, color: AtgColors.azure, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('ATG', style: AtgText.title(size: 15)),
                    const SizedBox(width: 8),
                    Text(_time, style: AtgText.caption(size: 11.5)),
                    const Spacer(),
                    if (!message.read)
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: AtgColors.azure,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(message.body, style: AtgText.body(size: 13.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
