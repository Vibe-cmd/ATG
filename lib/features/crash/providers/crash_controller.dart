import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/crash.dart';
import '../../../core/services/crash_alert_service.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/services/providers.dart';
import '../domain/crash_detector.dart';
import '../domain/gforce_buffer.dart';

/// Test mode on the settings screen: the detector runs for real, the driving
/// gate is skipped and nothing is sent.
class CrashTestMode extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) {
    // The settings screen switches this off as it closes, which can be after
    // the container is gone (app teardown, tests).
    if (ref.mounted) state = on;
  }
}

final crashTestModeProvider = NotifierProvider<CrashTestMode, bool>(
  CrashTestMode.new,
);

/// True while the settings screen is open: the sensor is read for the live
/// graph even when nothing is armed.
class CrashMonitor extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) {
    // The settings screen switches this off as it closes, which can be after
    // the container is gone (app teardown, tests).
    if (ref.mounted) state = on;
  }
}

final crashMonitorProvider = NotifierProvider<CrashMonitor, bool>(
  CrashMonitor.new,
);

/// What the screens need to know about the detector.
class CrashUiState {
  const CrashUiState({
    this.phase = CrashPhase.idle,
    this.peakG = 0,
    this.secondsLeft = 0,
    this.outcome,
    this.ignored,
    this.listening = false,
    this.armed = false,
    this.testRun = false,
    this.sensorError = false,
    this.responding = false,
    this.response,
  });

  final CrashPhase phase;
  final double peakG;
  final int secondsLeft;
  final CrashOutcome? outcome;
  final IgnoreReason? ignored;

  /// The sensor is being read (armed, in test mode, or the graph is open).
  final bool listening;

  /// Drive mode is on and crash detection is enabled: a real crash would act.
  final bool armed;

  /// This run is a test: it will send nothing.
  final bool testRun;

  /// The phone has no usable accelerometer.
  final bool sensorError;

  /// The SOS steps are running.
  final bool responding;

  /// What the response did, once it has finished.
  final CrashResponse? response;

  bool get counting => phase == CrashPhase.countdown;
  bool get finished =>
      phase == CrashPhase.sosSent || phase == CrashPhase.cancelled;

  CrashUiState copyWith({
    CrashPhase? phase,
    double? peakG,
    int? secondsLeft,
    CrashOutcome? outcome,
    bool clearOutcome = false,
    IgnoreReason? ignored,
    bool clearIgnored = false,
    bool? listening,
    bool? armed,
    bool? testRun,
    bool? sensorError,
    bool? responding,
    CrashResponse? response,
    bool clearResponse = false,
  }) => CrashUiState(
    phase: phase ?? this.phase,
    peakG: peakG ?? this.peakG,
    secondsLeft: secondsLeft ?? this.secondsLeft,
    outcome: clearOutcome ? null : (outcome ?? this.outcome),
    ignored: clearIgnored ? null : (ignored ?? this.ignored),
    listening: listening ?? this.listening,
    armed: armed ?? this.armed,
    testRun: testRun ?? this.testRun,
    sensorError: sensorError ?? this.sensorError,
    responding: responding ?? this.responding,
    response: clearResponse ? null : (response ?? this.response),
  );
}

/// Joins the pieces: the sensor, the detector, the clock, the saved settings,
/// the speed and the alert service. It holds no rules of its own; the rules are
/// in [CrashDetector] and the alert steps in [CrashAlertService].
///
/// It reads the sensor only while it has a reason to: drive mode with crash
/// detection enabled, test mode, or the live graph being open. Foreground
/// only: when the app is not in use the readings stop.
class CrashController extends Notifier<CrashUiState> {
  CrashDetector? _detector;
  StreamSubscription<double>? _sub;
  Timer? _timer;
  CrashSettings _settings = CrashSettings.defaults;
  bool _finishing = false;

  /// The last seconds of readings, for the graph.
  final GForceBuffer buffer = GForceBuffer();

  /// The newest reading, for the graph's "now" line.
  double lastG = 1.0;

