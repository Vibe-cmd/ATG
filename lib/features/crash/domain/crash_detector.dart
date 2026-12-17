import '../../../core/models/crash.dart';

/// The detector's states (DESIGN.md section 6).
///
/// `idle` -> `candidate` (a hit at or above the threshold) -> `confirming`
/// (the phone has gone quiet) -> `countdown` (quiet for the stillness time) ->
/// `sosSent` or `cancelled`.
enum CrashPhase { idle, candidate, confirming, countdown, sosSent, cancelled }

/// Why the last hit was ignored, so test mode can say so.
enum IgnoreReason {
  /// The phone was not moving like a car (the driving gate).
  notDriving,

  /// The phone kept moving after the hit (dropped and picked up, for example).
  noStillness,
}

/// The numbers the detector runs on.
class CrashConfig {
  const CrashConfig({
    required this.thresholdG,
    required this.stillnessSeconds,
    required this.countdownSeconds,
    required this.requireDriving,
    required this.minSpeedKmh,
  });

  factory CrashConfig.fromSettings(CrashSettings s) => CrashConfig(
    thresholdG: s.thresholdG,
    stillnessSeconds: s.stillnessSeconds,
    countdownSeconds: s.countdownSeconds,
    requireDriving: s.requireDriving,
    minSpeedKmh: s.minSpeedKmh.toDouble(),
  );

  /// A hit at or above this many g is an impact.
  final double thresholdG;

  /// The phone must lie still this long after the impact.
  final int stillnessSeconds;

  /// The driver's time to cancel.
  final int countdownSeconds;

  /// Ignore impacts unless the speed is at least [minSpeedKmh].
  final bool requireDriving;
  final double minSpeedKmh;

  /// A phone lying still reads 1 g. Within this band of 1 g counts as quiet.
  static const quietBandG = 0.15;

  /// After the last hit the phone has this many seconds, on top of the
  /// stillness time, to finish lying still. Otherwise it was a drop.
  static const graceSeconds = 10;

  static bool isQuiet(double g) => (g - 1.0).abs() <= quietBandG;

  Duration get window => Duration(seconds: stillnessSeconds + graceSeconds);

  CrashConfig copyWith({
    double? thresholdG,
    int? stillnessSeconds,
    int? countdownSeconds,
    bool? requireDriving,
    double? minSpeedKmh,
  }) => CrashConfig(
    thresholdG: thresholdG ?? this.thresholdG,
    stillnessSeconds: stillnessSeconds ?? this.stillnessSeconds,
    countdownSeconds: countdownSeconds ?? this.countdownSeconds,
    requireDriving: requireDriving ?? this.requireDriving,
    minSpeedKmh: minSpeedKmh ?? this.minSpeedKmh,
  );
}

/// The crash state machine. Pure: it never reads the clock, the sensor or the
/// network. Every call is given the time, so it is exact in tests and the same
/// code runs on the phone.
///
/// A foreground heuristic for a prototype. It cannot know a crash happened; it
/// only sees "a hard hit, then the phone lay still, while moving like a car".
class CrashDetector {
  CrashDetector(this.config, {this.dryRun = false});

  final CrashConfig config;

  /// Test mode: the run goes through every state but ends as
  /// [CrashOutcome.test], so the caller sends nothing.
  final bool dryRun;

  CrashPhase _phase = CrashPhase.idle;
  double _peakG = 0;
  DateTime? _lastHitAt;
  DateTime? _quietSince;
  DateTime? _countdownStart;
  bool _stillnessOk = false;
  CrashOutcome? _outcome;
  IgnoreReason? _lastIgnored;

  CrashPhase get phase => _phase;

  /// The largest acceleration seen in this run, in g.
  double get peakG => _peakG;

  /// True once the phone lay still for the whole stillness time.
  bool get stillnessOk => _stillnessOk;

  /// Set when the run ends ([CrashPhase.sosSent] or [CrashPhase.cancelled]).
  CrashOutcome? get outcome => _outcome;

  /// Why the most recent hit was ignored, or null.
  IgnoreReason? get lastIgnored => _lastIgnored;

  bool get finished =>
      _phase == CrashPhase.sosSent || _phase == CrashPhase.cancelled;

