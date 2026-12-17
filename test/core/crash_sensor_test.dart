import 'dart:async';

import 'package:atg/core/services/crash_sensor_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccelerometerCrashSensor', () {
    test('a phone lying flat reads 1 g', () async {
      final sensor = AccelerometerCrashSensor(
        source: () => Stream.value((x: 0.0, y: 0.0, z: 9.80665)),
      );
      expect(await sensor.gForce.first, closeTo(1.0, 1e-9));
    });

    test(
      'uses the length of the vector, whatever way the phone is held',
      () async {
        final sensor = AccelerometerCrashSensor(
          source: () => Stream.fromIterable([
            (x: 9.80665, y: 0.0, z: 0.0),
            (x: 3.0, y: 4.0, z: 0.0), // 5 m/s^2
            (x: 29.41995, y: 29.41995, z: 29.41995), // 3 g on each axis
          ]),
        );
        final g = await sensor.gForce.toList();
        expect(g[0], closeTo(1.0, 1e-9));
        expect(g[1], closeTo(5 / 9.80665, 1e-9));
        expect(g[2], closeTo(3 * 1.7320508, 1e-4));
      },
    );

    test('a sensor error reaches the listener', () async {
      final sensor = AccelerometerCrashSensor(
        source: () => Stream<AccelReading>.error(StateError('no sensor')),
      );
      expect(sensor.gForce.first, throwsStateError);
    });
  });

  group('MergedCrashSensor', () {
    test('passes on readings from every source', () async {
      final a = SimulatedImpactSensor();
      final b = SimulatedImpactSensor();
      final merged = MergedCrashSensor([a, b]);
      final seen = <double>[];
      final sub = merged.gForce.listen(seen.add);
      a.emit(1.0);
      b.emit(5.0);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1.0, 5.0]);
      await sub.cancel();
      a.dispose();
      b.dispose();
    });

    test('a failing source is skipped and the others carry on', () async {
      final good = SimulatedImpactSensor();
      final merged = MergedCrashSensor([
        AccelerometerCrashSensor(
          source: () => Stream<AccelReading>.error(StateError('no sensor')),
        ),
        good,
      ]);
      final seen = <double>[];
      final sub = merged.gForce.listen(seen.add);
      good.emit(3.0);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [3.0]);
      await sub.cancel();
      good.dispose();
    });
  });

  group('SimulatedImpactSensor', () {
    testWidgets('repeats the steady reading while someone listens', (
      tester,
    ) async {
      final sensor = SimulatedImpactSensor(steady: true);
      final seen = <double>[];
      final sub = sensor.gForce.listen(seen.add);
      await tester.pump(const Duration(milliseconds: 350));
      expect(seen.length, 3);
      expect(seen.every((g) => g == 1.0), isTrue);
      unawaited(sub.cancel());
      await tester.pump(const Duration(seconds: 1));
      expect(seen.length, 3, reason: 'it stops when nobody listens');
      sensor.dispose();
    });

    testWidgets('without steady mode it is silent until an impact', (
      tester,
    ) async {
      final sensor = SimulatedImpactSensor();
      final seen = <double>[];
      final sub = sensor.gForce.listen(seen.add);
      await tester.pump(const Duration(seconds: 1));
      expect(seen, isEmpty);
      unawaited(sub.cancel());
      sensor.dispose();
    });

    testWidgets('an impact is one hard reading, then the steady one', (
      tester,
    ) async {
      final sensor = SimulatedImpactSensor();
      final seen = <double>[];
      final sub = sensor.gForce.listen(seen.add);
      sensor.impact(peak: 6.5, restFor: const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 250));
      expect(seen.first, 6.5);
      expect(seen.skip(1), isNotEmpty);
      expect(seen.skip(1).every((g) => g == 1.0), isTrue);
      await tester.pump(const Duration(seconds: 3));
      final after = seen.length;
      await tester.pump(const Duration(seconds: 1));
      expect(seen.length, after, reason: 'the stillness ends after restFor');
      unawaited(sub.cancel());
      sensor.dispose();
    });

    testWidgets('the level can be moved to simulate shaking', (tester) async {
      final sensor = SimulatedImpactSensor(steady: true);
      final seen = <double>[];
      final sub = sensor.gForce.listen(seen.add);
      sensor.setLevel(1.8);
      await tester.pump(const Duration(milliseconds: 150));
      expect(seen.last, 1.8);
      expect(sensor.level, 1.8);
      unawaited(sub.cancel());
      sensor.dispose();
    });

    test('a firm shake stays below a crash-sized hit', () async {
      final sensor = SimulatedImpactSensor();
      final seen = <double>[];
      final sub = sensor.gForce.listen(seen.add);
      sensor.shake();
      await Future<void>.delayed(Duration.zero);
      expect(seen, isNotEmpty);
      expect(seen.reduce((a, b) => a > b ? a : b), lessThan(4.0));
      await sub.cancel();
      sensor.dispose();
    });

    test('emitting after dispose does not throw', () {
      final sensor = SimulatedImpactSensor()..dispose();
      expect(() => sensor.emit(5), returnsNormally);
    });
  });
}
