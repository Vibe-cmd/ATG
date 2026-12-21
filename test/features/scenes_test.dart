import 'package:atg/core/data/pune_areas.dart';
import 'package:atg/core/models/demo.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/features/demo/domain/scenes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../helpers/fake_demo.dart';

/// Records what a scene set.
class RecordingEnv implements DirectorEnvironment {
  LatLng? position;
  double? warp;
  Duration? escalation;
  bool? autopilot;
  bool? holdBack;
  BotSpeed? speed;
  bool? drive;
  int crashSaves = 0;
  int dataResets = 0;
  String? crashProblem;
  final order = <String>[];

  @override
  void setPosition(LatLng p) {
    position = p;
    order.add('position');
  }

  @override
  void setTimeWarp(double w) {
    warp = w;
    order.add('warp');
  }

  @override
  void setEscalation(Duration d) {
    escalation = d;
    order.add('escalation');
  }

  @override
  void setAutopilot(bool on) {
    autopilot = on;
    order.add('autopilot');
  }

  @override
  void setHoldBack(bool on) {
    holdBack = on;
    order.add('holdBack');
  }

  @override
  void setBotSpeed(BotSpeed s) {
    speed = s;
    order.add('speed');
  }

  @override
  void setDriveMode(bool on) {
    drive = on;
    order.add('drive');
  }

  @override
  void dataWasReset() {
    dataResets++;
    order.add('dataReset');
  }

  @override
  Future<String?> enableCrashDemo() async {
    crashSaves++;
    return crashProblem;
  }

  /// The whole state as one comparable value.
  Map<String, Object?> get state => {
    'position': position,
    'warp': warp,
    'escalation': escalation,
    'autopilot': autopilot,
    'holdBack': holdBack,
    'speed': speed,
    'drive': drive,
  };
}

