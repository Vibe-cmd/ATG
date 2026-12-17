import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/crash.dart';
import 'package:atg/core/models/demo.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/crash_providers.dart';
import 'package:atg/core/services/payment_service.dart' show PayMethod;
import 'package:atg/core/services/job_providers.dart';
import 'package:atg/core/services/mover_service.dart';
import 'package:atg/core/services/request_providers.dart';
import 'package:atg/core/router/app_router.dart';
import 'package:atg/core/router/app_routes.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/features/crash/screens/crash_countdown_screen.dart';
import 'package:atg/features/demo/domain/bot_engine.dart';
import 'package:atg/features/demo/domain/scenes.dart';
import 'package:atg/features/demo/providers/director_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/fake_demo.dart';
import '../helpers/ui.dart' show scrollTo, tapText;

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

/// A signed-in presenter: a client and an admin.
Future<AppHarness> director(
  WidgetTester tester, {
  String demoPassword = '',
  List<Override> extra = const [],
  AppHarness? harness,
}) async {
  final h = harness ?? AppHarness();
  final id = h.backend.addAccount(
    email: 'presenter@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Presenter',
    phone: '+919000000104',
    roles: [AppRole.client, AppRole.admin],
  );
  h.backend.currentUserId = id;
  h.demoPassword = demoPassword;
  h.extraOverrides = extra;
  await h.pump(tester);
  containerOf(tester).read(routerProvider).push('/demo');
  await AppHarness.settle(tester);
  return h;
}

Future<void> scrollToFinder(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> scrollToKey(WidgetTester tester, Key key) async {
  final target = find.byKey(key);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 300));
}

class InstantMover implements MoverService {
  @override
  Stream<MoverFix> follow(
    List<LatLng> route, {
    required double speedKmh,
    double Function()? timeWarp,
  }) => Stream.value(
    MoverFix(
      point: route.last,
      traveledKm: 1,
      remainingKm: 0,
      speedKmh: speedKmh,
      done: true,
    ),
  );
}

