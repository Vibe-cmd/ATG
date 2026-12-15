import 'package:flutter/foundation.dart';

/// The one logging helper. Writes to the console in debug builds only, and
/// never takes secrets: pass a short tag and a message, not tokens or keys.
void log(String tag, String message) {
  if (kDebugMode) debugPrint('[$tag] $message');
}
