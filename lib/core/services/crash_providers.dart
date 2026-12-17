import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../models/crash.dart';
import '../utils/speed_tracker.dart';
import 'crash_alert_service.dart';
import 'crash_repository.dart';
import 'emergency_providers.dart';
import 'location_providers.dart';
import 'providers.dart';
import 'request_providers.dart';
import 'session_providers.dart';
import 'garage_providers.dart';

final crashRepositoryProvider = Provider<CrashRepository>(
  (ref) => SupabaseCrashRepository(ref.watch(supabaseClientProvider)),
);

final crashAlertServiceProvider = Provider<CrashAlertService>(
  (ref) => CrashAlertService(
    requests: ref.watch(requestRepositoryProvider),
    emergency: ref.watch(emergencyRepositoryProvider),
    crash: ref.watch(crashRepositoryProvider),
    sms: ref.watch(smsServiceProvider),
  ),
);

/// The signed-in user's crash settings. They are saved in the database, so
/// they persist across sessions and devices.
class CrashSettingsController extends AsyncNotifier<CrashSettings> {
  @override
  Future<CrashSettings> build() async {
    final uid = await ref.watch(sessionUserIdProvider.future);
    if (uid == null) return CrashSettings.defaults;
    final result = await ref.read(crashRepositoryProvider).fetchSettings();
    return result.valueOrNull ?? CrashSettings.defaults;
  }

  /// Saves and, when the server accepts it, keeps it. A refusal leaves the
  /// old settings in place and returns the message.
  Future<String?> save(CrashSettings next) async {
    final problems = next.problems;
    if (problems.isNotEmpty) return problems.first;
    final result = await ref.read(crashRepositoryProvider).saveSettings(next);
    final failure = result.failureOrNull;
    if (failure != null) return failure.message;
    state = AsyncData(next);
    return null;
  }
}

final crashSettingsProvider =
    AsyncNotifierProvider<CrashSettingsController, CrashSettings>(
      CrashSettingsController.new,
    );

/// Drive mode (Home toggle). Crash detection listens only while it is on, and
/// only in the foreground. Never saved: it starts off every launch.
class DriveMode extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}

final driveModeProvider = NotifierProvider<DriveMode, bool>(DriveMode.new);

/// How fast the phone is moving, for the driving gate.
abstract interface class SpeedSource {
  double? speedKmhAt(DateTime now);
}

/// The demo's speed: set by the Demo Director or the test screen.
class SimSpeedSource implements SpeedSource {
  double? speedKmh;

  @override
  double? speedKmhAt(DateTime now) => speedKmh;
}

/// The live speed, worked out from the position fixes.
class TrackedSpeedSource implements SpeedSource {
  TrackedSpeedSource(this._tracker);

  final SpeedTracker _tracker;

  @override
  double? speedKmhAt(DateTime now) => _tracker.speedKmhAt(now);
}

final simSpeedSourceProvider = Provider<SimSpeedSource>(
  (ref) => SimSpeedSource(),
);

final speedSourceProvider = Provider<SpeedSource>((ref) {
  switch (ref.watch(simProfileProvider)) {
    case SimProfile.demo:
      return ref.watch(simSpeedSourceProvider);
    case SimProfile.live:
      final tracker = SpeedTracker();
      final service = ref.watch(locationServiceProvider);
      tracker.onFix(service.current, DateTime.now());
      final sub = service.changes.listen(
        (LatLng p) => tracker.onFix(p, DateTime.now()),
      );
      ref.onDispose(sub.cancel);
      return TrackedSpeedSource(tracker);
  }
});

/// The time, replaceable in tests.
final crashClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The details a contact alert needs, read from the session, profile, garage
/// and location.
final alertContextProvider = Provider<AlertContext?>((ref) {
  final uid = ref.watch(sessionUserIdProvider).value;
  if (uid == null) return null;
  final profile = ref.watch(profileProvider).value;
  final location = ref.watch(locationProvider);
  final vehicle = ref.watch(defaultVehicleProvider);
  return AlertContext(
    userId: uid,
    name: profile?.fullName.isNotEmpty == true ? profile!.fullName : 'A driver',
    position: location.position,
    areaText: location.isReady ? location.areaText : null,
    vehicleId: vehicle?.id,
    contactName: profile?.emergencyContactName,
    contactPhone: profile?.emergencyContactPhone,
  );
});
