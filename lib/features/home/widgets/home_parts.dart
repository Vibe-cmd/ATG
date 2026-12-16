import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/quick_replies.dart';

/// One tile of the action dock: a white rounded square and a label.
class DockTile extends StatelessWidget {
  const DockTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AtgColors.azure,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        child: ExcludeSemantics(
          child: Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(AtgRadii.tile),
              onTap: onTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AtgColors.shadow.withValues(alpha: 0.14),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: color, size: 25),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: AtgText.body(size: 12)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The chatbot bubble: a question and one-tap replies, no typing.
class ChatbotBubble extends StatelessWidget {
  const ChatbotBubble({
    super.key,
    required this.onReply,
    this.replies = homeQuickReplies,
  });

  final ValueChanged<QuickReply> onReply;

  /// The one-tap replies: the starts of the chatbot flows once they are
  /// loaded, a built-in set until then.
  final List<QuickReply> replies;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: 30,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: AtgColors.botGradient,
                  ),
                ),
                child: const Icon(
                  Icons.chat_bubble_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'What’s happening with the car?',
                      style: AtgText.body(size: 14),
                    ),
                    Text(
                      'ATG assistant · replies in seconds',
                      style: AtgText.caption(size: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < replies.length; i++)
                QuickReplyChip(
                  label: replies[i].label,
                  // The mockup highlights the first suggestion.
                  selected: i == 0,
                  onTap: () => onReply(replies[i]),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