Future<void> run(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 10).round(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('scenes in the Director', () {
    testWidgets('all five scenes are listed, with the checklist one tap away', (
      tester,
    ) async {
      await director(tester);
      expect(find.text('Demo Director'), findsOneWidget);
      expect(find.text('Presenter checklist'), findsOneWidget);
      for (final scene in demoScenes) {
        await scrollToKey(tester, ValueKey('scene-${scene.number}'));
        expect(find.text(scene.title), findsOneWidget);
      }
      await AppHarness.unmount(tester);
    });

    testWidgets('a scene opens to show what to say and what to tap', (
      tester,
    ) async {
      await director(tester);
      await scrollTo(tester, 'Nobody accepts');
      await tester.tap(find.text('Nobody accepts'));
      await AppHarness.settle(tester);
      expect(find.text('SAY'), findsOneWidget);
      expect(find.text('TAP'), findsOneWidget);
      expect(find.textContaining('Watch the search widen'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('Prepare resets the data and sets the scene up', (
      tester,
    ) async {
      final h = await director(tester);
      await tapText(tester, 'Prepare scene 2');
      expect((h.demoRepo as FakeDemoRepository).resets, 1);
      final c = containerOf(tester);
      expect(c.read(holdBackProvider), isTrue);
      expect(c.read(autopilotProvider), isTrue);
      expect(c.read(escalationIntervalProvider), const Duration(seconds: 10));
      expect(c.read(activeSceneProvider), SceneKey.nobodyAccepts);
      expect(find.textContaining('Scene 2 is ready'), findsOneWidget);
      expect(find.textContaining('removed 1 items'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the same scene twice in a row gives the same setup', (
      tester,
    ) async {
      final h = await director(tester);
      final c = containerOf(tester);
      await tapText(tester, 'Prepare scene 1');
      final first = (
        c.read(holdBackProvider),
        c.read(timeWarpProvider),
        c.read(escalationIntervalProvider),
        c.read(autopilotProvider),
      );
      // Mess it up, as a live demo would.
      c.read(holdBackProvider.notifier).set(true);
      c.read(timeWarpProvider.notifier).set(10);
      c.read(autopilotProvider.notifier).set(false);
      await tapText(tester, 'Prepare scene 1');
      expect((
        c.read(holdBackProvider),
        c.read(timeWarpProvider),
        c.read(escalationIntervalProvider),
        c.read(autopilotProvider),
      ), first);
      expect((h.demoRepo as FakeDemoRepository).resets, 2);
      await AppHarness.unmount(tester);
    });

    testWidgets('scene 3 turns on crash detection with the Demo preset', (
      tester,
    ) async {
      final h = await director(tester);
      await tapText(tester, 'Prepare scene 3');
      expect(h.crashRepo.stored!.enabled, isTrue);
      expect(h.crashRepo.stored!.preset, CrashPreset.demo);
      expect(containerOf(tester).read(driveModeProvider), isTrue);
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'a refused reset is said out loud, and the scene still sets up',
      (tester) async {
        final h = AppHarness();
        (h.demoRepo as FakeDemoRepository).resetFailure = const Failure(
          FailureKind.permission,
          'Only an admin can reset the demo.',
        );
        await director(tester, harness: h);
        await tapText(tester, 'Prepare scene 2');
        expect(
          find.textContaining('Only an admin can reset the demo.'),
          findsOneWidget,
        );
        expect(containerOf(tester).read(holdBackProvider), isTrue);
        await AppHarness.unmount(tester);
      },
    );
  });

  group('bot, triggers and data', () {
    testWidgets('Bot mode and the speed chips change the plan', (tester) async {
      await director(tester);
      await scrollToKey(tester, const ValueKey('autopilot'));
      await tester.tap(find.byKey(const ValueKey('autopilot')));
      await AppHarness.settle(tester);
      final c = containerOf(tester);
      expect(c.read(autopilotProvider), isTrue);
      await tester.tap(find.byKey(const ValueKey('speed-fast')));
      await AppHarness.settle(tester);
      expect(c.read(botSpeedProvider), BotSpeed.fast);
      expect(c.read(botPlanProvider).stepDelay, BotPlan.fast.stepDelay);
      await AppHarness.unmount(tester);
    });

    testWidgets('Force no-accept makes the next plan hold back', (
      tester,
    ) async {
      await director(tester);
      await scrollToKey(tester, const ValueKey('hold-back'));
      await tester.tap(find.byKey(const ValueKey('hold-back')));
      await AppHarness.settle(tester);
      expect(containerOf(tester).read(botPlanProvider).holdBack, isTrue);
      await AppHarness.unmount(tester);
    });

    testWidgets('Fake SMS adds a text to the inbox', (tester) async {
      final h = await director(tester);
      await tapText(tester, 'Fake SMS');
      expect(h.backend.sms, hasLength(1));
      expect(h.backend.sms.single.body, contains('4 minutes away'));
      expect(find.text('A text arrived in the SMS inbox.'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('Simulate impact starts the crash countdown', (tester) async {
      final h = AppHarness();
      h.crashRepo.stored = CrashSettings.defaults
          .withPreset(CrashPreset.demo)
          .copyWith(enabled: true);
      await director(tester, harness: h);
      containerOf(tester).read(driveModeProvider.notifier).set(true);
      await AppHarness.settle(tester);
      await tapText(tester, 'Simulate impact');
      await h.advanceCrashClock(tester, 4);
      expect(find.byType(CrashCountdownScreen), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('Reset demo data shows what it removed', (tester) async {
      final h = await director(tester);
      await tapText(tester, 'Reset demo data');
      expect((h.demoRepo as FakeDemoRepository).resets, 1);
      expect(find.textContaining('requests'), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('a reset the server refuses shows the server’s words', (
      tester,
    ) async {
      final h = AppHarness();
      (h.demoRepo as FakeDemoRepository).resetFailure = const Failure(
        FailureKind.permission,
        'Only an admin can reset the demo.',
      );
      await director(tester, harness: h);
      await tapText(tester, 'Reset demo data');
      expect(find.text('Only an admin can reset the demo.'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('Set up demo mechanics reports the bots', (tester) async {
      final h = await director(tester);
      await tapText(tester, 'Set up demo mechanics');
      expect((h.demoRepo as FakeDemoRepository).seeds, 1);
      expect(
        find.textContaining('14 demo mechanics are online'),
        findsOneWidget,
      );
      await AppHarness.unmount(tester);
    });
  });

  group('demo accounts', () {
    testWidgets('without DEMO_PASSWORD the Director says what to set', (
      tester,
    ) async {
      await director(tester);
      await scrollTo(tester, 'Demo Client');
      await tester.tap(find.text('Sign in').first);
      await AppHarness.settle(tester);
      await scrollToFinder(
        tester,
        find.textContaining('DEMO_PASSWORD is not set'),
      );
      expect(find.textContaining('DEMO_PASSWORD is not set'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an existing demo account signs in with the shared password', (
      tester,
    ) async {
      final h = AppHarness();
      final id = h.backend.addAccount(
        email: 'demo_client@example.com',
        password: 'demo-pass-123',
        phoneVerified: true,
        fullName: 'Demo Client',
        phone: '+919000000101',
      );
      await director(tester, demoPassword: 'demo-pass-123', harness: h);
      await scrollTo(tester, 'Demo Client');
      await tester.tap(find.text('Sign in').first);
      await AppHarness.settle(tester);
      expect(h.backend.currentUserId, id);
      await AppHarness.unmount(tester);
    });

    testWidgets('a missing demo account is created on first use', (
      tester,
    ) async {
      final h = await director(tester, demoPassword: 'demo-pass-123');
      final before = h.backend.profiles.length;
      await scrollTo(tester, 'Demo Admin');
      await tester.tap(find.text('Sign in').at(2));
      await AppHarness.settle(tester);
      expect(h.backend.profiles.length, before + 1);
      expect(
        h.backend.profiles[h.backend.currentUserId]!.email,
        'demo_admin@example.com',
      );
      await AppHarness.unmount(tester);
    });
  });

  group('presenter checklist', () {
    testWidgets('some items check themselves, the rest are ticked', (
      tester,
    ) async {
      await director(tester);
      containerOf(tester).read(routerProvider).push('/demo/checklist');
      await AppHarness.settle(tester);
      expect(find.text('Presenter checklist'), findsOneWidget);
      // Demo profile, signed in and verified check themselves.
      expect(find.text('4 of 12'), findsOneWidget);
      final c = containerOf(tester);
      await scrollTo(tester, 'Data reset just now');
      await tester.tap(find.text('Data reset just now'));
      await AppHarness.settle(tester);
      expect(c.read(checklistTicksProvider), {'reset'});
      await tester.tap(find.text('Data reset just now'));
      await AppHarness.settle(tester);
      expect(c.read(checklistTicksProvider), isEmpty);
      await AppHarness.unmount(tester);
    });

    testWidgets('preparing a scene ticks "Data reset just now"', (
      tester,
    ) async {
      await director(tester);
      await tapText(tester, 'Prepare scene 1');
      containerOf(tester).read(routerProvider).push('/demo/checklist');
      await AppHarness.settle(tester);
      expect(find.textContaining('of 12'), findsOneWidget);
      expect(
        containerOf(tester).read(checklistTicksProvider),
        contains('reset'),
      );
      await AppHarness.unmount(tester);
    });
  });

  group('bot mode on one phone', () {
    testWidgets('two whole jobs in a row, the bot plays the mechanic', (
      tester,
    ) async {
      final h = AppHarness();
      final bridged = BridgedDemoRepository(
        h.backend,
        h.requestRepo,
        h.jobRepo,
      );
      h.demoRepo = bridged;
      await director(
        tester,
        harness: h,
        extra: [
          moverServiceProvider.overrideWithValue(InstantMover()),
          botPlanProvider.overrideWithValue(
            const BotPlan(
              acceptDelay: Duration(milliseconds: 300),
              stepDelay: Duration(milliseconds: 100),
              pollEvery: Duration(milliseconds: 100),
              giveUpAfter: Duration(seconds: 60),
            ),
          ),
        ],
      );
      final c = containerOf(tester);
      final me = h.backend.currentUserId!;
      c.read(autopilotProvider.notifier).set(true);

      for (var job = 1; job <= 2; job++) {
        c.read(routerProvider).push('${AppRoutes.newRequest}?sos=1');
        await AppHarness.settle(tester);
        // The bot accepts, drives, arrives, starts and sends its quote.
        await run(tester, 3);
        final quote = h.jobRepo.quotes.where((q) => q.isProposed).single;
        final request = h.requestRepo.allRequests.last;
        expect(request.status, RequestStatus.inService, reason: 'job $job');
        expect(request.mechanicId, isNotNull);
        expect(request.mechanicId, isNot(me));
        expect(c.read(botStatusProvider).step, BotAction.quote);

        // The presenter, as the client, accepts the quote; the bot finishes.
        final answered = await c
            .read(jobRepositoryProvider)
            .respondQuote(quote.id, accept: true);
        expect(answered, isA<Ok<void>>());
        await run(tester, 2);
        expect(bridged.completed, hasLength(job), reason: 'job $job done');
        expect(
          h.requestRepo.requestById(request.id)!.status,
          RequestStatus.completed,
        );
        expect(c.read(botStatusProvider).outcome, BotOutcome.completed);

        // And the client pays and rates, as in scene 1.
        await c
            .read(jobRepositoryProvider)
            .pay(request.id, PayMethod.upi, 'ATG-000001-000$job');
        await c.read(jobRepositoryProvider).submitReview(request.id, 5, null);
        await AppHarness.settle(tester);
        c.read(routerProvider).go('/home');
        await AppHarness.settle(tester);
      }
      expect(
        h.requestRepo.allRequests.where(
          (r) => r.status == RequestStatus.completed,
        ),
        hasLength(2),
      );
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'nobody accepts: the bot holds back and the request keeps searching',
      (tester) async {
        final h = AppHarness();
        final bridged = BridgedDemoRepository(
          h.backend,
          h.requestRepo,
          h.jobRepo,
        );
        h.demoRepo = bridged;
        await director(
          tester,
          harness: h,
          extra: [
            botPlanProvider.overrideWithValue(
              BotPlan.instant.copyWith(holdBack: true),
            ),
          ],
        );
        final c = containerOf(tester);
        c.read(autopilotProvider.notifier).set(true);
        c.read(routerProvider).push('${AppRoutes.newRequest}?sos=1');
        await AppHarness.settle(tester);
        await run(tester, 5);
        expect(bridged.calls, isEmpty);
        expect(
          h.requestRepo.allRequests.single.status,
          RequestStatus.searching,
        );
        expect(c.read(botStatusProvider).outcome, BotOutcome.heldBack);
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('with bot mode off the bot never moves', (tester) async {
      final h = AppHarness();
      final bridged = BridgedDemoRepository(
        h.backend,
        h.requestRepo,
        h.jobRepo,
      );
      h.demoRepo = bridged;
      await director(tester, harness: h);
      final c = containerOf(tester);
      c.read(routerProvider).push('${AppRoutes.newRequest}?sos=1');
      await AppHarness.settle(tester);
      await run(tester, 10);
      expect(bridged.calls, isEmpty);
      expect(h.requestRepo.allRequests.single.status, RequestStatus.searching);
      await AppHarness.unmount(tester);
    });

    testWidgets('turning bot mode off mid-job stops the next step', (
      tester,
    ) async {
      final h = AppHarness();
      final bridged = BridgedDemoRepository(
        h.backend,
        h.requestRepo,
        h.jobRepo,
      );
      h.demoRepo = bridged;
      await director(
        tester,
        harness: h,
        extra: [
          moverServiceProvider.overrideWithValue(InstantMover()),
          botPlanProvider.overrideWithValue(
            const BotPlan(
              acceptDelay: Duration(milliseconds: 300),
              stepDelay: Duration(seconds: 2),
            ),
          ),
        ],
      );
      final c = containerOf(tester);
      c.read(autopilotProvider.notifier).set(true);
      c.read(routerProvider).push('${AppRoutes.newRequest}?sos=1');
      await AppHarness.settle(tester);
      await run(tester, 1.5);
      expect(bridged.calls, contains(BotAction.accept));
      c.read(autopilotProvider.notifier).set(false);
      await run(tester, 10);
      expect(bridged.calls.contains(BotAction.start), isFalse);
      expect(c.read(botStatusProvider).text, 'Idle');
      await AppHarness.unmount(tester);
    });
  });
}
