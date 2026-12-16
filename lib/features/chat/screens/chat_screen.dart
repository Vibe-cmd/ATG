import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/job_models.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/live_job_text.dart';
import '../../../core/widgets/glass/glass.dart';

/// The chat between the client and the mechanic of one job (the same screen
/// for both sides, on `/request/:id/chat` and `/m/job/:id/chat`). It is open
/// while the job is active and readable afterwards.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Anything already waiting is read as soon as the chat opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _markRead();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _markRead() {
    final me = ref.read(sessionUserIdProvider).value;
    final list = ref.read(messagesProvider(widget.requestId)).value;
    if (me == null || list == null || unreadFrom(list, me) == 0) return;
    ref.read(jobRepositoryProvider).markRead(widget.requestId);
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await ref
        .read(jobRepositoryProvider)
        .sendMessage(widget.requestId, body);
    if (!mounted) return;
    final failure = result.failureOrNull;
    setState(() {
      _sending = false;
      _error = failure?.message;
      if (failure == null) _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.requestId;
    ref.listen(messagesProvider(id), (_, _) => _markRead());
    final me = ref.watch(sessionUserIdProvider).value;
    final messages = ref.watch(messagesProvider(id));
    final request = ref.watch(requestByIdProvider(id)).value;
    final open = request?.status.isAssigned ?? true;
    final name = ref.watch(counterpartProvider(id)).value?.fullName;

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    GlassPill(
                      label: 'Back',
                      icon: Icons.arrow_back_rounded,
                      onTap: () =>
                          context.canPop() ? context.pop() : context.go('/'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        name ?? 'Chat',
                        overflow: TextOverflow.ellipsis,
                        style: AtgText.title(size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: messages.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                  error: (_, _) => Center(
                    child: Text(
                      'We could not load the chat.',
                      style: AtgText.body(),
                    ),
                  ),
                  data: (list) => list.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              'No messages yet. Say hello, or tell them where '
                              'exactly you are.',
                              textAlign: TextAlign.center,
                              style: AtgText.caption(size: 14),
                            ),
                          ),
                        )
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          itemCount: list.length,
                          itemBuilder: (context, i) {
                            final m = list[list.length - 1 - i];
                            return _Bubble(message: m, mine: m.senderId == me);
                          },
                        ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    _error!,
                    style: AtgText.body(size: 13, color: AtgColors.red),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: open
                    ? Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _text,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 1000,
                              buildCounter: (
                                _, {
                                required currentLength,
                                required isFocused,
                                required maxLength,
                              }) => null,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(),
                              decoration: const InputDecoration(
                                hintText: 'Write a message',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Semantics(
                            button: true,
                            label: 'Send message',
                            child: GlassPill(
                              label: _sending ? '…' : 'Send',
                              icon: Icons.send_rounded,
                              onTap: _sending ? null : _send,
                            ),
                          ),
                        ],
                      )
                    : GlassCard(
                        child: Text(
                          'This job has ended, so the chat is closed. You can '
                          'still read it.',
                          textAlign: TextAlign.center,
                          style: AtgText.caption(size: 13),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width * 0.75;
    final textColor = mine ? Colors.white : AtgColors.ink;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: width),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          gradient: mine
              ? const LinearGradient(colors: AtgColors.ctaGradient)
              : null,
          color: mine ? null : Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(mine ? 20 : 6),
            bottomRight: Radius.circular(mine ? 6 : 20),
          ),
          border: mine
              ? null
              : Border.all(color: Colors.white, width: AtgGlass.borderWidth),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message.body, style: AtgText.body(size: 15, color: textColor)),
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  clockText(message.sentAt),
                  style: AtgText.caption(
                    size: 10.5,
                    color: mine ? Colors.white70 : AtgColors.mute,
                  ),
                ),
                if (mine) ...[
                  const SizedBox(width: 4),
                  Semantics(
                    label: message.isRead ? 'Read' : 'Sent',
                    child: Icon(
                      message.isRead
                          ? Icons.done_all_rounded
                          : Icons.done_rounded,
                      key: ValueKey(message.isRead ? 'tick-read' : 'tick-sent'),
                      size: 15,
                      color: message.isRead ? Colors.white : Colors.white70,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
