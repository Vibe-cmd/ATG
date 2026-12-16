import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../domain/chatbot_engine.dart';
import '../domain/chatbot_flows.dart';
import '../providers/chatbot_providers.dart';
import '../widgets/chat_bubbles.dart';

/// `/chatbot`: the full-screen version of the Home bubble. One-tap replies
/// walk a decision tree; the end is a request with a triage note, the
/// emergency screen, fuel delivery, the fuel pumps or a few safe steps.
/// `?start=<flow id>` begins inside a flow (the Home replies do this).
class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key, this.start});

  final String? start;

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen> {
  final _scroll = ScrollController();
  ChatState? _state;
  ChatbotEngine? _engine;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _ensureStarted(ChatbotFlows flows) {
    if (_engine != null) return;
    _engine = ChatbotEngine(flows);
    _state = _engine!.begin(flowId: widget.start);
  }

  void _tap(int index) {
    setState(() => _state = _engine!.choose(_state!, index));
    // Let the new bubble lay out, then scroll to it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: AtgDurations.quick,
        curve: Curves.easeOut,
      );
    });
  }

  void _restart() => setState(() => _state = _engine!.begin());

  @override
  Widget build(BuildContext context) {
    final flows = ref.watch(chatbotFlowsProvider);
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
                        'ATG assistant',
                        style: AtgText.title(size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: flows.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                  error: (e, _) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: ErrorCard(
                      message:
                          'The assistant could not start. You can still send '
                          'a request from Home.',
                      onRetry: () => ref.invalidate(chatbotFlowsProvider),
                    ),
                  ),
                  data: (data) {
                    _ensureStarted(data);
                    return _Conversation(
                      scroll: _scroll,
                      engine: _engine!,
                      state: _state!,
                      disclaimer: data.disclaimer,
                      onTap: _tap,
                      onRestart: _restart,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Conversation extends StatelessWidget {
  const _Conversation({
    required this.scroll,
    required this.engine,
    required this.state,
    required this.disclaimer,
    required this.onTap,
    required this.onRestart,
  });

  final ScrollController scroll;
  final ChatbotEngine engine;
  final ChatState state;
  final String disclaimer;
  final ValueChanged<int> onTap;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final choices = engine.choicesAt(state);
    final end = engine.endOf(state);
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            children: [
              for (final e in state.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ChatBubble(entry: e),
                ),
              if (end != null) ...[
                const SizedBox(height: 4),
                _EndPanel(engine: engine, state: state, end: end),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (choices.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < choices.length; i++)
                      QuickReplyChip(
                        label: choices[i].label,
                        onTap: () => onTap(i),
                      ),
                  ],
                ),
              if (state.nodeId != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: GlassPill(
                    label: 'Start over',
                    icon: Icons.refresh_rounded,
                    onTap: onRestart,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                disclaimer,
                style: AtgText.caption(size: 11.5),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the conversation hands over to, once a branch ends.
class _EndPanel extends StatelessWidget {
  const _EndPanel({
    required this.engine,
    required this.state,
    required this.end,
  });

  final ChatbotEngine engine;
  final ChatState state;
  final ChatEnd end;

  @override
  Widget build(BuildContext context) {
    switch (end.type) {
      case ChatEndType.showSteps:
        return const SizedBox.shrink();
      case ChatEndType.createRequest:
        final note = engine.triageFor(state)!;
        final chips = [?note.likelyCause, ...note.symptoms];
        return GlassCard(
          key: const ValueKey('chatbot-request-card'),
          radius: AtgRadii.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('WHAT MECHANICS WILL SEE', style: AtgText.label()),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < chips.length; i++)
                    StatusChip(
                      label: chips[i],
                      color: i == 0 && note.likelyCause != null
                          ? AtgColors.red
                          : AtgColors.azure,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              PrimaryCta(
                label: 'Find a mechanic',
                icon: Icons.build_rounded,
                onPressed: () =>
                    context.push(AppRoutes.newRequest, extra: note.toJson()),
              ),
            ],
          ),
        );
      case ChatEndType.openEmergency:
        return PrimaryCta(
          label: 'Open emergency numbers',
          icon: Icons.local_hospital_rounded,
          onPressed: () => context.push(AppRoutes.emergency),
        );
      case ChatEndType.openFuelDelivery:
        return PrimaryCta(
          label: 'Order fuel delivery',
          icon: Icons.local_gas_station_rounded,
          onPressed: () => context.push(
            Uri(
              path: AppRoutes.fuelDelivery,
              queryParameters: {'fuel': ?end.fuel},
            ).toString(),
          ),
        );
      case ChatEndType.openFuelStations:
        return PrimaryCta(
          label: 'Show fuel stations',
          icon: Icons.local_gas_station_rounded,
          onPressed: () => context.push(
            Uri(
              path: AppRoutes.fuelStations,
              queryParameters: {'fuel': ?end.fuel},
            ).toString(),
          ),
        );
    }
  }
}
