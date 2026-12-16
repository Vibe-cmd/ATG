import 'dart:io';

import 'package:atg/core/models/request_models.dart';
import 'package:atg/features/chatbot/domain/chatbot_engine.dart';
import 'package:atg/features/chatbot/domain/chatbot_flows.dart';
import 'package:flutter_test/flutter_test.dart';

ChatbotFlows loadFlows() =>
    ChatbotFlows.parse(File('assets/chatbot/flows.json').readAsStringSync());

/// Taps the choices with these labels, in order, from the greeting.
ChatState walk(ChatbotEngine engine, List<String> labels, {String? flow}) {
  var s = engine.begin(flowId: flow);
  for (final label in labels) {
    final i = engine.choicesAt(s).indexWhere((c) => c.label == label);
    expect(i, isNonNegative, reason: 'no "$label" at ${s.nodeId}');
    s = engine.choose(s, i);
  }
  return s;
}

class ChatPath {
  ChatPath(this.labels, this.state);

  final List<String> labels;
  final ChatState state;
}

/// Every path from the greeting to an end. Fails on a cycle.
List<ChatPath> allPaths(ChatbotEngine engine, Set<ChatEndType> endsSeen) {
  final out = <ChatPath>[];
  void visit(ChatState s, List<String> labels, int depth) {
    if (depth >= 20) throw StateError('a loop in the flows: $labels');
    final end = engine.endOf(s);
    if (end != null) endsSeen.add(end.type);
    final choices = engine.choicesAt(s);
    if (choices.isEmpty) {
      out.add(ChatPath(labels, s));
      return;
    }
    for (var i = 0; i < choices.length; i++) {
      visit(engine.choose(s, i), [...labels, choices[i].label], depth + 1);
    }
  }

  visit(engine.begin(), const [], 0);
  return out;
}

String minimal({String? node, String? extraTags}) =>
    '''
{
  "tags": {"a": "A tag"},
  "starts": [{"label": "Go", "flow": "f"}],
  "flows": {"f": {"problem": "other", "start": "n1", "nodes": {
    ${node ?? '"n1": {"text": "Q", "options": [{"label": "x", "next": "n2"}]}, "n2": {"end": {"type": "create_request"}}'}
  }}},
  "rules": []
}
''';

