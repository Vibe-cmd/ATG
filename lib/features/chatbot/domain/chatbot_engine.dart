import 'chatbot_flows.dart';

/// One line of the conversation as the screen draws it.
class ChatEntry {
  const ChatEntry.bot(this.text, {this.steps = const []}) : fromUser = false;

  const ChatEntry.user(this.text) : fromUser = true, steps = const [];

  final String text;
  final bool fromUser;

  /// A short numbered list under a bot line (the "show steps" ends).
  final List<String> steps;
}

/// What a tap in the conversation means, in the order the screen shows it.
class ChatChoice {
  const ChatChoice({required this.label, required this.next, this.tag});

  final String label;

  /// A node id, or a flow id when the node is the root (the starting choices).
  final String next;
  final String? tag;
}

/// The summary that travels with a request (`service_requests.triage_note`).
/// Mechanics see [likelyCause] first and then the [symptoms] as chips.
class TriageNote {
  const TriageNote({
    required this.problem,
    required this.symptoms,
    required this.flow,
    this.likelyCause,
  });

  /// A `problem_t` value, for example `dead_battery`.
  final String problem;
  final String? likelyCause;
  final List<String> symptoms;
  final String flow;

  Map<String, dynamic> toJson() => {
    'problem': problem,
    'likely_cause': ?likelyCause,
    'symptoms': symptoms,
    'flow': flow,
    'source': 'chatbot',
  };
}

/// An immutable point in a conversation. The engine makes a new one on every tap.
class ChatState {
  const ChatState({
    required this.entries,
    this.nodeId,
    this.tags = const [],
    this.flowsVisited = const [],
  });

  /// What has been said so far.
  final List<ChatEntry> entries;

  /// The node the user is at, or null at the very start.
  final String? nodeId;

  /// Tag keys collected from the taps, in order.
  final List<String> tags;

  /// Flows entered, in order; the rules of these flows can fire.
  final List<String> flowsVisited;
}

/// Walks [ChatbotFlows]. Pure: no I/O, no clock, no randomness.
class ChatbotEngine {
  const ChatbotEngine(this.flows);

  final ChatbotFlows flows;

  /// Starts at the greeting, or inside [flowId] when the user already tapped a
  /// reply on Home. An unknown [flowId] falls back to the greeting.
  ChatState begin({String? flowId}) {
    final greeting = ChatState(entries: [ChatEntry.bot(flows.greeting)]);
    if (flowId == null || !flows.flows.containsKey(flowId)) return greeting;
    final label = flows.starts
        .where((s) => s.flow == flowId)
        .map((s) => s.label)
        .firstOrNull;
    return _enter(
      ChatState(
        entries: [
          ...greeting.entries,
          if (label != null) ChatEntry.user(label),
        ],
      ),
      flows.flows[flowId]!.start,
    );
  }

  ChatNode? nodeOf(ChatState s) =>
      s.nodeId == null ? null : flows.nodes[s.nodeId];

  /// The end reached, or null while the conversation is still asking.
  ChatEnd? endOf(ChatState s) => nodeOf(s)?.end;

  /// Taps available now: the starting choices at the root, a node's options, or
  /// the "then" taps after a list of steps.
  List<ChatChoice> choicesAt(ChatState s) {
    final node = nodeOf(s);
    if (node == null) {
      return [
        for (final st in flows.starts)
          ChatChoice(label: st.label, next: st.flow),
      ];
    }
    final options = node.end?.then ?? node.options;
    return [
      for (final o in options)
        ChatChoice(label: o.label, next: o.next, tag: o.tag),
    ];
  }

  /// Takes choice number [index]. Throws [RangeError] for a tap that does not
  /// exist (the screen only shows real ones).
  ChatState choose(ChatState s, int index) {
    final choices = choicesAt(s);
    RangeError.checkValidIndex(index, choices, 'index');
    final c = choices[index];
    final withTap = ChatState(
      entries: [...s.entries, ChatEntry.user(c.label)],
      nodeId: s.nodeId,
      tags: [...s.tags, if (c.tag != null && !s.tags.contains(c.tag)) c.tag!],
      flowsVisited: s.flowsVisited,
    );
    if (s.nodeId == null) return _enter(withTap, flows.flows[c.next]!.start);
    return _enter(withTap, c.next);
  }

  ChatState _enter(ChatState s, String nodeId) {
    final node = flows.nodes[nodeId]!;
    final text = node.text;
    final steps = node.end?.steps ?? const <String>[];
    return ChatState(
      entries: [
        ...s.entries,
        if (text != null || steps.isNotEmpty)
          ChatEntry.bot(text ?? '', steps: steps),
      ],
      nodeId: nodeId,
      tags: s.tags,
      flowsVisited: [
        ...s.flowsVisited,
        if (!s.flowsVisited.contains(node.flow)) node.flow,
      ],
    );
  }

  /// The first rule (file order, so most specific first) whose tags are all
  /// present and whose flow the conversation went through.
  TriageRule? ruleFor(ChatState s) {
    for (final r in flows.rules) {
      if (!s.flowsVisited.contains(r.flow)) continue;
      if (r.requires.every(s.tags.contains)) return r;
    }
    return null;
  }

  /// The triage note for a [ChatEndType.createRequest] end, else null.
  TriageNote? triageFor(ChatState s) {
    if (endOf(s)?.type != ChatEndType.createRequest) return null;
    final rule = ruleFor(s);
    final flow = s.flowsVisited.isEmpty
        ? null
        : flows.flows[s.flowsVisited.last];
    final symptoms = <String>[];
    for (final t in s.tags) {
      final label = flows.tags[t];
      if (label != null && !symptoms.contains(label)) symptoms.add(label);
    }
    return TriageNote(
      problem: rule?.problem ?? flow?.problem ?? 'other',
      likelyCause: rule?.cause,
      symptoms: symptoms.take(6).toList(),
      flow: flow?.id ?? '',
    );
  }
}
