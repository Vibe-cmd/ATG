import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show ProviderListenable, ProviderOrFamily;
import 'package:latlong2/latlong.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/pune_areas.dart';
import '../../../core/models/crash.dart';
import '../../../core/models/demo.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/services/demo_providers.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/utils/geo.dart';
import '../domain/bot_engine.dart';
import '../domain/demo_accounts.dart';
import '../domain/scenes.dart';

// The bot's settings -----------------------------------------------------------

/// When on, a simulated mechanic plays the mechanic side of the presenter's own
/// requests, start to finish. Off at launch: the Director turns it on.
class Autopilot extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}

final autopilotProvider = NotifierProvider<Autopilot, bool>(Autopilot.new);

/// Nobody accepts: the bot never takes the job.
class HoldBack extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}

final holdBackProvider = NotifierProvider<HoldBack, bool>(HoldBack.new);

class BotSpeedController extends Notifier<BotSpeed> {
  @override
  BotSpeed build() => BotSpeed.normal;

  void set(BotSpeed speed) => state = speed;
}

final botSpeedProvider = NotifierProvider<BotSpeedController, BotSpeed>(
  BotSpeedController.new,
);

/// The plan the next bot run uses.
final botPlanProvider = Provider<BotPlan>((ref) {
  return ref
      .watch(botSpeedProvider)
      .plan
      .copyWith(holdBack: ref.watch(holdBackProvider));
});

/// What the bot is doing now, in words for the Director.
class BotStatus {
  const BotStatus(this.text, {this.step, this.outcome});

  final String text;
  final BotAction? step;
  final BotOutcome? outcome;

  static const idle = BotStatus('Idle');
}

class BotStatusController extends Notifier<BotStatus> {
  @override
  BotStatus build() => BotStatus.idle;

  void set(BotStatus status) => state = status;
}

final botStatusProvider = NotifierProvider<BotStatusController, BotStatus>(
  BotStatusController.new,
);

// The scene the presenter prepared last ------------------------------------------

class ActiveScene extends Notifier<SceneKey?> {
  @override
  SceneKey? build() => null;

  void set(SceneKey? key) => state = key;
}

final activeSceneProvider = NotifierProvider<ActiveScene, SceneKey?>(
  ActiveScene.new,
);

// The environment a scene sets --------------------------------------------------

/// [DirectorEnvironment] over the real providers.
/// After a reset the server has deleted the requests and taken the presenter's
/// mechanic role away, but the app's streams and cached profile may not hear
/// about it. Make them read again, so Home and the SOS button see no open
/// request and Profile offers "Become a mechanic" again.
///
/// Pass `ref.invalidate` and `ref.read` (a `Ref` and a `WidgetRef` both have
/// them).
void forgetResetData(
  void Function(ProviderOrFamily) invalidate,
  T Function<T>(ProviderListenable<T>) read,
) {
  invalidate(activeRequestProvider);
  invalidate(requestByIdProvider);
  invalidate(incomingCardsProvider);
  invalidate(mechanicProvider);
  invalidate(myDocumentsProvider);
  // refresh() keeps the old profile on screen while it reads, so the router
  // does not bounce through the splash screen.
  unawaited(read(profileProvider.notifier).refresh());
}

class ProviderDirectorEnvironment implements DirectorEnvironment {
  const ProviderDirectorEnvironment(this._ref);

  final Ref _ref;

  @override
  void setPosition(LatLng point) =>
      _ref.read(simLocationServiceProvider).setPosition(point);

  @override
  void setTimeWarp(double warp) =>
      _ref.read(timeWarpProvider.notifier).set(warp);

  @override
  void setEscalation(Duration interval) =>
      _ref.read(escalationIntervalProvider.notifier).set(interval);

  @override
  void setAutopilot(bool on) => _ref.read(autopilotProvider.notifier).set(on);

  @override
  void setHoldBack(bool on) => _ref.read(holdBackProvider.notifier).set(on);

  @override
  void setBotSpeed(BotSpeed speed) =>
      _ref.read(botSpeedProvider.notifier).set(speed);

  @override
  void setDriveMode(bool on) => _ref.read(driveModeProvider.notifier).set(on);

  @override
  void dataWasReset() => forgetResetData(_ref.invalidate, _ref.read);

  @override
  Future<String?> enableCrashDemo() => _ref
      .read(crashSettingsProvider.notifier)
      .save(
        CrashSettings.defaults
            .withPreset(CrashPreset.demo)
            .copyWith(enabled: true),
      );
}

final sceneRunnerProvider = Provider<SceneRunner>(
  (ref) => SceneRunner(
    repo: ref.watch(demoRepositoryProvider),
    env: ProviderDirectorEnvironment(ref),
  ),
);

// Accounts ---------------------------------------------------------------------

final demoAccountServiceProvider = Provider<DemoAccountService>((ref) {
  final config = ref.watch(appConfigProvider);
  return DemoAccountService(
    auth: ref.watch(authRepositoryProvider),
    password: config.demoPassword,
    domain: config.demoEmailDomain,
  );
});

// The presenter's checklist ---------------------------------------------------

/// The items the presenter ticks by hand (the rest check themselves).
class ChecklistTicks extends Notifier<Set<String>> {
  @override
  Set<String> build() => <String>{};

  void add(String id) => state = {...state, id};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};

  void clear() => state = <String>{};
}

final checklistTicksProvider = NotifierProvider<ChecklistTicks, Set<String>>(
  ChecklistTicks.new,
);

/// Whether the (simulated) position is in Baner: a self-check for the list.
final onBanerProvider = Provider<bool>((ref) {
  final p = ref.watch(locationProvider).position;
  return haversineKm(p, defaultPunePosition) < 1.5;
});
