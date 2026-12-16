import 'dart:convert';

/// What happens when a conversation reaches the end of a branch
/// (`assets/chatbot/flows.json`, DESIGN.md section 6, "Chatbot design").
enum ChatEndType {
  createRequest('create_request'),
  openFuelDelivery('open_fuel_delivery'),
  openFuelStations('open_fuel_stations'),
  openEmergency('open_emergency'),
  showSteps('show_steps');

  const ChatEndType(this.json);

  final String json;

  static ChatEndType? tryParse(Object? raw) {
    for (final t in ChatEndType.values) {
      if (t.json == raw) return t;
    }
    return null;
  }
}

/// A tap the user can make: a label, an optional tag it adds to the triage
/// note, and where it leads.
class ChatOption {
  const ChatOption({required this.label, required this.next, this.tag});

  final String label;
  final String next;
  final String? tag;
}

/// The end of a branch. [steps] is only for [ChatEndType.showSteps]; [then] are
/// the taps offered after the steps; [fuel] preselects a fuel type.
class ChatEnd {
  const ChatEnd({
    required this.type,
    this.steps = const [],
    this.then = const [],
    this.fuel,
  });

  final ChatEndType type;
  final List<String> steps;
  final List<ChatOption> then;
  final String? fuel;
}

/// One step of a flow. Either it asks something ([options]) or it ends ([end]);
/// [text] is what the assistant says (an end-only node may say nothing).
class ChatNode {
  const ChatNode({
    required this.id,
    required this.flow,
    this.text,
    this.options = const [],
    this.end,
  });

  final String id;
  final String flow;
  final String? text;
  final List<ChatOption> options;
  final ChatEnd? end;
}

class ChatFlow {
  const ChatFlow({
    required this.id,
    required this.problem,
    required this.start,
  });

  final String id;

  /// The `problem_t` value used when no rule names a likelier problem.
  final String problem;
  final String start;
}

class ChatStart {
  const ChatStart({required this.label, required this.flow});

  final String label;
  final String flow;
}

/// Maps a combination of tags to a likely cause (and a better `problem_t`).
class TriageRule {
  const TriageRule({
    required this.id,
    required this.flow,
    required this.requires,
    required this.cause,
    required this.problem,
  });

  final String id;
  final String flow;
  final List<String> requires;
  final String cause;
  final String problem;
}

/// The whole decision tree, parsed and checked once.
class ChatbotFlows {
  const ChatbotFlows({
    required this.greeting,
    required this.disclaimer,
    required this.starts,
    required this.tags,
    required this.flows,
    required this.nodes,
    required this.rules,
  });

  final String greeting;
  final String disclaimer;
  final List<ChatStart> starts;

  /// Tag key to the short phrase shown as a chip on the mechanic's card.
  final Map<String, String> tags;
  final Map<String, ChatFlow> flows;
  final Map<String, ChatNode> nodes;
  final List<TriageRule> rules;

