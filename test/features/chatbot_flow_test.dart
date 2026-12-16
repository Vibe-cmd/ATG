import 'package:atg/core/models/request_models.dart';
import 'package:atg/features/chatbot/domain/chatbot_flows.dart';
import 'package:atg/features/chatbot/providers/chatbot_providers.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_harness.dart';
import '../helpers/ui.dart' show scrollTo;
import 'phase3_flow_test.dart' show clientHarness, go;

void main() {
  testWidgets('the flows file is bundled with the app', (tester) async {
    final source = await tester.runAsync(
      () => rootBundle.loadString(chatbotAsset),
    );
    expect(ChatbotFlows.parse(source!).flows, hasLength(5));
  });

  group('chatbot on Home and the full screen', () {
    testWidgets('Home shows the five starts read from the flows file', (
      tester,
    ) async {
      await clientHarness(tester);
      for (final label in [
        'Won’t start',
        'Flat tyre',
        'Out of fuel',
        'Accident',
        'Warning light',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      await AppHarness.unmount(tester);
    });

    testWidgets('a Home reply opens the chat inside that flow', (tester) async {
      await clientHarness(tester);
      await tester.tap(find.text('Won’t start').first);
      await AppHarness.settle(tester);
      expect(find.text('ATG assistant'), findsOneWidget);
      expect(
        find.text('What happens when you turn the key or press Start?'),
        findsOneWidget,
      );
      expect(find.text('Clicks, no crank'), findsOneWidget);
      expect(
        find.textContaining('does not replace professional help'),
        findsOneWidget,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('Clicks, no crank ends in a request that says dead battery', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await tester.tap(find.text('Won’t start').first);
      await AppHarness.settle(tester);
      await tester.tap(find.text('Clicks, no crank'));
      await AppHarness.settle(tester);

      // The summary shows what the mechanics will see.
      expect(find.text('WHAT MECHANICS WILL SEE'), findsOneWidget);
      expect(find.text('Likely dead battery'), findsOneWidget);

      await tester.tap(find.text('Find a mechanic'));
      await AppHarness.settle(tester);
      // The builder is prefilled from the note.
      expect(find.text('FROM THE ASSISTANT'), findsOneWidget);
      expect(find.text('Likely dead battery'), findsOneWidget);
      await scrollTo(tester, '₹400–700');
      expect(find.text('₹400–700'), findsOneWidget);

      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);

      final sent = h.requestRepo.allRequests.single;
      expect(sent.problem, Problem.deadBattery);
      expect(sent.triage['likely_cause'], 'Likely dead battery');
      expect(sent.triage['source'], 'chatbot');
      await AppHarness.unmount(tester);
    });

    testWidgets('the mechanic card carries the triage as chips', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await go(tester, '/chatbot?start=wont_start');
      await tester.tap(find.text('Clicks, no crank'));
      await AppHarness.settle(tester);
      await tester.tap(find.text('Find a mechanic'));
      await AppHarness.settle(tester);
      await scrollTo(tester, '₹400–700');
      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);

      final mechanicId = h.nearbyRepo.mechanics.first.userId;
      final cards = await h.requestRepo.watchPendingCards(mechanicId).first;
      expect(cards.single.card.triageChips, [
        'Likely dead battery',
        'Clicks, engine will not turn',
      ]);
      await AppHarness.unmount(tester);
    });

    testWidgets('Start over returns to the greeting', (tester) async {
      await clientHarness(tester);
      await go(tester, '/chatbot?start=flat_tyre');
      expect(
        find.text('Are you stopped somewhere safe, off the road?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Start over'));
      await AppHarness.settle(tester);
      expect(find.text('What’s happening with the car?'), findsOneWidget);
      expect(find.text('Start over'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('steps are listed and still offer a mechanic', (tester) async {
      await clientHarness(tester);
      await go(tester, '/chatbot?start=flat_tyre');
      await tester.tap(find.text('Yes, I’m safe'));
      await AppHarness.settle(tester);
      await tester.tap(find.text('Flat, but looks whole'));
      await AppHarness.settle(tester);
      await tester.tap(find.text('Yes, both'));
      await AppHarness.settle(tester);
      expect(find.textContaining('Loosen the wheel nuts'), findsOneWidget);
      expect(find.text('I still want a mechanic'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });
}
