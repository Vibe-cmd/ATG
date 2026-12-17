import 'package:atg/core/models/crash.dart';
import 'package:atg/core/utils/speed_tracker.dart';
import 'package:atg/features/crash/domain/crash_detector.dart';
import 'package:atg/features/crash/domain/gforce_buffer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('presets', () {
    test('each preset sets its own numbers and keeps the switches', () {
      final base = CrashSettings.defaults.copyWith(
        enabled: true,
        alertContact: false,
        autoOpenSos: false,
      );
      final low = base.withPreset(CrashPreset.low);
      expect(low.preset, CrashPreset.low);
      expect(low.thresholdG, 6.0);
      expect(low.requireDriving, isTrue);
      expect(low.enabled, isTrue, reason: 'the switches are kept');
      expect(low.alertContact, isFalse);
      expect(low.autoOpenSos, isFalse);

      expect(base.withPreset(CrashPreset.medium).thresholdG, 4.0);
      expect(base.withPreset(CrashPreset.high).thresholdG, 3.0);
    });

    test('sensitivity rises from low to high', () {
      final g = [
        CrashPreset.low,
        CrashPreset.medium,
        CrashPreset.high,
      ].map((p) => CrashSettings.defaults.withPreset(p).thresholdG);
      expect(g.toList(), [6.0, 4.0, 3.0]);
    });

    test('demo is easy to trigger on a desk and has no driving gate', () {
      final demo = CrashSettings.defaults.withPreset(CrashPreset.demo);
      expect(demo.thresholdG, lessThanOrEqualTo(2.5), reason: 'a firm shake');
      expect(demo.requireDriving, isFalse);
      expect(demo.stillnessSeconds, lessThanOrEqualTo(3));
    });

    test('custom keeps whatever numbers are there', () {
      final tuned = CrashSettings.defaults.copyWith(thresholdG: 3.3);
      final custom = tuned.withPreset(CrashPreset.custom);
      expect(custom.preset, CrashPreset.custom);
      expect(custom.thresholdG, 3.3);
    });

    test('every preset is inside the ranges the server enforces', () {
      for (final p in CrashPreset.values) {
        expect(
          CrashSettings.defaults.withPreset(p).problems,
          isEmpty,
          reason: '${p.name} must be valid',
        );
      }
    });

    test('problems names each number that is out of range', () {
      final bad = CrashSettings.defaults.copyWith(
        thresholdG: 0.5,
        stillnessSeconds: 0,
        countdownSeconds: 3,
        minSpeedKmh: 200,
      );
      expect(bad.problems, hasLength(4));
      expect(CrashSettings.defaults.problems, isEmpty);
    });

    test('matchesPreset tells a preset from edited numbers', () {
      final s = CrashSettings.defaults.withPreset(CrashPreset.high);
      expect(s.matchesPreset(CrashPreset.high), isTrue);
      expect(s.matchesPreset(CrashPreset.low), isFalse);
      expect(
        s.copyWith(thresholdG: 3.2).matchesPreset(CrashPreset.high),
        isFalse,
      );
    });

    test('a high preset catches an impact that a low one ignores', () {
      final hit = 4.5;
      final high = CrashConfig.fromSettings(
        CrashSettings.defaults.withPreset(CrashPreset.high),
      );
      final low = CrashConfig.fromSettings(
        CrashSettings.defaults.withPreset(CrashPreset.low),
      );
      expect(hit >= high.thresholdG, isTrue);
      expect(hit >= low.thresholdG, isFalse);
    });

    test('settings survive a round trip through the database shape', () {
      final s = CrashSettings.defaults
          .withPreset(CrashPreset.demo)
          .copyWith(enabled: true, alertContact: false);
      final json = <String, dynamic>{
        'enabled': s.enabled,
        'preset': s.preset.db,
        'threshold_g': s.thresholdG,
        'stillness_seconds': s.stillnessSeconds,
        'countdown_seconds': s.countdownSeconds,
        'require_driving': s.requireDriving,
        'min_speed_kmh': s.minSpeedKmh,
        'alert_contact': s.alertContact,
        'auto_open_sos': s.autoOpenSos,
      };
      expect(CrashSettings.fromJson(json), s);
      final params = s.toRpcParams();
      expect(params['p_preset'], 'demo');
      expect(params['p_threshold_g'], 2.0);
      expect(params['p_enabled'], isTrue);
    });

    test('a missing or odd row falls back to the defaults', () {
      final s = CrashSettings.fromJson({'preset': 'nonsense'});
      expect(s.preset, CrashPreset.medium);
      expect(s.enabled, isFalse);
      expect(s.thresholdG, 4.0);
    });

    test('outcomes use the database names', () {
      expect(CrashOutcome.sosSent.db, 'sos_sent');
      expect(CrashOutcome.cancelled.db, 'cancelled');
      expect(CrashOutcome.test.db, 'test');
    });
  });

  group('GForceBuffer', () {
    final t0 = DateTime.utc(2026, 12, 17, 12);

    test('keeps readings in order and finds the peak', () {
      final b = GForceBuffer(window: const Duration(seconds: 10));
      b.add(t0, 1.0);
      b.add(t0.add(const Duration(seconds: 1)), 3.2);
      b.add(t0.add(const Duration(seconds: 2)), 1.1);
      expect(b.samples.map((s) => s.g), [1.0, 3.2, 1.1]);
      expect(b.peak, 3.2);
    });

    test('drops readings older than the window', () {
      final b = GForceBuffer(window: const Duration(seconds: 5));
      for (var i = 0; i < 10; i++) {
        b.add(t0.add(Duration(seconds: i)), 1.0 + i);
      }
      expect(b.samples.first.g, 5.0, reason: 'readings 0 to 3 s are gone');
      expect(b.samples.length, 6, reason: 'the last 5 s, both ends included');
    });

    test('never holds more than its cap', () {
      final b = GForceBuffer(
        window: const Duration(minutes: 10),
        maxSamples: 100,
      );
      for (var i = 0; i < 1000; i++) {
        b.add(t0.add(Duration(milliseconds: i * 20)), 1.0);
      }
      expect(b.samples.length, lessThanOrEqualTo(100));
    });

    test('x positions are seconds before the newest reading', () {
      final b = GForceBuffer(window: const Duration(seconds: 10));
      b.add(t0, 1.0);
      b.add(t0.add(const Duration(seconds: 4)), 2.0);
      final xs = b.points.map((p) => p.$1).toList();
      expect(xs, [-4.0, 0.0]);
    });

    test('clear empties it', () {
      final b = GForceBuffer(window: const Duration(seconds: 10));
      b.add(t0, 1.0);
      b.clear();
      expect(b.samples, isEmpty);
      expect(b.peak, 0);
      expect(b.points, isEmpty);
    });
  });

  group('SpeedTracker', () {
    final t0 = DateTime.utc(2026, 12, 17, 12);
    const a = LatLng(18.5590, 73.7868);
    // About 111 m north of a.
    const b = LatLng(18.5600, 73.7868);

    test('has no speed before two fixes', () {
      final s = SpeedTracker();
      expect(s.speedKmhAt(t0), isNull);
      s.onFix(a, t0);
      expect(s.speedKmhAt(t0), isNull);
    });

    test('works out the speed from the distance and the time', () {
      final s = SpeedTracker();
      s.onFix(a, t0);
      s.onFix(b, t0.add(const Duration(seconds: 10))); // 111 m in 10 s
      expect(s.speedKmhAt(t0.add(const Duration(seconds: 10))), closeTo(40, 1));
    });

    test('a stale speed is dropped, so a parked phone reads zero', () {
      final s = SpeedTracker(staleAfter: const Duration(seconds: 12));
      s.onFix(a, t0);
      s.onFix(b, t0.add(const Duration(seconds: 10)));
      expect(s.speedKmhAt(t0.add(const Duration(seconds: 20))), isNotNull);
      expect(s.speedKmhAt(t0.add(const Duration(seconds: 23))), 0);
    });

    test('fixes that arrive at the same moment are ignored', () {
      final s = SpeedTracker();
      s.onFix(a, t0);
      s.onFix(b, t0);
      expect(s.speedKmhAt(t0), isNull);
    });

    test('a jump of an impossible speed is treated as a bad fix', () {
      final s = SpeedTracker();
      s.onFix(a, t0);
      // 20 km in 1 s is a GPS glitch, not driving.
      s.onFix(
        const LatLng(18.7390, 73.7868),
        t0.add(const Duration(seconds: 1)),
      );
      expect(s.speedKmhAt(t0.add(const Duration(seconds: 1))), isNull);
    });

    test('reset forgets the history', () {
      final s = SpeedTracker();
      s.onFix(a, t0);
      s.onFix(b, t0.add(const Duration(seconds: 10)));
      s.reset();
      expect(s.speedKmhAt(t0.add(const Duration(seconds: 11))), isNull);
    });
  });
}