void main() {
  group('the five scenes', () {
    test('there are exactly five, in the order of the build plan', () {
      expect(demoScenes.map((s) => s.title), [
        'Flat tyre on Baner Road',
        'Nobody accepts',
        'Crash on the road',
        'Out of fuel',
        'Mechanic onboarding',
      ]);
      expect([for (final s in demoScenes) s.number], [1, 2, 3, 4, 5]);
    });

    test('each has narration, tap steps and a known place', () {
      for (final s in demoScenes) {
        expect(s.narration.length, greaterThan(40), reason: s.title);
        expect(s.steps.length, greaterThanOrEqualTo(4), reason: s.title);
        expect(s.pitch, isNotEmpty, reason: s.title);
        expect(puneAreas.any((a) => a.name == s.area), isTrue, reason: s.title);
        expect(s.point, isA<LatLng>());
      }
    });

    test('only "nobody accepts" holds the bot back', () {
      expect(
        [
          for (final s in demoScenes)
            if (s.holdBack) s.key,
        ],
        [SceneKey.nobodyAccepts],
      );
    });

    test('only the crash scene turns crash detection on', () {
      expect(
        [
          for (final s in demoScenes)
            if (s.crashDemo) s.key,
        ],
        [SceneKey.crash],
      );
    });

    test('onboarding has no bot: a human approves, nobody accepts jobs', () {
      final s = demoScenes.firstWhere((s) => s.key == SceneKey.onboarding);
      expect(s.autopilot, isFalse);
    });

    test('"nobody accepts" widens the search quickly enough to show', () {
      final s = demoScenes.firstWhere((s) => s.key == SceneKey.nobodyAccepts);
      expect(s.escalation, lessThanOrEqualTo(const Duration(seconds: 10)));
    });

    test('flat tyre is on Baner Road, the default demo position', () {
      expect(demoScenes.first.point, defaultPunePosition);
    });
  });

  group('SceneRunner', () {
    for (final scene in demoScenes) {
      test(
        '${scene.title}: prepared twice in a row gives the same state',
        () async {
          final repo = FakeDemoRepository();
          final env = RecordingEnv();
          final runner = SceneRunner(repo: repo, env: env);

          final first = await runner.prepare(scene);
          final stateAfterFirst = Map<String, Object?>.of(env.state);
          // The first run changed things, as the presenter would have.
          env
            ..position = const LatLng(0, 0)
            ..warp = 99
            ..autopilot = !(scene.autopilot)
            ..holdBack = !scene.holdBack
            ..drive = !scene.crashDemo;
          final second = await runner.prepare(scene);

          expect(env.state, stateAfterFirst, reason: 'run 2 must match run 1');
          expect(repo.resets, 2, reason: 'each run resets the data');
          expect(first.reset, isNotNull);
          expect(second.reset, isNotNull);
          expect(first.warning, isNull);
          expect(second.warning, isNull);
          expect(env.crashSaves, scene.crashDemo ? 2 : 0);
        },
      );
    }

    test('the app is told the server data is gone, right after the reset', () async {
      // The server deleted the requests; the app must drop the open request it
      // still holds, or the next SOS opens a request that no longer exists.
      final env = RecordingEnv();
      await SceneRunner(
        repo: FakeDemoRepository(),
        env: env,
      ).prepare(demoScenes.first);
      expect(env.dataResets, 1);
      expect(env.order.first, 'dataReset');
    });

    test('a refused reset does not claim the data is gone', () async {
      final repo = FakeDemoRepository()
        ..resetFailure = const Failure(
          FailureKind.permission,
          'Only an admin can reset the demo.',
        );
      final env = RecordingEnv();
      await SceneRunner(repo: repo, env: env).prepare(demoScenes.first);
      expect(env.dataResets, 0);
    });

    test('the data is reset before the environment is set', () async {
      final repo = FakeDemoRepository();
      final env = RecordingEnv();
      var resetBefore = false;
      final runner = SceneRunner(repo: repo, env: env);
      final scene = demoScenes.first;
      repo.status = 'completed'; // left over from a previous run
      final done = runner.prepare(scene);
      resetBefore = env.order.isEmpty; // nothing is set until reset returns
      await done;
      expect(resetBefore, isTrue);
      expect(repo.status, 'searching', reason: 'reset put the job back');
      expect(env.order.take(2), ['dataReset', 'position']);
    });

    test(
      'settings are applied even when the reset is refused (not an admin)',
      () async {
        final repo = FakeDemoRepository()
          ..resetFailure = const Failure(
            FailureKind.permission,
            'Only an admin can reset the demo.',
          );
        final env = RecordingEnv();
        final done = await SceneRunner(
          repo: repo,
          env: env,
        ).prepare(demoScenes[1]);
        expect(done.reset, isNull);
        expect(done.warning, contains('Only an admin can reset the demo.'));
        expect(env.holdBack, isTrue);
        expect(env.escalation, const Duration(seconds: 10));
      },
    );

    test('a crash-detection save error is reported, not hidden', () async {
      final env = RecordingEnv()..crashProblem = 'No connection.';
      final done = await SceneRunner(
        repo: FakeDemoRepository(),
        env: env,
      ).prepare(demoScenes[2]);
      expect(done.warning, contains('No connection.'));
      expect(env.drive, isTrue);
    });

    test(
      'all five scenes back to back, twice, never carry state over',
      () async {
        final repo = FakeDemoRepository();
        final env = RecordingEnv();
        final runner = SceneRunner(repo: repo, env: env);
        final seen = <SceneKey, Map<String, Object?>>{};
        for (var lap = 0; lap < 2; lap++) {
          for (final scene in demoScenes) {
            await runner.prepare(scene);
            final now = Map<String, Object?>.of(env.state);
            if (lap == 0) {
              seen[scene.key] = now;
            } else {
              expect(now, seen[scene.key], reason: '${scene.title} lap 2');
            }
          }
        }
        expect(repo.resets, 10);
      },
    );

    test('time is measured with the clock it was given', () async {
      var t = DateTime.utc(2026, 12, 17, 12);
      final runner = SceneRunner(
        repo: FakeDemoRepository(),
        env: RecordingEnv(),
        clock: () {
          final now = t;
          t = t.add(const Duration(seconds: 3));
          return now;
        },
      );
      final done = await runner.prepare(demoScenes.first);
      expect(done.took, const Duration(seconds: 3));
    });
  });

  test('demo accounts: emails come from the domain in the config', () {
    expect(
      DemoAccount.client.email('atg-demo.test'),
      'demo_client@atg-demo.test',
    );
    expect(
      {for (final a in DemoAccount.values) a.phone}.length,
      DemoAccount.values.length,
      reason: 'each fictional number is different',
    );
    for (final a in DemoAccount.values) {
      expect(a.phone, startsWith('+9190000'), reason: 'invented range only');
    }
  });
}
