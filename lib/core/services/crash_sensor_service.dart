import 'dart:async';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';

/// Acceleration magnitude in g (about 1 at rest), used by the crash detector.
abstract interface class CrashSensorService {
  Stream<double> get gForce;
}

/// Button and slider driven readings, for emulators, the settings test mode and
/// the Demo Director.
///
/// A real accelerometer never stops reporting, and the detector needs those
/// quiet readings to see stillness. So [impact] sends the hard reading and then
/// a stretch of steady readings ([restFor]), as if the phone had come to rest.
/// With [steady] on it also repeats the steady [level] the whole time anything
/// listens (for emulators with no accelerometer of their own).
class SimulatedImpactSensor implements CrashSensorService {
  SimulatedImpactSensor({
    this.restInterval = const Duration(milliseconds: 100),
    this.steady = false,
  }) {
    _controller = StreamController<double>.broadcast(
      onListen: _start,
      onCancel: _stop,
    );
  }

  /// How often steady readings repeat.
  final Duration restInterval;

  /// Repeat [level] for as long as anything listens.
  final bool steady;

  late final StreamController<double> _controller;
  Timer? _timer;
  Timer? _episode;
  double _level = 1.0;

  /// The steady reading, in g. 1 is a phone lying still.
  double get level => _level;

  @override
  Stream<double> get gForce => _controller.stream;

  /// Sets the steady reading (the settings screen's slider).
  void setLevel(double g) => _level = g;

  /// One reading now.
  void emit(double g) {
    if (!_controller.isClosed) _controller.add(g);
  }

  /// A crash-sized hit, then [restFor] of steady readings: the stillness.
  void impact({
    double peak = 6.0,
    Duration restFor = const Duration(seconds: 20),
  }) {
    emit(peak);
    _episode?.cancel();
    var left = restFor.inMilliseconds ~/ restInterval.inMilliseconds;
    _episode = Timer.periodic(restInterval, (t) {
      if (left-- <= 0) {
        t.cancel();
        return;
      }
      emit(1.0);
    });
  }

  /// A firm shake: two readings, well short of a real crash.
  void shake({double peak = 2.6}) {
    emit(peak);
    emit(peak * 0.7);
  }

  void _start() {
    _timer?.cancel();
    if (!steady) return;
    _timer = Timer.periodic(restInterval, (_) => emit(_level));
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _stop();
    _episode?.cancel();
    _controller.close();
  }
}

/// Several sensors as one: the demo profile listens to the phone's own
/// accelerometer (a firm shake counts) and to the simulated sensor (the
/// Director's impact button). A source that fails, such as a phone with no
/// accelerometer, is skipped.
class MergedCrashSensor implements CrashSensorService {
  MergedCrashSensor(this.sources);

  final List<CrashSensorService> sources;

  @override
  Stream<double> get gForce {
    late final StreamController<double> out;
    final subs = <StreamSubscription<double>>[];
    out = StreamController<double>(
      onListen: () {
        for (final s in sources) {
          subs.add(
            s.gForce.listen(
              out.add,
              onError: (Object _) {},
              cancelOnError: false,
            ),
          );
        }
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
        subs.clear();
      },
    );
    return out.stream;
  }
}

/// One accelerometer reading, in m/s^2 including gravity.
typedef AccelReading = ({double x, double y, double z});

/// The phone's accelerometer through `sensors_plus` at about 50 readings a
/// second. A foreground sensor: it stops when the app is not in use.
class AccelerometerCrashSensor implements CrashSensorService {
  AccelerometerCrashSensor({Stream<AccelReading> Function()? source})
    : _source = source ?? _plugin;

  final Stream<AccelReading> Function() _source;

  static Stream<AccelReading> _plugin() =>
      accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .map((e) => (x: e.x, y: e.y, z: e.z));

  static const standardGravity = 9.80665;

  /// The length of the acceleration vector in g.
  static double gFrom(AccelReading r) =>
      math.sqrt(r.x * r.x + r.y * r.y + r.z * r.z) / standardGravity;

  @override
  Stream<double> get gForce => _source().map(gFrom);
}
