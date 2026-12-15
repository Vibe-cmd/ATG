/// Time left before the search widens, given how long this level has been
/// searching. Never negative. The screen counts one-second ticks instead of
/// reading the wall clock, so the countdown is the same on a phone, in a test
/// and when the system clock jumps.
Duration escalationRemaining({
  required Duration elapsed,
  required Duration interval,
}) {
  final left = interval - elapsed;
  return left.isNegative ? Duration.zero : left;
}

/// What the client is told at each search level (DESIGN.md section 6).
/// Level 0 searches the first radius, level 1 the wider one, and level 2 means
/// nobody answered: the client is offered a tow or the highway helpline while
/// the request stays open.
String searchHeadline(int level) => switch (level) {
  0 => 'Looking for a mechanic',
  1 => 'Searching wider',
  _ => 'No one has answered yet',
};

/// "1:30" for a countdown.
String formatCountdown(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
