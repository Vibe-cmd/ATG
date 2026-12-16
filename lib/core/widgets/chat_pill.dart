import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../services/job_providers.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import 'glass/glass.dart';

/// The "Chat" pill with a badge for unread messages from the other party.
class ChatPill extends ConsumerWidget {
  const ChatPill({super.key, required this.requestId, required this.onTap});

  final String requestId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider(requestId));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GlassPill(
          label: 'Chat',
          icon: Icons.chat_bubble_rounded,
          onTap: onTap,
          semanticLabel: unread == 0
              ? 'Open chat'
              : 'Open chat, $unread unread ${unread == 1 ? 'message' : 'messages'}',
        ),
        if (unread > 0)
          Positioned(
            top: -6,
            right: -4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: AtgColors.red,
                borderRadius: BorderRadius.circular(AtgRadii.pill),
                border: Border.all(color: Colors.white, width: 2),
              ),
              alignment: Alignment.center,
              child: Text(
                unread > 9 ? '9+' : '$unread',
                key: const ValueKey('chat-unread-badge'),
                style: AtgText.caption(size: 11, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}
