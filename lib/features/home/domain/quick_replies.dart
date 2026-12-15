/// The one-tap replies on the Home chatbot bubble (mockup A). They are static
/// in Phase 2; Phase 5 loads the flows from `assets/chatbot/flows.json` and
/// each reply opens its flow.
class QuickReply {
  const QuickReply(this.id, this.label);

  final String id;
  final String label;
}

const homeQuickReplies = <QuickReply>[
  QuickReply('wont_start', 'Won’t start'),
  QuickReply('flat_tyre', 'Flat tyre'),
  QuickReply('out_of_fuel', 'Out of fuel'),
  QuickReply('accident', 'Accident'),
  QuickReply('warning_light', 'Warning light'),
];

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}
