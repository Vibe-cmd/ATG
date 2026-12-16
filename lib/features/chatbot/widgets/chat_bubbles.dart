import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/chatbot_engine.dart';

/// One line of the conversation: the assistant on the left in glass, the user
/// on the right in azure.
class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.entry});

  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width * 0.82;
    if (entry.fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Semantics(
            label: 'You said: ${entry.text}',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(6),
                  ),
                  gradient: LinearGradient(
                    colors: [AtgColors.azure, AtgColors.azureCta],
                  ),
                ),
                child: Text(
                  entry.text,
                  style: AtgText.body(size: 14, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: GlassCard(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          semanticLabel: 'Assistant: ${entry.text}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (entry.text.isNotEmpty)
                Text(entry.text, style: AtgText.body(size: 14)),
              for (var i = 0; i < entry.steps.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    top: i == 0 && entry.text.isEmpty ? 0 : 8,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AtgColors.sky,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: AtgText.label(color: AtgColors.azure),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          entry.steps[i],
                          style: AtgText.body(size: 13.5),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
