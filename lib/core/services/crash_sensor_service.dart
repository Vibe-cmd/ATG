import 'dart:async';

/// Acceleration magnitude in g, used by the crash detector (Phase 6).
abstract interface class CrashSensorService {
  Stream<double> get gForce;
}

/// Button and slider driven impact, for emulators and the Demo Director.
class SimulatedImpactSensor implements CrashSensorService {
  final _controller = StreamController<double>.broadcast();

  @override
  Stream<double> get gForce => _controller.stream;

  void emit(double g) => _controller.add(g);

  void dispose() => _controller.close();
}

/// The phone accelerometer via `sensors_plus`. Built in Phase 6.
class AccelerometerCrashSensor implements CrashSensorService {
  @override
  Stream<double> get gForce =>
      throw UnimplementedError('The accelerometer sensor is built in Phase 6.');
}
