/// A one-tap reply on the Home chatbot bubble (mockup A). Its [id] is the id of
/// the flow it opens. Home shows the starts read from
/// `assets/chatbot/flows.json`; the list below is only the built-in set used
/// until that file has loaded (or if it cannot).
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
