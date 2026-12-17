import 'dart:async';

import 'package:atg/core/config/app_config.dart';
import 'package:atg/core/models/crash.dart';
import 'package:atg/core/models/emergency.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/crash_alert_service.dart';
import 'package:atg/core/services/crash_providers.dart';
import 'package:atg/core/services/crash_sensor_service.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/services/session_providers.dart';
import 'package:atg/core/services/sms_service.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/features/crash/domain/crash_detector.dart';
import 'package:atg/features/crash/providers/crash_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../helpers/fake_crash.dart';
import '../helpers/fake_places.dart';
import '../helpers/fake_requests.dart';
import '../helpers/fakes.dart';

/// Drives the controller with a manual clock: no sensor, no timers.
class Rig {
  Rig({CrashSettings? saved, this.sensorOverride, this.signedOut = false}) {
    uid = backend.addAccount(email: 'a@atg.test', password: 'pw');
    backend.emitUser(uid);
    crash = FakeCrashRepository(saved: saved);
    requests = FakeRequestRepository(backend, const []);
    service = CrashAlertService(
      requests: requests,
      emergency: emergency,
      crash: crash,
      sms: SimulatedSmsService(FakeSmsStore(backend)),
    );
    container = ProviderContainer(overrides: overrides);
    // A stream provider with no listener is paused (Riverpod 3).
    container.listen(sessionUserIdProvider, (_, _) {});
  }

  final CrashSensorService? sensorOverride;
  final bool signedOut;
  final backend = FakeBackend();
  final emergency = FakeEmergencyRepository();
  final sensor = SimulatedImpactSensor();
  final sim = SimSpeedSource();
  late final String uid;
  late final FakeCrashRepository crash;
  late final FakeRequestRepository requests;
  late final CrashAlertService service;
  late final ProviderContainer container;

  DateTime now = DateTime.utc(2026, 12, 17, 12);

  List<Override> get overrides => [
    appConfigProvider.overrideWithValue(
      const AppConfig(
        supabaseUrl: 'https://test.supabase.co',
        supabaseAnonKey: 'k',
        simProfile: SimProfile.demo,
      ),
    ),
    sessionUserIdProvider.overrideWith(
      (ref) => Stream.value(signedOut ? null : uid),
    ),
    crashRepositoryProvider.overrideWithValue(crash),
    crashAlertServiceProvider.overrideWithValue(service),
    crashSensorServiceProvider.overrideWithValue(sensorOverride ?? sensor),
    speedSourceProvider.overrideWithValue(sim),
    crashClockProvider.overrideWithValue(() => now),
    alertContextProvider.overrideWithValue(
      AlertContext(
        userId: uid,
        name: 'Aarav Kulkarni',
        position: const LatLng(18.5590, 73.7868),
        areaText: 'Baner, Pune',
        contactName: 'Meera',
        contactPhone: '+91 90000 00200',
      ),
    ),
  ];

  CrashController get controller =>
      container.read(crashControllerProvider.notifier);
  CrashUiState get state => container.read(crashControllerProvider);

  /// Loads the settings and keeps the controller alive.
  Future<void> start({bool drive = true}) async {
    await container.read(crashSettingsProvider.future);
    container.listen(crashControllerProvider, (_, _) {});
    if (drive) container.read(driveModeProvider.notifier).set(true);
    await settle(); // let the controller rebuild and subscribe
  }

  void advance(double seconds) =>
      now = now.add(Duration(milliseconds: (seconds * 1000).round()));

  void feed(double g, double seconds) {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      advance(0.1);
      controller.onSample(g, now);
    }
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  void dispose() {
    container.dispose();
    sensor.dispose();
  }
}

final _demo = CrashSettings.defaults
    .withPreset(CrashPreset.demo)
    .copyWith(enabled: true);

