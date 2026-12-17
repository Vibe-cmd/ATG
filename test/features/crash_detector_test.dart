import 'package:atg/core/models/crash.dart';
import 'package:atg/features/crash/domain/crash_detector.dart';
import 'package:flutter_test/flutter_test.dart';

/// A manual clock: the detector never reads the real time, so these tests are
/// exact and instant.
class Clock {
  DateTime now = DateTime.utc(2026, 12, 17, 12);

  void advance(double seconds) =>
      now = now.add(Duration(milliseconds: (seconds * 1000).round()));
}

/// The numbers used in most tests: 4 g threshold, 3 s of stillness, 10 s
/// countdown, no driving gate.
const _cfg = CrashConfig(
  thresholdG: 4,
  stillnessSeconds: 3,
  countdownSeconds: 10,
  requireDriving: false,
  minSpeedKmh: 15,
);

const _rest = 1.0; // a phone lying still reads 1 g
const _moving = 1.6; // someone carrying or fumbling the phone

/// Feeds [seconds] of samples at 10 Hz.
void feed(CrashDetector d, Clock c, double g, double seconds, {double? speed}) {
  final steps = (seconds * 10).round();
  for (var i = 0; i < steps; i++) {
    c.advance(0.1);
    d.sample(g, c.now, speedKmh: speed);
  }
}

