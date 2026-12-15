/// The digital glovebox: how close a document date is, in plain words.
enum ExpiryLevel {
  /// No date entered yet.
  unknown,

  /// More than [soonDays] away.
  ok,

  /// Within [soonDays] (including today).
  soon,

  /// Already past.
  expired,
}

/// What kind of date it is, which changes the wording: insurance and PUC
/// expire, a service falls due.
enum ExpiryKind { expiry, due }

const soonDays = 30;

class ExpiryInfo {
  const ExpiryInfo({
    required this.level,
    required this.days,
    required this.label,
  });

  final ExpiryLevel level;

  /// Whole days from today to the date (negative when past); null when unset.
  final int? days;

  /// "Expires in 12 days", "Expired 3 days ago", "Not set".
  final String label;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole calendar days from [now] to [date]. Uses calendar dates, so the time
/// of day and daylight saving never shift the answer.
int daysUntil(DateTime date, DateTime now) {
  final a = _dateOnly(now);
  final b = _dateOnly(date);
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String _plural(int n, String unit) => n == 1 ? '1 $unit' : '$n ${unit}s';

ExpiryInfo expiryOf(
  DateTime? date,
  DateTime now, {
  ExpiryKind kind = ExpiryKind.expiry,
}) {
  if (date == null) {
    return const ExpiryInfo(
      level: ExpiryLevel.unknown,
      days: null,
      label: 'Not set',
    );
  }
  final days = daysUntil(date, now);
  final isExpiry = kind == ExpiryKind.expiry;
  if (days < 0) {
    final late = _plural(-days, 'day');
    return ExpiryInfo(
      level: ExpiryLevel.expired,
      days: days,
      label: isExpiry ? 'Expired $late ago' : 'Overdue by $late',
    );
  }
  if (days == 0) {
    return ExpiryInfo(
      level: ExpiryLevel.soon,
      days: 0,
      label: isExpiry ? 'Expires today' : 'Due today',
    );
  }
  return ExpiryInfo(
    level: days <= soonDays ? ExpiryLevel.soon : ExpiryLevel.ok,
    days: days,
    label: isExpiry
        ? 'Expires in ${_plural(days, 'day')}'
        : 'Due in ${_plural(days, 'day')}',
  );
}