  /// Reads and checks the JSON. Throws [FormatException] naming the first
  /// problem: a missing node, an unknown tag, an unknown end type.
  factory ChatbotFlows.parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (e) {
      throw FormatException('The chatbot file is not valid JSON: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('The chatbot file must be a JSON object.');
    }
    final json = decoded;

    String need(Map<String, dynamic> m, String key, String where) {
      final v = m[key];
      if (v is! String || v.trim().isEmpty) {
        throw FormatException('$where needs a "$key".');
      }
      return v;
    }

    final tags = <String, String>{
      for (final e in (json['tags'] as Map? ?? const {}).entries)
        e.key as String: e.value as String,
    };

    ChatOption option(Object? raw, String where) {
      if (raw is! Map<String, dynamic>) {
        throw FormatException('$where has an option that is not an object.');
      }
      final tag = raw['tag'] as String?;
      if (tag != null && !tags.containsKey(tag)) {
        throw FormatException('$where uses the unknown tag "$tag".');
      }
      return ChatOption(
        label: need(raw, 'label', where),
        next: need(raw, 'next', where),
        tag: tag,
      );
    }

    final flows = <String, ChatFlow>{};
    final nodes = <String, ChatNode>{};
    final flowMap = json['flows'];
    if (flowMap is! Map<String, dynamic> || flowMap.isEmpty) {
      throw const FormatException('The chatbot file has no flows.');
    }
    for (final entry in flowMap.entries) {
      final f = entry.value as Map<String, dynamic>;
      final id = entry.key;
      flows[id] = ChatFlow(
        id: id,
        problem: need(f, 'problem', 'Flow "$id"'),
        start: need(f, 'start', 'Flow "$id"'),
      );
      final nodeMap = f['nodes'];
      if (nodeMap is! Map<String, dynamic> || nodeMap.isEmpty) {
        throw FormatException('Flow "$id" has no nodes.');
      }
      for (final n in nodeMap.entries) {
        final nodeId = n.key;
        if (nodes.containsKey(nodeId)) {
          throw FormatException('Node "$nodeId" is defined twice.');
        }
        final m = n.value as Map<String, dynamic>;
        final where = 'Node "$nodeId"';
        ChatEnd? end;
        final rawEnd = m['end'];
        if (rawEnd != null) {
          if (rawEnd is! Map<String, dynamic>) {
            throw FormatException('$where has an end that is not an object.');
          }
          final type = ChatEndType.tryParse(rawEnd['type']);
          if (type == null) {
            throw FormatException(
              '$where has the unknown end type "${rawEnd['type']}".',
            );
          }
          end = ChatEnd(
            type: type,
            steps: [
              for (final s in rawEnd['steps'] as List? ?? []) s as String,
            ],
            then: [
              for (final o in rawEnd['then'] as List? ?? []) option(o, where),
            ],
            fuel: rawEnd['fuel'] as String?,
          );
        }
        final options = [
          for (final o in m['options'] as List? ?? []) option(o, where),
        ];
        if (end == null && options.isEmpty) {
          throw FormatException('$where neither asks anything nor ends.');
        }
        if (end != null && options.isNotEmpty) {
          throw FormatException('$where both asks something and ends.');
        }
        nodes[nodeId] = ChatNode(
          id: nodeId,
          flow: id,
          text: m['text'] as String?,
          options: options,
          end: end,
        );
      }
    }

    for (final f in flows.values) {
      if (!nodes.containsKey(f.start)) {
        throw FormatException(
          'Flow "${f.id}" starts at the missing node "${f.start}".',
        );
      }
    }
    for (final n in nodes.values) {
      for (final o in [...n.options, ...?n.end?.then]) {
        if (!nodes.containsKey(o.next)) {
          throw FormatException(
            'Node "${n.id}" leads to the missing node "${o.next}".',
          );
        }
      }
    }

    final starts = <ChatStart>[
      for (final s in json['starts'] as List? ?? [])
        ChatStart(
          label: need(s as Map<String, dynamic>, 'label', 'A start'),
          flow: need(s, 'flow', 'A start'),
        ),
    ];
    if (starts.isEmpty) {
      throw const FormatException('The chatbot file has no starting choices.');
    }
    for (final s in starts) {
      if (!flows.containsKey(s.flow)) {
        throw FormatException(
          'A start points at the missing flow "${s.flow}".',
        );
      }
    }

    final rules = <TriageRule>[
      for (final r in json['rules'] as List? ?? [])
        _rule(r as Map<String, dynamic>, tags, flows, need),
    ];

    return ChatbotFlows(
      greeting: json['greeting'] as String? ?? 'What’s happening with the car?',
      disclaimer:
          json['disclaimer'] as String? ??
          'General guidance only. It does not replace professional help.',
      starts: starts,
      tags: tags,
      flows: flows,
      nodes: nodes,
      rules: rules,
    );
  }

  static TriageRule _rule(
    Map<String, dynamic> r,
    Map<String, String> tags,
    Map<String, ChatFlow> flows,
    String Function(Map<String, dynamic>, String, String) need,
  ) {
    final id = need(r, 'id', 'A rule');
    final requires = [
      for (final t in r['requires'] as List? ?? []) t as String,
    ];
    if (requires.isEmpty) {
      throw FormatException('Rule "$id" requires no tags.');
    }
    for (final t in requires) {
      if (!tags.containsKey(t)) {
        throw FormatException('Rule "$id" uses the unknown tag "$t".');
      }
    }
    final flow = need(r, 'flow', 'Rule "$id"');
    if (!flows.containsKey(flow)) {
      throw FormatException('Rule "$id" names the missing flow "$flow".');
    }
    return TriageRule(
      id: id,
      flow: flow,
      requires: requires,
      cause: need(r, 'cause', 'Rule "$id"'),
      problem: need(r, 'problem', 'Rule "$id"'),
    );
  }
}
