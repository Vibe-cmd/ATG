import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/log.dart';
import '../utils/result.dart';

const _offline = Failure(
  FailureKind.network,
  'We could not reach the server. Check your internet connection and try again.',
);

/// Turns anything a Supabase call can throw into a calm [Failure].
///
/// Our own database functions raise short, plain-language messages (for
/// example "give a reason"), so those are shown as written. Anything else,
/// such as a row level security violation, gets a generic sentence and the
/// raw text goes to the debug log only.
Failure failureFrom(
  Object error, {
  String tag = 'repo',
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (error is PostgrestException) {
    log(tag, 'postgrest ${error.code}');
    final message = error.message;
    switch (error.code) {
      case '42501':
        final raw =
            message.contains('row-level security') ||
            message.contains('permission denied');
        return Failure(
          FailureKind.permission,
          raw ? 'You do not have permission to do that.' : message,
        );
      case '28000':
      case 'PGRST301':
        return const Failure(
          FailureKind.permission,
          'Your session has ended. Please log in again.',
        );
      case '23505':
        return const Failure(
          FailureKind.conflict,
          'That already exists in your account.',
        );
      case '22023':
      case '55000':
        return Failure(FailureKind.invalid, message);
      case '23514':
        return const Failure(
          FailureKind.invalid,
          'Some of that information is not allowed. Please check it.',
        );
      case 'P0002':
        return const Failure(FailureKind.notFound, 'We could not find that.');
      default:
        return Failure(FailureKind.unknown, fallback);
    }
  }
  if (error is StorageException) {
    log(tag, 'storage ${error.statusCode}');
    final tooBig = error.statusCode == '413';
    return Failure(
      FailureKind.unknown,
      tooBig
          ? 'That file is too large. Please use one under 5 MB.'
          : 'We could not upload the file. Please try again.',
    );
  }
  log(tag, 'unexpected ${error.runtimeType}');
  return _offline;
}
