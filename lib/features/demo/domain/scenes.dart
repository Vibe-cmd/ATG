import 'package:latlong2/latlong.dart';

import '../../../core/data/pune_areas.dart';
import '../../../core/models/demo.dart';
import '../../../core/services/demo_repository.dart';
import '../../../core/utils/result.dart';
import 'bot_engine.dart';

/// The five scenes the presenter can run. Each one is a short story with the
/// state it needs, so "Prepare" puts the app there with one tap.
enum SceneKey { flatTyre, nobodyAccepts, crash, outOfFuel, onboarding }

class DemoScene {
  const DemoScene({
    required this.key,
    required this.title,
    required this.pitch,
    required this.narration,
    required this.steps,
    required this.account,
    this.area = 'Baner',
    this.timeWarp = 5,
    this.escalation = const Duration(seconds: 90),
    this.autopilot = true,
    this.holdBack = false,
    this.crashDemo = false,
    this.speed = BotSpeed.normal,
  });

  final SceneKey key;
  final String title;

  /// One line for the card.
  final String pitch;

  /// What the presenter says.
  final String narration;

  /// What the presenter taps, in order.
  final List<String> steps;

  /// Who is signed in on the presenter's phone for this scene.
  final DemoAccount account;

  final String area;
  final double timeWarp;
  final Duration escalation;

  /// The bot plays the mechanic.
  final bool autopilot;

  /// Nobody accepts.
  final bool holdBack;

  /// Crash detection on with the Demo preset, and Drive mode on.
  final bool crashDemo;
  final BotSpeed speed;

  int get number => key.index + 1;

  LatLng get point => puneAreas.firstWhere((a) => a.name == area).point;
}

enum BotSpeed {
  fast('Fast'),
  normal('Normal'),
  slow('Slow');

  const BotSpeed(this.label);

  final String label;

  BotPlan get plan => switch (this) {
    BotSpeed.fast => BotPlan.fast,
    BotSpeed.normal => BotPlan.normal,
    BotSpeed.slow => BotPlan.slow,
  };
}

const demoScenes = <DemoScene>[
  DemoScene(
    key: SceneKey.flatTyre,
    title: 'Flat tyre on Baner Road',
    pitch: 'The core job: from stranded to a verified mechanic on the way.',
    narration:
        'A driver on Baner Road has a flat tyre. One tap on SOS, and the three '
        'nearest verified mechanics are offered the job. One accepts, we watch '
        'the mechanic drive over, share a start code, approve the bill, pay and '
        'rate.',
    steps: [
      'Home: hold SOS for 1.5 seconds.',
      'Watch the radar. A mechanic accepts within a few seconds.',
      'Open the job: the map shows the mechanic driving over.',
      'When they arrive, read out the 4-digit start code (Job screen).',
      'Accept the quote that arrives, then wait for “completed”.',
      'Pay by UPI, then rate five stars.',
    ],
    account: DemoAccount.presenter,
  ),
  DemoScene(
    key: SceneKey.nobodyAccepts,
    title: 'Nobody accepts',
    pitch: 'The search widens, then the app offers other help.',
    narration:
        'Sometimes nobody answers. ATG widens the search on its own, twice, and '
        'then offers the driver other options instead of leaving them waiting.',
    steps: [
      'Home: hold SOS for 1.5 seconds.',
      'Watch the search widen (about 10 seconds per step in this scene).',
      'After the second widening, show the “still searching” options.',
      'Tap Cancel request, or open Emergency for the helplines.',
    ],
    account: DemoAccount.presenter,
    escalation: Duration(seconds: 10),
    holdBack: true,
    autopilot: true,
  ),
  DemoScene(
    key: SceneKey.crash,
    title: 'Crash on the road',
    pitch: 'A hard impact, stillness, a countdown, then help is sent.',
    narration:
        'The phone feels a hard hit and then nothing moves. The app counts '
        'down so the driver can say “I’m OK”. If they do not, an SOS goes out, '
        'the trusted contact gets a text with a map link, and a mechanic is on '
        'the way.',
    steps: [
      'Demo menu: Triggers, tap Simulate impact (or shake the phone firmly).',
      'Hold still: the countdown opens. Show the big “I’m OK, cancel” button.',
      'Let it reach zero: “SOS sent”.',
      'Open the SMS inbox: the contact alert with the map link.',
      'Open my request: a mechanic accepts as in scene 1.',
    ],
    account: DemoAccount.presenter,
    timeWarp: 10,
    crashDemo: true,
  ),
  DemoScene(
    key: SceneKey.outOfFuel,
    title: 'Out of fuel',
    pitch: 'Fuel delivered to the road, at a posted price.',
    narration:
        'Out of petrol: pick the fuel and litres, see the price up front, and a '
        'mechanic who carries fuel brings it. The price was fixed when ordered.',
    steps: [
      'Emergency or Home: choose Out of fuel, then Fuel delivery.',
      'Pick Petrol and 5 litres: the price is shown first.',
      'Confirm. A mechanic accepts and drives over.',
      'Read out the start code when they arrive.',
      'Pay the posted amount. There is no quote step.',
    ],
    account: DemoAccount.presenter,
    timeWarp: 10,
  ),
  DemoScene(
    key: SceneKey.onboarding,
    title: 'Mechanic onboarding',
    pitch: 'A new workshop joins, an admin verifies, they go online.',
    narration:
        'Trust starts here. A workshop applies with an ID, a trade certificate '
        'and a selfie. An admin checks each document. Only then can the '
        'mechanic go online and receive jobs.',
    steps: [
      'Profile: Become a mechanic. Fill the workshop details.',
      'Add the three documents (the demo picker supplies sample images).',
      'Switch role to Admin, open Mechanic approvals.',
      'Approve each document, then approve the mechanic.',
      'Switch role to Mechanic and go Online.',
    ],
    account: DemoAccount.presenter,
    autopilot: false,
    timeWarp: 1,
  ),
];