void main() {
  late Rig rig;

  tearDown(() => rig.dispose());

  test('does not listen until drive mode is on', () async {
    rig = Rig(saved: _demo);
    await rig.start(drive: false);
    expect(rig.state.listening, isFalse);
    expect(rig.state.armed, isFalse);
    rig.controller.onSample(9, rig.now);
    expect(rig.state.phase, CrashPhase.idle);

    rig.container.read(driveModeProvider.notifier).set(true);
    expect(rig.state.listening, isTrue);
    expect(rig.state.armed, isTrue);
  });

  test('drive mode with detection switched off stays unarmed', () async {
    rig = Rig(saved: _demo.copyWith(enabled: false));
    await rig.start();
    expect(rig.state.armed, isFalse);
    expect(rig.state.listening, isFalse);
  });

  test(
    'a firm shake then stillness starts the countdown; waiting sends the SOS',
    () async {
      rig = Rig(saved: _demo);
      await rig.start();
      rig.feed(1.0, 0.5);
      rig.controller.onSample(
        2.8,
        rig.now,
      ); // a firm shake, above the 2 g demo threshold
      expect(rig.state.phase, CrashPhase.candidate);
      rig.feed(1.0, 2.2);
      expect(rig.state.phase, CrashPhase.countdown);
      expect(rig.state.secondsLeft, 10);
      expect(rig.state.peakG, 2.8);

      rig.advance(10.2);
      rig.controller.onTick(rig.now);
      await rig.settle();
      await rig.settle();
      expect(rig.state.phase, CrashPhase.sosSent);
      expect(rig.state.outcome, CrashOutcome.sosSent);

      final r = rig.state.response!;
      expect(r.requestId, isNotNull);
      expect(rig.requests.requestById(r.requestId!)!.problem, Problem.accident);
      expect(rig.backend.smsFor(rig.uid), hasLength(1));
      expect(rig.emergency.events.single.kind, EmergencyKind.crash);
      expect(rig.crash.events.single.outcome, CrashOutcome.sosSent);
      expect(rig.state.responding, isFalse);
    },
  );

  test('cancel stops the countdown: no SOS, no SMS, a cancelled log', () async {
    rig = Rig(saved: _demo);
    await rig.start();
    rig.controller.onSample(5.0, rig.now);
    rig.feed(1.0, 2.2);
    expect(rig.state.counting, isTrue);
    rig.controller.cancel();
    await rig.settle();
    await rig.settle();
    expect(rig.state.phase, CrashPhase.cancelled);
    rig.advance(60);
    rig.controller.onTick(rig.now);
    await rig.settle();
    expect(rig.state.phase, CrashPhase.cancelled);
    expect(rig.requests.allRequests, isEmpty);
    expect(rig.backend.smsFor(rig.uid), isEmpty);
    expect(rig.crash.events.single.outcome, CrashOutcome.cancelled);
  });

  test('the driving gate blocks an impact at low speed, and says so', () async {
    rig = Rig(saved: _demo.copyWith(requireDriving: true, minSpeedKmh: 20));
    await rig.start();
    rig.sim.speedKmh = 3;
    rig.controller.onSample(8, rig.now);
    expect(rig.state.phase, CrashPhase.idle);
    expect(rig.state.ignored, IgnoreReason.notDriving);

    rig.sim.speedKmh = 50;
    rig.controller.onSample(8, rig.now);
    expect(rig.state.phase, CrashPhase.candidate);
    expect(rig.state.ignored, isNull);
  });

  test('test mode runs the whole thing but sends nothing', () async {
    rig = Rig(saved: CrashSettings.defaults); // disabled, driving gate on
    await rig.start(drive: false);
    rig.container.read(crashTestModeProvider.notifier).set(true);
    expect(rig.state.testRun, isTrue);
    expect(rig.state.listening, isTrue);

    rig.sim.speedKmh = 0; // on a desk, and the gate is skipped in test mode
    rig.controller.onSample(7, rig.now);
    rig.feed(1.0, 7.0);
    expect(rig.state.phase, CrashPhase.countdown);
    rig.advance(21);
    rig.controller.onTick(rig.now);
    await rig.settle();
    await rig.settle();
    expect(rig.state.outcome, CrashOutcome.test);
    expect(rig.requests.allRequests, isEmpty);
    expect(rig.backend.smsFor(rig.uid), isEmpty);
    expect(rig.emergency.events, isEmpty);
    expect(rig.crash.events.single.outcome, CrashOutcome.test);
  });

  test('the graph reads the sensor without arming anything', () async {
    rig = Rig(saved: CrashSettings.defaults);
    await rig.start(drive: false);
    rig.container.read(crashMonitorProvider.notifier).set(true);
    expect(rig.state.listening, isTrue);
    expect(rig.state.armed, isFalse);
    rig.controller.onSample(1.2, rig.now);
    rig.advance(0.1);
    rig.controller.onSample(9.0, rig.now);
    expect(rig.controller.buffer.samples, hasLength(2));
    expect(rig.controller.lastG, 9.0);
    expect(rig.state.phase, CrashPhase.idle, reason: 'no detector is running');

    rig.container.read(crashMonitorProvider.notifier).set(false);
    expect(rig.state.listening, isFalse);
  });

  test('dismiss rearms: a second run behaves like the first', () async {
    rig = Rig(saved: _demo);
    await rig.start();
    for (var run = 0; run < 2; run++) {
      rig.controller.onSample(5.0, rig.now);
      rig.feed(1.0, 2.2);
      expect(rig.state.phase, CrashPhase.countdown, reason: 'run $run');
      rig.controller.cancel();
      await rig.settle();
      await rig.settle();
      expect(rig.state.phase, CrashPhase.cancelled, reason: 'run $run');
      rig.controller.dismiss();
      expect(rig.state.phase, CrashPhase.idle, reason: 'run $run');
      expect(rig.state.response, isNull);
    }
    expect(rig.crash.events, hasLength(2));
  });

  test('the sensor stream feeds the controller', () async {
    rig = Rig(saved: _demo);
    await rig.start();
    rig.sensor.emit(6.0);
    await rig.settle();
    expect(rig.state.phase, CrashPhase.candidate);
    expect(rig.state.peakG, 6.0);
  });

  test('a sensor error is shown, not thrown', () async {
    rig = Rig(
      saved: _demo,
      sensorOverride: _Stream(Stream<double>.error(StateError('no sensor'))),
    );
    await rig.start();
    expect(rig.state.sensorError, isTrue);
  });

  group('settings', () {
    test('load from the database and default when nothing is saved', () async {
      rig = Rig();
      expect(
        await rig.container.read(crashSettingsProvider.future),
        CrashSettings.defaults,
      );
    });

    test('saving persists: a new session reads them back', () async {
      rig = Rig();
      await rig.container.read(crashSettingsProvider.future);
      final next = CrashSettings.defaults
          .withPreset(CrashPreset.demo)
          .copyWith(enabled: true, alertContact: false);
      final error = await rig.container
          .read(crashSettingsProvider.notifier)
          .save(next);
      expect(error, isNull);
      expect(rig.crash.stored, next);

      final again = ProviderContainer(overrides: rig.overrides);
      addTearDown(again.dispose);
      again.listen(sessionUserIdProvider, (_, _) {});
      expect(await again.read(crashSettingsProvider.future), next);
    });

    test('numbers out of range are refused and nothing is saved', () async {
      rig = Rig();
      await rig.container.read(crashSettingsProvider.future);
      final error = await rig.container
          .read(crashSettingsProvider.notifier)
          .save(CrashSettings.defaults.copyWith(thresholdG: 0.2));
      expect(error, contains('threshold'));
      expect(rig.crash.stored, isNull);
      expect(rig.crash.saves, 0);
    });

    test('a server refusal keeps the old settings', () async {
      rig = Rig(saved: _demo);
      await rig.container.read(crashSettingsProvider.future);
      rig.crash.saveFailure = const Failure(FailureKind.network, 'offline');
      final error = await rig.container
          .read(crashSettingsProvider.notifier)
          .save(_demo.copyWith(thresholdG: 3));
      expect(error, 'offline');
      expect(
        rig.container.read(crashSettingsProvider).value,
        _demo,
        reason: 'the screen keeps showing what is really saved',
      );
    });

    test('signed out gives the defaults and reads nothing', () async {
      rig = Rig(saved: _demo, signedOut: true);
      expect(
        await rig.container.read(crashSettingsProvider.future),
        CrashSettings.defaults,
      );
    });
  });
}

class _Stream implements CrashSensorService {
  _Stream(this.stream);

  final Stream<double> stream;

  @override
  Stream<double> get gForce => stream;
}
