const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `15 Dec 2026`, for dates shown to people.
String formatShortDate(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${d.year}';