/// What a scene changes in the app. The Director screen implements it over the
/// real providers; the tests use a recording version.
abstract interface class DirectorEnvironment {
  void setPosition(LatLng point);
  void setTimeWarp(double warp);
  void setEscalation(Duration interval);
  void setAutopilot(bool on);
  void setHoldBack(bool on);
  void setBotSpeed(BotSpeed speed);
  void setDriveMode(bool on);

  /// The server has just deleted the demo accounts' requests. Drop what the app
  /// still holds about them (the open request), or the next SOS would open a
  /// request that no longer exists.
  void dataWasReset();

  /// Saves crash detection as on with the Demo preset. Returns an error text.
  Future<String?> enableCrashDemo();
}

/// What `prepare` did.
class ScenePrepared {
  const ScenePrepared({
    required this.scene,
    this.reset,
    this.warning,
    this.took = Duration.zero,
  });

  final DemoScene scene;

  /// What the reset removed; null if no reset was possible.
  final DemoResetResult? reset;

  /// Something the presenter should know (for example: not an admin, so the
  /// reset was skipped), or null.
  final String? warning;
  final Duration took;
}

/// Puts the app in the state a scene starts from: reset the data, then set the
/// environment. Running it twice in a row gives the same state both times.
class SceneRunner {
  SceneRunner({
    required this.repo,
    required this.env,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DemoRepository repo;
  final DirectorEnvironment env;
  final DateTime Function() _clock;

  Future<ScenePrepared> prepare(DemoScene scene) async {
    final t0 = _clock();
    String? warning;
    DemoResetResult? reset;

    final result = await repo.reset();
    switch (result) {
      case Ok(:final value):
        reset = value;
        env.dataWasReset();
      case Err(:final failure):
        warning = 'Data was not reset: ${failure.message}';
    }

    env
      ..setPosition(scene.point)
      ..setTimeWarp(scene.timeWarp)
      ..setEscalation(scene.escalation)
      ..setHoldBack(scene.holdBack)
      ..setBotSpeed(scene.speed)
      ..setAutopilot(scene.autopilot)
      ..setDriveMode(scene.crashDemo);

    if (scene.crashDemo) {
      final problem = await env.enableCrashDemo();
      if (problem != null) {
        warning = [?warning, 'Crash detection: $problem'].join(' ');
      }
    }

    return ScenePrepared(
      scene: scene,
      reset: reset,
      warning: warning,
      took: _clock().difference(t0),
    );
  }
}
