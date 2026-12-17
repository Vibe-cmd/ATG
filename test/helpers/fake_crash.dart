import 'package:atg/core/models/crash.dart';
import 'package:atg/core/services/crash_repository.dart';
import 'package:atg/core/utils/result.dart';

/// One row of the crash log, as the fake saw it.
class LoggedCrash {
  const LoggedCrash({
    required this.peakG,
    required this.stillnessOk,
    required this.outcome,
    this.requestId,
  });

  final double peakG;
  final bool stillnessOk;
  final CrashOutcome outcome;
  final String? requestId;
}

/// `crash_settings` and `crash_events` in memory, with the same range checks
/// the database makes.
class FakeCrashRepository implements CrashRepository {
  FakeCrashRepository({CrashSettings? saved}) : stored = saved;

  /// What the database holds; null until the first save.
  CrashSettings? stored;
  final events = <LoggedCrash>[];
  int saves = 0;

  Failure? fetchFailure;
  Failure? saveFailure;
  Failure? logFailure;

  @override
  Future<Result<CrashSettings>> fetchSettings() async {
    final f = fetchFailure;
    if (f != null) return Err(f);
    return Ok(stored ?? CrashSettings.defaults);
  }

  @override
  Future<Result<void>> saveSettings(CrashSettings settings) async {
    final f = saveFailure;
    if (f != null) return Err(f);
    final problems = settings.problems;
    if (problems.isNotEmpty) {
      return Err(Failure(FailureKind.invalid, problems.first));
    }
    stored = settings;
    saves++;
    return const Ok(null);
  }

  @override
  Future<Result<void>> logEvent({
    required double peakG,
    required bool stillnessOk,
    required CrashOutcome outcome,
    String? requestId,
  }) async {
    final f = logFailure;
    if (f != null) return Err(f);
    events.add(
      LoggedCrash(
        peakG: peakG,
        stillnessOk: stillnessOk,
        outcome: outcome,
        requestId: requestId,
      ),
    );
    return const Ok(null);
  }
}
