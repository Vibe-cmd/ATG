import 'package:atg/core/models/crash.dart';
import 'package:atg/core/models/emergency.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/core/services/crash_providers.dart';
import 'package:atg/features/crash/screens/crash_countdown_screen.dart';
import 'package:atg/features/crash/screens/crash_settings_screen.dart';
import 'package:atg/features/home/screens/home_screen.dart';
import 'package:atg/core/router/app_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/ui.dart' show scrollTo, tapText;

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

/// A signed-in client who has a trusted contact, with crash detection saved as
/// on and the demo preset (no driving gate, 2 s stillness, 10 s countdown).
Future<AppHarness> crashHarness(
  WidgetTester tester, {
  CrashSettings? saved,
  bool withContact = true,
}) async {
  final h = AppHarness();
  final id = h.backend.addAccount(
    email: 'aarav@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Aarav Shah',
    phone: '+919876504521',
  );
  h.backend.currentUserId = id;
  if (withContact) {
    h.backend.profiles[id] = h.backend.profiles[id]!.copyWith(
      emergencyContactName: 'Meera',
      emergencyContactPhone: '+91 90000 00200',
    );
  }
  h.crashRepo.stored =
      saved ??
      CrashSettings.defaults
          .withPreset(CrashPreset.demo)
          .copyWith(enabled: true);
  await h.pump(tester);
  return h;
}

