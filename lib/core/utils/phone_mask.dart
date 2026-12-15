/// Hides the middle of a phone number for display, as in mockup B
/// ("+91 98•••• 4521"): the country code, two digits and the last four stay.
/// The Call pill still dials the full number through `DialerService`.
String maskPhone(String? phone) {
  final raw = (phone ?? '').replaceAll(RegExp(r'\s+'), '');
  if (raw.length < 8) return '••••';
  final tail = raw.substring(raw.length - 4);
  if (raw.startsWith('+91') && raw.length >= 12) {
    return '+91 ${raw.substring(3, 5)}•••• $tail';
  }
  return '${raw.substring(0, 2)}•••• $tail';
}