void main() {
  late Clock clock;

  setUp(() => clock = Clock());

  group('a real crash: hard impact, then stillness', () {
    test('starts idle', () {
      final d = CrashDetector(_cfg);
      expect(d.phase, CrashPhase.idle);
      expect(d.outcome, isNull);
      expect(d.peakG, 0);
    });

    test('a hard impact makes a candidate and remembers the peak', () {
      final d = CrashDetector(_cfg);
      d.sample(5.2, clock.now);
      expect(d.phase, CrashPhase.candidate);
      expect(d.peakG, 5.2);
    });

    test('quiet after the impact moves to confirming, then the countdown', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 1.0);
      expect(d.phase, CrashPhase.confirming);
      feed(d, clock, _rest, 1.0);
      expect(d.phase, CrashPhase.confirming, reason: '2 s of 3 s so far');
      feed(d, clock, _rest, 1.1);
      expect(d.phase, CrashPhase.countdown);
      expect(d.stillnessOk, isTrue);
      expect(d.peakG, 6.0);
    });

    test('an impact exactly at the threshold counts', () {
      final d = CrashDetector(_cfg);
      d.sample(4.0, clock.now);
      expect(d.phase, CrashPhase.candidate);
    });

    test('the countdown runs its length, then the SOS is sent', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 4.2);
      expect(d.phase, CrashPhase.countdown);
      expect(d.countdownLeft(clock.now), isNotNull);
      feed(d, clock, _rest, 8.0);
      expect(d.phase, CrashPhase.countdown, reason: 'about 1 s still to go');
      feed(d, clock, _rest, 1.5);
      expect(d.phase, CrashPhase.sosSent);
      expect(d.outcome, CrashOutcome.sosSent);
    });

    test('tick alone moves time forward (no sample needed)', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.5);
      expect(d.phase, CrashPhase.countdown);
      clock.advance(10.5);
      d.tick(clock.now);
      expect(d.phase, CrashPhase.sosSent);
    });

    test('the seconds left fall from the countdown length to zero', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.1);
      expect(d.phase, CrashPhase.countdown);
      expect(d.secondsLeft(clock.now), 10);
      clock.advance(4.0);
      expect(d.secondsLeft(clock.now), 6);
      clock.advance(5.5);
      expect(d.secondsLeft(clock.now), 1);
      clock.advance(1);
      d.tick(clock.now);
      expect(d.secondsLeft(clock.now), 0);
    });

    test('moving about during the countdown does not stop it', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.1);
      feed(d, clock, _moving, 3.0);
      expect(d.phase, CrashPhase.countdown);
      feed(d, clock, 5.0, 1.0);
      expect(d.phase, CrashPhase.countdown);
    });
  });

  group('cancelling', () {
    test('cancel during the countdown stops it for good', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.5);
      expect(d.phase, CrashPhase.countdown);
      d.cancel(clock.now);
      expect(d.phase, CrashPhase.cancelled);
      expect(d.outcome, CrashOutcome.cancelled);
      feed(d, clock, _rest, 30);
      expect(d.phase, CrashPhase.cancelled, reason: 'no late SOS');
      expect(d.outcome, CrashOutcome.cancelled);
    });

    test('cancel before the countdown returns to idle with no outcome', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 1.0);
      expect(d.phase, CrashPhase.confirming);
      d.cancel(clock.now);
      expect(d.phase, CrashPhase.idle);
      expect(d.outcome, isNull);
    });

    test('cancel when idle changes nothing', () {
      final d = CrashDetector(_cfg);
      d.cancel(clock.now);
      expect(d.phase, CrashPhase.idle);
    });

    test('cancel after the SOS was sent changes nothing', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.5);
      clock.advance(11);
      d.tick(clock.now);
      expect(d.phase, CrashPhase.sosSent);
      d.cancel(clock.now);
      expect(d.phase, CrashPhase.sosSent);
      expect(d.outcome, CrashOutcome.sosSent);
    });
  });

  group('things that must not trigger', () {
    test('a weak shake never leaves idle, even with stillness after it', () {
      final d = CrashDetector(_cfg);
      for (final g in [1.8, 2.5, 3.9, 3.99]) {
        d.sample(g, clock.now);
        expect(d.phase, CrashPhase.idle, reason: '$g g is below 4 g');
        feed(d, clock, _rest, 5);
        expect(d.phase, CrashPhase.idle);
      }
    });

    test('a drop without stillness times out and returns to idle', () {
      final d = CrashDetector(_cfg);
      d.sample(8.0, clock.now); // dropped on the floor, then picked up
      feed(d, clock, _moving, 2.0);
      expect(d.phase, CrashPhase.candidate);
      feed(d, clock, _moving, 12.0);
      expect(d.phase, CrashPhase.idle);
      expect(d.lastIgnored, IgnoreReason.noStillness);
      expect(d.outcome, isNull);
    });

    test('stillness that cannot finish inside the window does not count', () {
      final d = CrashDetector(_cfg);
      d.sample(8.0, clock.now);
      feed(d, clock, _moving, 12.0); // 3 s stillness + 10 s grace is over
      feed(d, clock, _rest, 5.0);
      expect(d.phase, CrashPhase.idle);
    });

    test('moving again resets the stillness timer', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 2.0);
      expect(d.phase, CrashPhase.confirming);
      feed(d, clock, _moving, 0.5); // picked up for half a second
      expect(d.phase, CrashPhase.candidate);
      feed(d, clock, _rest, 2.0);
      expect(d.phase, CrashPhase.confirming, reason: 'only 2 s of the new 3 s');
      feed(d, clock, _rest, 1.2);
      expect(d.phase, CrashPhase.countdown);
    });

    test('a second hard hit extends the wait and raises the peak', () {
      final d = CrashDetector(_cfg);
      d.sample(5.0, clock.now);
      feed(d, clock, _rest, 2.0);
      expect(d.phase, CrashPhase.confirming);
      d.sample(7.5, clock.now); // the car is hit again
      expect(d.phase, CrashPhase.candidate);
      expect(d.peakG, 7.5);
      feed(d, clock, _rest, 3.2);
      expect(d.phase, CrashPhase.countdown);
      expect(d.peakG, 7.5);
    });

    test('a weaker second hit keeps the larger peak', () {
      final d = CrashDetector(_cfg);
      d.sample(9.0, clock.now);
      d.sample(4.5, clock.now);
      expect(d.peakG, 9.0);
    });
  });

  group('the driving gate', () {
    const gated = CrashConfig(
      thresholdG: 4,
      stillnessSeconds: 3,
      countdownSeconds: 10,
      requireDriving: true,
      minSpeedKmh: 20,
    );

    test('blocks an impact at low speed', () {
      final d = CrashDetector(gated);
      d.sample(8.0, clock.now, speedKmh: 4);
      expect(d.phase, CrashPhase.idle);
      expect(d.lastIgnored, IgnoreReason.notDriving);
      feed(d, clock, _rest, 5, speed: 0);
      expect(d.phase, CrashPhase.idle);
    });

    test('blocks an impact when the speed is unknown', () {
      final d = CrashDetector(gated);
      d.sample(8.0, clock.now);
      expect(d.phase, CrashPhase.idle);
      expect(d.lastIgnored, IgnoreReason.notDriving);
    });

    test('lets an impact through at or above the minimum speed', () {
      final d = CrashDetector(gated);
      d.sample(8.0, clock.now, speedKmh: 20);
      expect(d.phase, CrashPhase.candidate);
      expect(d.lastIgnored, isNull);
    });

    test('a full crash at speed reaches the countdown', () {
      final d = CrashDetector(gated);
      d.sample(8.0, clock.now, speedKmh: 55);
      feed(d, clock, _rest, 3.5, speed: 0); // the car has stopped
      expect(d.phase, CrashPhase.countdown);
    });

    test('is ignored when the setting is off', () {
      final d = CrashDetector(_cfg);
      d.sample(8.0, clock.now, speedKmh: 0);
      expect(d.phase, CrashPhase.candidate);
    });
  });

  group('test mode sends nothing', () {
    test('the run ends with the test outcome, not sos_sent', () {
      final d = CrashDetector(_cfg, dryRun: true);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.5);
      expect(d.phase, CrashPhase.countdown);
      clock.advance(10.5);
      d.tick(clock.now);
      expect(d.phase, CrashPhase.sosSent);
      expect(d.outcome, CrashOutcome.test);
    });

    test('a cancelled test run is still a cancelled run', () {
      final d = CrashDetector(_cfg, dryRun: true);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.5);
      d.cancel(clock.now);
      expect(d.outcome, CrashOutcome.cancelled);
    });
  });

  group('reset', () {
    test('ignores samples after the end until reset', () {
      final d = CrashDetector(_cfg);
      d.sample(6.0, clock.now);
      feed(d, clock, _rest, 3.5);
      d.cancel(clock.now);
      d.sample(9.0, clock.now);
      expect(d.phase, CrashPhase.cancelled);
      d.reset();
      expect(d.phase, CrashPhase.idle);
      expect(d.outcome, isNull);
      expect(d.peakG, 0);
      expect(d.stillnessOk, isFalse);
      d.sample(9.0, clock.now);
      expect(d.phase, CrashPhase.candidate);
    });

    test('a finished run can be repeated: the same input, the same result', () {
      final d = CrashDetector(_cfg);
      for (var run = 0; run < 3; run++) {
        d.sample(6.5, clock.now);
        feed(d, clock, _rest, 3.5);
        expect(d.phase, CrashPhase.countdown, reason: 'run $run');
        clock.advance(10.5);
        d.tick(clock.now);
        expect(d.outcome, CrashOutcome.sosSent, reason: 'run $run');
        d.reset();
      }
    });

    test('a stricter threshold ignores what a looser one catches', () {
      final loose = CrashDetector(_cfg);
      final strict = CrashDetector(_cfg.copyWith(thresholdG: 6));
      loose.sample(5.0, clock.now);
      strict.sample(5.0, clock.now);
      expect(loose.phase, CrashPhase.candidate);
      expect(strict.phase, CrashPhase.idle);
    });
  });

  group('config', () {
    test('quiet means within 0.15 g of 1 g', () {
      expect(CrashConfig.isQuiet(1.0), isTrue);
      expect(CrashConfig.isQuiet(1.14), isTrue);
      expect(CrashConfig.isQuiet(0.86), isTrue);
      expect(CrashConfig.isQuiet(1.2), isFalse);
      expect(CrashConfig.isQuiet(0.8), isFalse);
    });

    test('is built from the saved settings', () {
      final c = CrashConfig.fromSettings(
        CrashSettings.defaults.copyWith(
          thresholdG: 3.5,
          stillnessSeconds: 5,
          countdownSeconds: 25,
          requireDriving: false,
          minSpeedKmh: 30,
        ),
      );
      expect(c.thresholdG, 3.5);
      expect(c.stillnessSeconds, 5);
      expect(c.countdownSeconds, 25);
      expect(c.requireDriving, isFalse);
      expect(c.minSpeedKmh, 30);
    });
  });
}