  /// One accelerometer reading: the magnitude in g (about 1 at rest) at [now],
  /// and the current speed when it is known.
  void sample(double g, DateTime now, {double? speedKmh}) {
    if (finished) return;
    switch (_phase) {
      case CrashPhase.idle:
        if (g >= config.thresholdG) _onHitWhileIdle(g, now, speedKmh);
      case CrashPhase.candidate:
      case CrashPhase.confirming:
        _expireIfLate(now);
        if (_phase == CrashPhase.idle) {
          // The window closed with this sample: it may be a new hit.
          if (g >= config.thresholdG) _onHitWhileIdle(g, now, speedKmh);
          return;
        }
        if (g >= config.thresholdG) {
          // The car was hit again: wait for stillness from this moment.
          if (g > _peakG) _peakG = g;
          _lastHitAt = now;
          _quietSince = null;
          _phase = CrashPhase.candidate;
        } else if (CrashConfig.isQuiet(g)) {
          _quietSince ??= now;
          _phase = CrashPhase.confirming;
          _advance(now);
        } else {
          // Moving about: the stillness count starts again.
          _quietSince = null;
          _phase = CrashPhase.candidate;
        }
      case CrashPhase.countdown:
        _advance(now);
      case CrashPhase.sosSent:
      case CrashPhase.cancelled:
        break;
    }
  }

  /// Moves time forward with no reading (a periodic timer calls this).
  void tick(DateTime now) {
    if (finished) return;
    _expireIfLate(now);
    _advance(now);
  }

  /// The driver pressed cancel. During the countdown the run ends as
  /// cancelled; before it, the run simply stops and the detector rearms.
  void cancel(DateTime now) {
    switch (_phase) {
      case CrashPhase.countdown:
        _phase = CrashPhase.cancelled;
        _outcome = CrashOutcome.cancelled;
      case CrashPhase.candidate:
      case CrashPhase.confirming:
        reset();
      case CrashPhase.idle:
      case CrashPhase.sosSent:
      case CrashPhase.cancelled:
        break;
    }
  }

  /// Back to idle, ready for the next run.
  void reset() {
    _phase = CrashPhase.idle;
    _peakG = 0;
    _lastHitAt = null;
    _quietSince = null;
    _countdownStart = null;
    _stillnessOk = false;
    _outcome = null;
  }

  /// Whole seconds left before the SOS goes out. Zero outside the countdown.
  int secondsLeft(DateTime now) {
    final left = countdownLeft(now);
    if (left == null) return 0;
    return (left.inMilliseconds / 1000).ceil();
  }

  /// Time left in the countdown, or null when it is not running.
  Duration? countdownLeft(DateTime now) {
    final start = _countdownStart;
    if (_phase != CrashPhase.countdown || start == null) return null;
    final left =
        Duration(seconds: config.countdownSeconds) - now.difference(start);
    return left.isNegative ? Duration.zero : left;
  }

  void _onHitWhileIdle(double g, DateTime now, double? speedKmh) {
    if (config.requireDriving &&
        (speedKmh == null || speedKmh < config.minSpeedKmh)) {
      _lastIgnored = IgnoreReason.notDriving;
      return;
    }
    _lastIgnored = null;
    _peakG = g;
    _lastHitAt = now;
    _quietSince = null;
    _phase = CrashPhase.candidate;
  }

  /// A hit with no stillness inside the window was a drop, not a crash.
  void _expireIfLate(DateTime now) {
    if (_phase != CrashPhase.candidate && _phase != CrashPhase.confirming) {
      return;
    }
    final hit = _lastHitAt;
    if (hit == null) return;
    if (now.difference(hit) > config.window && !_stillLongEnough(now)) {
      _lastIgnored = IgnoreReason.noStillness;
      reset();
    }
  }

  bool _stillLongEnough(DateTime now) {
    final quiet = _quietSince;
    return quiet != null &&
        now.difference(quiet) >= Duration(seconds: config.stillnessSeconds);
  }

  void _advance(DateTime now) {
    if (_phase == CrashPhase.confirming && _stillLongEnough(now)) {
      _stillnessOk = true;
      _countdownStart = now;
      _phase = CrashPhase.countdown;
    }
    if (_phase == CrashPhase.countdown) {
      final start = _countdownStart;
      if (start != null &&
          now.difference(start) >= Duration(seconds: config.countdownSeconds)) {
        _phase = CrashPhase.sosSent;
        _outcome = dryRun ? CrashOutcome.test : CrashOutcome.sosSent;
      }
    }
  }
}