void main() {
  group('Drive mode on Home', () {
    testWidgets('the tile turns Drive mode on and off', (tester) async {
      await crashHarness(tester);
      expect(find.text('Off'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      expect(containerOf(tester).read(driveModeProvider), isTrue);
      expect(find.text('On'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      expect(containerOf(tester).read(driveModeProvider), isFalse);
      await AppHarness.unmount(tester);
    });

    testWidgets('with crash detection off the tile opens the settings', (
      tester,
    ) async {
      await crashHarness(tester, saved: CrashSettings.defaults);
      expect(find.text('Set up'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      expect(find.byType(CrashSettingsScreen), findsOneWidget);
      expect(containerOf(tester).read(driveModeProvider), isFalse);
      await AppHarness.unmount(tester);
    });
  });

  group('crash settings screen', () {
    testWidgets('shows the saved numbers and a save button that is off', (
      tester,
    ) async {
      await crashHarness(tester);
      containerOf(tester).read(routerProvider).push('/settings/crash');
      await AppHarness.settle(tester);
      expect(find.text('Crash detection'), findsWidgets);
      expect(find.text('2.0 g'), findsOneWidget);
      await scrollTo(tester, 'Saved');
      expect(find.text('Saved'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('a preset fills the numbers and Save persists them', (
      tester,
    ) async {
      final h = await crashHarness(tester);
      containerOf(tester).read(routerProvider).push('/settings/crash');
      await AppHarness.settle(tester);
      await scrollTo(tester, 'High');
      await tester.tap(find.byKey(const ValueKey('preset-high')));
      await AppHarness.settle(tester);
      expect(find.text('3.0 g'), findsOneWidget);
      await tapText(tester, 'Save settings');
      expect(h.crashRepo.stored!.preset, CrashPreset.high);
      expect(h.crashRepo.stored!.thresholdG, 3.0);
      expect(h.crashRepo.saves, 1);
      expect(find.textContaining('Saved.'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('moving a number away from its preset makes it Custom', (
      tester,
    ) async {
      final h = await crashHarness(tester);
      containerOf(tester).read(routerProvider).push('/settings/crash');
      await AppHarness.settle(tester);
      final slider = find.byKey(const ValueKey('stillness'));
      await tester.scrollUntilVisible(
        slider,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(slider);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.drag(slider, const Offset(120, 0));
      await AppHarness.settle(tester);
      await tapText(tester, 'Save settings');
      expect(h.crashRepo.stored!.preset, CrashPreset.custom);
      expect(h.crashRepo.stored!.stillnessSeconds, greaterThan(2));
      await AppHarness.unmount(tester);
    });

    testWidgets('a failed save keeps the screen and says why', (tester) async {
      final h = await crashHarness(tester);
      h.crashRepo.saveFailure = const Failure(
        FailureKind.network,
        'No connection. Try again.',
      );
      containerOf(tester).read(routerProvider).push('/settings/crash');
      await AppHarness.settle(tester);
      await scrollTo(tester, 'High');
      await tester.tap(find.byKey(const ValueKey('preset-high')));
      await AppHarness.settle(tester);
      await tapText(tester, 'Save settings');
      expect(find.text('No connection. Try again.'), findsOneWidget);
      expect(h.crashRepo.saves, 0);
      await AppHarness.unmount(tester);
    });

    testWidgets('test mode runs the detector and sends nothing', (
      tester,
    ) async {
      final h = await crashHarness(tester);
      containerOf(tester).read(routerProvider).push('/settings/crash');
      await AppHarness.settle(tester);
      await tapText(tester, 'Test mode');
      await tester.tap(find.byType(Switch).last);
      await AppHarness.settle(tester);
      h.impactSensor.impact(restFor: const Duration(seconds: 8));
      await h.advanceCrashClock(tester, 3.5);
      expect(find.byType(CrashCountdownScreen), findsOneWidget);
      expect(find.text('Test run: nothing will be sent'), findsOneWidget);
      await h.advanceCrashClock(tester, 11);
      expect(find.text('Test finished'), findsOneWidget);
      expect(h.requestRepo.allRequests, isEmpty);
      expect(h.backend.sms, isEmpty);
      expect(h.emergencyRepo.events, isEmpty);
      expect(h.crashRepo.events.single.outcome, CrashOutcome.test);
      await AppHarness.unmount(tester);
    });
  });

  group('the countdown', () {
    testWidgets('a hard hit then stillness opens it, and Cancel stops it', (
      tester,
    ) async {
      final h = await crashHarness(tester);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      h.impactSensor.impact(restFor: const Duration(seconds: 15));
      await h.advanceCrashClock(tester, 4);
      expect(find.byType(CrashCountdownScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('countdown-number')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('crash-cancel')));
      await AppHarness.settle(tester);
      expect(find.text('Cancelled'), findsOneWidget);
      await h.advanceCrashClock(tester, 12);
      expect(h.requestRepo.allRequests, isEmpty);
      expect(h.backend.sms, isEmpty);
      expect(h.crashRepo.events.single.outcome, CrashOutcome.cancelled);
      await tester.tap(find.text('Done'));
      await AppHarness.settle(tester);
      expect(find.byType(CrashCountdownScreen), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('waiting it out sends the SOS, the SMS and the logs', (
      tester,
    ) async {
      final h = await crashHarness(tester);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      h.impactSensor.impact(restFor: const Duration(seconds: 20));
      await h.advanceCrashClock(tester, 4);
      expect(find.byType(CrashCountdownScreen), findsOneWidget);
      await h.advanceCrashClock(tester, 11);
      await AppHarness.settle(tester);
      expect(find.text('SOS sent'), findsOneWidget);

      final request = h.requestRepo.allRequests.single;
      expect(request.problem, Problem.accident);
      expect(request.triage['source'], 'crash_detect');

      final sms = h.backend.sms.single;
      expect(sms.toPhone, '+91 90000 00200');
      expect(sms.body, contains('crash'));
      expect(sms.body, contains('maps'));

      expect(h.emergencyRepo.events.single.kind, EmergencyKind.crash);
      expect(h.emergencyRepo.events.single.source, EmergencySource.crashDetect);
      expect(h.crashRepo.events.single.outcome, CrashOutcome.sosSent);
      expect(h.crashRepo.events.single.requestId, request.id);

      await tester.tap(find.text('Open my request'));
      await AppHarness.settle(tester);
      expect(find.byType(CrashCountdownScreen), findsNothing);
      expect(find.byType(HomeScreen), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('a drop with no stillness never opens it', (tester) async {
      final h = await crashHarness(tester);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      h.impactSensor
        ..emit(6.0)
        ..emit(3.0);
      for (var i = 0; i < 40; i++) {
        h.impactSensor.emit(i.isEven ? 2.4 : 0.2);
        await h.advanceCrashClock(tester, 0.1);
      }
      await h.advanceCrashClock(tester, 15);
      expect(find.byType(CrashCountdownScreen), findsNothing);
      expect(h.requestRepo.allRequests, isEmpty);
      await AppHarness.unmount(tester);
    });

    testWidgets('nothing happens while Drive mode is off', (tester) async {
      final h = await crashHarness(tester);
      h.impactSensor.impact(restFor: const Duration(seconds: 15));
      await h.advanceCrashClock(tester, 16);
      expect(find.byType(CrashCountdownScreen), findsNothing);
      expect(h.requestRepo.allRequests, isEmpty);
      await AppHarness.unmount(tester);
    });

    testWidgets('no trusted contact: the SOS goes, the SMS says why not', (
      tester,
    ) async {
      final h = await crashHarness(tester, withContact: false);
      await tester.tap(find.byKey(const ValueKey('drive-mode')));
      await AppHarness.settle(tester);
      h.impactSensor.impact(restFor: const Duration(seconds: 20));
      await h.advanceCrashClock(tester, 16);
      await AppHarness.settle(tester);
      expect(h.requestRepo.allRequests, hasLength(1));
      expect(h.backend.sms, isEmpty);
      expect(find.textContaining('No trusted contact'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('a normal SOS also alerts the contact', () {
    testWidgets('when the setting is on', (tester) async {
      final h = await crashHarness(tester);
      // The SOS route sends by itself once it knows there is no open request.
      containerOf(tester).read(routerProvider).push('/request/new?sos=1');
      await AppHarness.settle(tester);
      expect(h.requestRepo.allRequests, hasLength(1));
      expect(h.backend.sms.single.toPhone, '+91 90000 00200');
      await AppHarness.unmount(tester);
    });
  });
}
