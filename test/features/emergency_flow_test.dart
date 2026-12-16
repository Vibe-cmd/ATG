import 'package:atg/core/models/emergency.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/core/widgets/glass/glass.dart' show PrimaryCta;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:latlong2/latlong.dart';

import '../helpers/app_harness.dart';
import 'phase3_flow_test.dart' show clientHarness, containerOf, go;

void main() {
  group('emergency screen', () {
    testWidgets('shows the five numbers from the master list', (tester) async {
      await clientHarness(tester);
      await go(tester, '/emergency');
      for (final n in ['108', '112', '100', '101', '1033']) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      expect(find.text('Ambulance'), findsOneWidget);
      expect(find.text('Highway helpline (NHAI)'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'Ambulance shows the fake call sheet, logs an event, dials nothing real',
      (tester) async {
        final h = await clientHarness(tester);
        await go(tester, '/emergency');
        await tester.tap(find.text('108'));
        await AppHarness.settle(tester);

        // The demo dialer recorded the call: nothing reaches a phone.
        final dialer = containerOf(tester).read(demoDialerProvider);
        expect(dialer.history.single.number, '108');
        expect(dialer.history.single.label, 'Ambulance');
        // The demo profile always uses the demo dialer (CLAUDE.md safety rule).
        expect(containerOf(tester).read(dialerServiceProvider), same(dialer));

        // One event, with where the user was.
        expect(h.emergencyRepo.events, hasLength(1));
        expect(h.emergencyRepo.events.single.kind, EmergencyKind.ambulance);
        expect(
          h.emergencyRepo.events.single.position,
          const LatLng(18.5590, 73.7868),
        );
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('112 logs the general kind', (tester) async {
      final h = await clientHarness(tester);
      await go(tester, '/emergency');
      await tester.tap(find.text('112'));
      await AppHarness.settle(tester);
      expect(h.emergencyRepo.events.single.kind, EmergencyKind.general);
      await AppHarness.unmount(tester);
    });

    testWidgets('a failure to save the event never stops the call', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      h.emergencyRepo.logFailure = const Failure(
        FailureKind.network,
        'offline',
      );
      await go(tester, '/emergency');
      await tester.tap(find.text('100'));
      await AppHarness.settle(tester);
      expect(
        containerOf(tester).read(demoDialerProvider).history.single.number,
        '100',
      );
      expect(h.emergencyRepo.events, isEmpty);
      await AppHarness.unmount(tester);
    });

    testWidgets('the built-in numbers appear when the list cannot be read', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      h.emergencyRepo.numbersFailure = const Failure(
        FailureKind.network,
        'offline',
      );
      await go(tester, '/emergency');
      expect(find.text('108'), findsOneWidget);
      expect(find.text('1033'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an admin edit to a number reaches the tile', (tester) async {
      final h = await clientHarness(tester);
      await h.emergencyRepo.setNumber(
        EmergencyKind.highwayHelpline,
        label: 'Highway helpline',
        number: '1073',
      );
      await go(tester, '/emergency');
      expect(find.text('1073'), findsOneWidget);
      expect(find.text('1033'), findsNothing);
      await tester.tap(find.text('1073'));
      await AppHarness.settle(tester);
      expect(
        containerOf(tester).read(demoDialerProvider).history.single.number,
        '1073',
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('the nearest hospital is shown, with a route on request', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/emergency');
      await tester.scrollUntilVisible(
        find.text('NEAREST HOSPITAL'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Test Hospital Near'), findsOneWidget);
      expect(find.text('Test Hospital Far'), findsNothing);
      expect(find.textContaining('away'), findsOneWidget);

      await tester.tap(find.text('Show route'));
      await AppHarness.settle(tester);
      expect(find.text('Hide map'), findsOneWidget);
      expect(find.textContaining('by road'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the chatbot smoke path ends on the emergency screen', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/chatbot?start=wont_start');
      await tester.tap(find.text('Smoke or burning smell'));
      await AppHarness.settle(tester);
      // The choice, then the button the end of the branch offers.
      await tester.tap(find.text('Open emergency numbers'));
      await AppHarness.settle(tester);
      await tester.tap(find.byType(PrimaryCta));
      await AppHarness.settle(tester);
      expect(find.text('NEAREST HOSPITAL'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });
}