void main() {
  final flows = loadFlows();
  final engine = ChatbotEngine(flows);

  group('parsing flows.json', () {
    test('the shipped file is valid and has the five flows', () {
      expect(
        flows.flows.keys,
        unorderedEquals([
          'wont_start',
          'flat_tyre',
          'out_of_fuel',
          'accident',
          'warning_light',
        ]),
      );
      expect(flows.starts.map((s) => s.label), [
        'Won’t start',
        'Flat tyre',
        'Out of fuel',
        'Accident',
        'Warning light',
      ]);
      expect(flows.disclaimer, contains('does not replace professional help'));
    });

    test(
      'every rule names a problem_t value and every flow a real problem',
      () {
        for (final r in flows.rules) {
          expect(Problem.tryParse(r.problem), isNotNull, reason: r.id);
        }
        for (final f in flows.flows.values) {
          expect(Problem.tryParse(f.problem), isNotNull, reason: f.id);
        }
      },
    );

    test('a small valid file parses', () {
      final f = ChatbotFlows.parse(minimal());
      expect(f.nodes.keys, ['n1', 'n2']);
    });

    test('bad files are refused with a message naming the problem', () {
      void bad(String source, Matcher message) => expect(
        () => ChatbotFlows.parse(source),
        throwsA(
          isA<FormatException>().having((e) => e.message, 'message', message),
        ),
      );

      bad('not json', contains('not valid JSON'));
      bad('[]', contains('must be a JSON object'));
      bad('{"flows": {}}', contains('no flows'));
      bad(
        minimal(
          node: '"n1": {"text": "Q", "options": [{"label": "x", "next": "gone"}]}',
        ),
        contains('missing node "gone"'),
      );
      bad(
        minimal(
          node:
              '"n1": {"options": [{"label": "x", "next": "n1", "tag": "zz"}]}',
        ),
        contains('unknown tag "zz"'),
      );
      bad(
        minimal(node: '"n1": {"end": {"type": "teleport"}}'),
        contains('unknown end type "teleport"'),
      );
      bad(
        minimal(node: '"n1": {"text": "nothing to do"}'),
        contains('neither asks anything nor ends'),
      );
      bad(
        minimal(
          node: '"n1": {"options": [{"label": "x", "next": "n1"}], "end": {"type": "create_request"}}',
        ),
        contains('both asks something and ends'),
      );
    });
  });

  group('the conversation', () {
    test('starts with the greeting and offers the five starts', () {
      final s = engine.begin();
      expect(s.entries.single.text, flows.greeting);
      expect(engine.choicesAt(s).length, 5);
      expect(engine.endOf(s), isNull);
    });

    test('a start tapped on Home goes straight into its flow', () {
      final s = engine.begin(flowId: 'wont_start');
      expect(s.entries.map((e) => e.text), [
        flows.greeting,
        'Won’t start',
        'What happens when you turn the key or press Start?',
      ]);
      expect(s.entries[1].fromUser, isTrue);
      expect(s.nodeId, 'ws_1');
    });

    test('an unknown flow id falls back to the greeting', () {
      final s = engine.begin(flowId: 'nope');
      expect(s.nodeId, isNull);
      expect(s.entries, hasLength(1));
    });

    test('a tap that does not exist is refused', () {
      expect(() => engine.choose(engine.begin(), 9), throwsRangeError);
    });

    test('the state is immutable: choosing does not change the old state', () {
      final before = engine.begin(flowId: 'flat_tyre');
      final length = before.entries.length;
      engine.choose(before, 0);
      expect(before.entries.length, length);
    });
  });

  group('the paths the plan names', () {
    test('Won’t start, then Clicks, no crank: Likely dead battery', () {
      final s = walk(engine, ['Won’t start', 'Clicks, no crank']);
      expect(engine.endOf(s)?.type, ChatEndType.createRequest);
      final note = engine.triageFor(s)!;
      expect(note.likelyCause, 'Likely dead battery');
      expect(note.problem, 'dead_battery');
      expect(note.symptoms, ['Clicks, engine will not turn']);
      expect(note.toJson(), {
        'problem': 'dead_battery',
        'likely_cause': 'Likely dead battery',
        'symptoms': ['Clicks, engine will not turn'],
        'flow': 'wont_start',
        'source': 'chatbot',
      });
    });

    test('the same path started from the Home bubble gives the same note', () {
      final a = walk(engine, ['Won’t start', 'Clicks, no crank']);
      final b = walk(engine, ['Clicks, no crank'], flow: 'wont_start');
      expect(engine.triageFor(b)!.toJson(), engine.triageFor(a)!.toJson());
    });

    test('Nothing at all with dim lights is also a dead battery', () {
      final s = walk(engine, [
        'Won’t start',
        'Nothing at all',
        'Dim or flickering',
      ]);
      expect(engine.triageFor(s)!.likelyCause, 'Likely dead battery');
    });

    test('Nothing at all and bright lights is a starter or ignition fault', () {
      final s = walk(engine, [
        'Won’t start',
        'Nothing at all',
        'Bright and normal',
      ]);
      expect(engine.triageFor(s)!.problem, 'engine_trouble');
    });

    test('a car that turns over with an empty tank is out of fuel', () {
      final s = walk(engine, [
        'Won’t start',
        'Turns over, won’t catch',
        'Empty or very low',
      ]);
      expect(engine.triageFor(s)!.problem, 'out_of_fuel');
    });

    test('smoke goes to the emergency screen, with no request', () {
      final s = walk(engine, [
        'Won’t start',
        'Smoke or burning smell',
        'Open emergency numbers',
      ]);
      expect(engine.endOf(s)?.type, ChatEndType.openEmergency);
      expect(engine.triageFor(s), isNull);
    });

    test('Out of fuel, Petrol opens fuel delivery with petrol chosen', () {
      final s = walk(engine, ['Out of fuel', 'Petrol']);
      final end = engine.endOf(s)!;
      expect(end.type, ChatEndType.openFuelDelivery);
      expect(end.fuel, 'petrol');
    });

    test('Out of fuel, Diesel opens fuel delivery with diesel chosen', () {
      final end = engine.endOf(walk(engine, ['Out of fuel', 'Diesel']))!;
      expect(end.fuel, 'diesel');
    });

    test('CNG offers the pumps map or a mechanic', () {
      final s = walk(engine, ['Out of fuel', 'CNG']);
      expect(engine.endOf(s)!.type, ChatEndType.showSteps);
      expect(engine.choicesAt(s).map((c) => c.label), [
        'Show CNG pumps',
        'Find me a mechanic',
      ]);
      final pumps = engine.choose(s, 0);
      expect(engine.endOf(pumps)!.type, ChatEndType.openFuelStations);
      expect(engine.endOf(pumps)!.fuel, 'cng');
    });

    test('an electric car becomes a towing request', () {
      final s = walk(engine, ['Out of fuel', 'Electric']);
      expect(engine.triageFor(s)!.problem, 'towing');
    });

    test('an injury goes to the emergency screen', () {
      final s = walk(engine, ['Accident', 'Yes, or I’m not sure']);
      expect(engine.endOf(s)!.type, ChatEndType.openEmergency);
    });

    test('an accident that cannot be driven is a tow request', () {
      final s = walk(engine, ['Accident', 'No, everyone is okay', 'No']);
      final note = engine.triageFor(s)!;
      expect(note.problem, 'accident');
      expect(note.likelyCause, contains('Tow likely'));
    });

    test('the tyre pressure light continues into the flat tyre questions', () {
      final s = walk(engine, [
        'Warning light',
        'Tyre pressure',
        'Yes, I’m safe',
        'Flat, but looks whole',
        'No, or not sure',
      ]);
      final note = engine.triageFor(s)!;
      expect(note.likelyCause, 'Puncture, no spare');
      expect(note.problem, 'flat_tyre');
      expect(note.symptoms, contains('Tyre pressure light on'));
    });

    test('a path with no rule keeps the flow problem and no likely cause', () {
      final s = walk(engine, [
        'Accident',
        'No, everyone is okay',
        'Yes, it seems fine',
        'I still want a mechanic',
      ]);
      final note = engine.triageFor(s)!;
      expect(note.likelyCause, isNull);
      expect(note.problem, 'accident');
      expect(note.toJson().containsKey('likely_cause'), isFalse);
    });

    test('unsafe on the road: safety steps first, then a request', () {
      final s = walk(engine, ['Flat tyre', 'No, I’m on the road']);
      expect(engine.endOf(s)!.type, ChatEndType.showSteps);
      expect(s.entries.last.steps.first, contains('hazard'));
      final next = walk(engine, [
        'Flat tyre',
        'No, I’m on the road',
        'Find me a mechanic',
        'Flat, but looks whole',
        'Yes, both',
      ]);
      // A spare means steps, not a request, even after the unsafe stop.
      expect(engine.endOf(next)!.type, ChatEndType.showSteps);
    });
  });

  group('every path', () {
    final endsSeen = <ChatEndType>{};
    final paths = allPaths(engine, endsSeen);

    test('there are paths, none loops, and each ends in a real end', () {
      expect(paths, isNotEmpty);
      for (final p in paths) {
        expect(engine.endOf(p.state), isNotNull, reason: '${p.labels}');
      }
    });

    test('every create-request path gives a valid triage note', () {
      var count = 0;
      for (final p in paths) {
        final end = engine.endOf(p.state)!;
        if (end.type != ChatEndType.createRequest) {
          expect(engine.triageFor(p.state), isNull, reason: '${p.labels}');
          continue;
        }
        count++;
        final note = engine.triageFor(p.state)!;
        expect(
          Problem.tryParse(note.problem),
          isNotNull,
          reason: '${p.labels}',
        );
        expect(note.symptoms, isNotEmpty, reason: '${p.labels}');
        expect(note.flow, isNotEmpty);
      }
      expect(count, greaterThan(15));
    });

    test('every end type is reached, and every flow has a path', () {
      // Steps always offer a way on, so no path stops at them: look at every
      // state passed through, not only the last.
      expect(endsSeen, ChatEndType.values.toSet());
      final seen = {for (final p in paths) ...p.state.flowsVisited};
      expect(seen, flows.flows.keys.toSet());
    });

    test('every rule fires on at least one path (none is shadowed)', () {
      final fired = {for (final p in paths) engine.ruleFor(p.state)?.id}
        ..remove(null);
      final all = flows.rules.map((r) => r.id).toSet();
      expect(all.difference(fired), isEmpty, reason: 'rules that never fire');
    });

    test('every node is reachable from a start', () {
      final seen = <String>{};
      void walkNode(String id) {
        if (!seen.add(id)) return;
        final n = flows.nodes[id]!;
        for (final o in [...n.options, ...?n.end?.then]) {
          walkNode(o.next);
        }
      }

      for (final f in flows.flows.values) {
        walkNode(f.start);
      }
      expect(flows.nodes.keys.toSet().difference(seen), isEmpty);
    });

    test('every tag defined is used by an option', () {
      final used = {
        for (final n in flows.nodes.values)
          for (final o in [...n.options, ...?n.end?.then]) o.tag,
      };
      expect(flows.tags.keys.toSet().difference(used), isEmpty);
    });
  });
}