  @override
  CrashUiState build() {
    final drive = ref.watch(driveModeProvider);
    final settings = ref.watch(crashSettingsProvider).value;
    final test = ref.watch(crashTestModeProvider);
    final monitor = ref.watch(crashMonitorProvider);
    _settings = settings ?? CrashSettings.defaults;

    final armed = drive && _settings.enabled;
    final runs = armed || test;
    final listen = runs || monitor;

    ref.onDispose(_stop);
    _stop();
    _finishing = false;
    buffer.clear();

    if (!listen) return const CrashUiState();

    if (runs) {
      var config = CrashConfig.fromSettings(_settings);
      // On a desk the phone is not driving: test mode skips the gate.
      if (test) config = config.copyWith(requireDriving: false);
      _detector = CrashDetector(config, dryRun: test);
    }

    _sub = ref
        .read(crashSensorServiceProvider)
        .gForce
        .listen(
          (g) => onSample(g, ref.read(crashClockProvider)()),
          onError: (Object _) {
            if (ref.mounted) state = state.copyWith(sensorError: true);
          },
        );
    _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => onTick(ref.read(crashClockProvider)()),
    );
    return CrashUiState(listening: true, armed: armed, testRun: test);
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    _timer?.cancel();
    _timer = null;
    _detector = null;
  }

  /// One reading. Public so tests can drive the controller without a sensor
  /// or timers.
  void onSample(double g, DateTime now) {
    lastG = g;
    buffer.add(now, g);
    final d = _detector;
    if (d == null) return;
    final speed = ref.read(speedSourceProvider).speedKmhAt(now);
    d.sample(g, now, speedKmh: speed);
    _sync(now);
  }

  /// Time passing with no reading.
  void onTick(DateTime now) {
    final d = _detector;
    if (d == null) return;
    d.tick(now);
    _sync(now);
  }

  /// The big cancel button.
  void cancel() {
    final d = _detector;
    if (d == null) return;
    d.cancel(ref.read(crashClockProvider)());
    _sync(ref.read(crashClockProvider)());
  }

  /// Leaves the end screen and rearms the detector for the next run.
  void dismiss() {
    _detector?.reset();
    _finishing = false;
    state = state.copyWith(
      phase: CrashPhase.idle,
      peakG: 0,
      secondsLeft: 0,
      clearOutcome: true,
      clearIgnored: true,
      responding: false,
      clearResponse: true,
    );
  }

  void _sync(DateTime now) {
    final d = _detector;
    if (d == null || !ref.mounted) return;
    final next = state.copyWith(
      phase: d.phase,
      peakG: d.peakG,
      secondsLeft: d.secondsLeft(now),
      outcome: d.outcome,
      ignored: d.lastIgnored,
      clearIgnored: d.lastIgnored == null,
    );
    final same =
        next.phase == state.phase &&
        next.peakG == state.peakG &&
        next.secondsLeft == state.secondsLeft &&
        next.outcome == state.outcome &&
        next.ignored == state.ignored;
    if (!same) state = next;
    if (d.finished && !_finishing) {
      _finishing = true;
      unawaited(_finish(d));
    }
  }

  /// Runs the steps that follow the end of a run, once.
  Future<void> _finish(CrashDetector d) async {
    final outcome = d.outcome;
    final peak = d.peakG;
    final still = d.stillnessOk;
    final alerts = ref.read(crashAlertServiceProvider);
    state = state.copyWith(responding: true);
    CrashResponse? response;
    try {
      switch (outcome) {
        case CrashOutcome.sosSent:
          final ctx = ref.read(alertContextProvider);
          if (ctx != null) {
            response = await alerts.onSosSent(
              _settings,
              ctx,
              peakG: peak,
              stillnessOk: still,
            );
          }
        case CrashOutcome.cancelled:
          await alerts.onCancelled(peakG: peak, stillnessOk: still);
        case CrashOutcome.test:
          await alerts.onTestFinished(peakG: peak, stillnessOk: still);
        case null:
          break;
      }
    } finally {
      if (ref.mounted) {
        state = state.copyWith(responding: false, response: response);
      }
    }
  }
}

final crashControllerProvider = NotifierProvider<CrashController, CrashUiState>(
  CrashController.new,
);
