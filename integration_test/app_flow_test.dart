// Integration tests that run the whole app on a device or emulator.
//
// They use the same in-memory fake backend as the widget tests (no network),
// but run on the real engine: real fonts and assets, real frame timing, real
// timers. Two flows: the happy path (SOS to payment and review) and the
// escalation path (nobody answers: widen, widen, offer, cancel).
//
//   flutter test integration_test --dart-define-from-file=env/dev.json -d <device>
import 'package:atg/app.dart';
import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/models/nearby_mechanic.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/request_providers.dart';
import 'package:atg/core/widgets/glass/glass.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../test/features/phase3_flow_test.dart' show mechanicHarness;
import '../test/helpers/app_harness.dart';

/// Pumps real time in steps so timers and animations run as they would on a
/// phone. The unit-test harness resizes the view, which a device must not do.
Future<void> settle(WidgetTester tester, [int steps = 12]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> start(WidgetTester tester, AppHarness h) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: h.overrides,
      child: const AtgApp(),
    ),
  );
  await settle(tester, 20);
  addTearDown(h.impactSensor.dispose);
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AtgApp)));

Future<void> holdSos(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(SosButton)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1700));
  await gesture.up();
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(target);
  await settle(tester);
}

/// Runs [body] as another signed-in user, then restores who was signed in.
Future<T> asUser<T>(AppHarness h, String id, Future<T> Function() body) async {
  final was = h.backend.currentUserId;
  h.backend.currentUserId = id;
  try {
    return await body();
  } finally {
    h.backend.currentUserId = was;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('happy path: SOS, accept, arrive, quote, pay, review', (
    tester,
  ) async {
    final h = mechanicHarness(clientId: 'x');
    final client = h.backend.idsByEmail['aarav@example.com']!;
    final mech = h.backend.idsByEmail['rahul@example.com']!;
    h.backend.currentUserId = client;
    await start(tester, h);

    // Home shows the SOS button; one long press broadcasts the request.
    expect(find.byType(SosButton), findsOneWidget);
    await holdSos(tester);
    expect(find.text('Looking for a mechanic'), findsOneWidget);
    expect(find.textContaining('Sent to 1 verified mechanic'), findsOneWidget);
    const rid = 'req-0';
    expect(h.requestRepo.requestById(rid), isNotNull);

    // The mechanic accepts; the client sees who is coming.
    h.requestRepo.acceptAs(rid, mech);
    await settle(tester);
    expect(find.text('A mechanic is on it'), findsOneWidget);
    expect(find.text('Rahul Patil'), findsOneWidget);

    // On the way, then arrived: the four-digit start code is shown.
    h.requestRepo.moveTo(rid, RequestStatus.enRoute);
    await settle(tester);
    h.requestRepo.moveTo(rid, RequestStatus.arrived);
    await settle(tester);
    expect(find.text('Your mechanic has arrived'), findsOneWidget);
    final shown = [
      for (var i = 0; i < 4; i++)
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(ValueKey('start-code-digit-$i')),
                matching: find.byType(Text),
              ),
            )
            .data,
    ].join();
    expect(shown, h.requestRepo.startCodeOf(rid));

    // The mechanic starts the job and sends a quote; the client accepts.
    h.requestRepo.moveTo(rid, RequestStatus.inService);
    await asUser(
      h,
      mech,
      () => h.jobRepo.proposeQuote(rid, const [
        QuoteItem(label: 'Jump start', qty: 1, price: 250),
        QuoteItem(label: 'Visiting charge', qty: 2, price: 100),
      ]),
    );
    await settle(tester);
    expect(find.text('Quote for your approval'), findsOneWidget);
    expect(find.text('₹450'), findsOneWidget);
    await tapText(tester, 'Accept quote');
    expect(h.jobRepo.quotes.single.status, QuoteStatus.accepted);

    // The mechanic finishes; the client pays by UPI and rates five stars.
    await asUser(
      h,
      mech,
      () => h.jobRepo.setStatus(rid, RequestStatus.completed),
    );
    await settle(tester);
    expect(find.text('Job complete'), findsOneWidget);
    await tapText(tester, 'Pay ₹450');
    await tapText(tester, 'UPI');
    await tapText(tester, 'Pay ₹450');
    for (var i = 0; i < 40 && h.jobRepo.payments.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await settle(tester);
    final payment = h.jobRepo.payments.single;
    expect(payment.amount, 450);
    expect(RegExp(r'^ATG-\d{6}-\d{4}$').hasMatch(payment.receiptNo), isTrue);
    expect(find.text('Payment received'), findsOneWidget);

    await tapText(tester, 'Rate Rahul Patil');
    await tester.tap(find.byKey(const ValueKey('star-5')));
    await tester.pump();
    await tapText(tester, 'Send review');
    expect(h.jobRepo.reviews[rid]?.rating, 5);
    await AppHarness.unmount(tester);
  });

  testWidgets(
    'escalation: nobody answers, the search widens, then offers help',
    (tester) async {
      final h = mechanicHarness(clientId: 'x');
      h.backend.currentUserId = h.backend.idsByEmail['aarav@example.com'];
      // The only mechanic is about 7.7 km away: outside 5 km, inside 10 km.
      h.nearbyRepo.mechanics
        ..clear()
        ..add(
          NearbyMechanic(
            userId: 'mech-far',
            fullName: 'Far Farid',
            workshopName: 'Farid Fix',
            point: const LatLng(18.4900, 73.7868),
            phone: '+91 90000 00009',
            ratingAvg: 4.0,
            jobsCount: 5,
          ),
        );
      await start(tester, h);
      containerOf(tester)
          .read(escalationIntervalProvider.notifier)
          .set(const Duration(seconds: 3));

      await holdSos(tester);
      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(find.textContaining('Widening the search in'), findsOneWidget);

      Future<void> waitForEscalations(int n) async {
        for (var i = 0; i < 20 && h.requestRepo.escalateCalls < n; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await settle(tester);
      }

      await waitForEscalations(1);
      expect(find.text('Searching wider'), findsOneWidget);
      expect(find.textContaining('within 10 km'), findsOneWidget);

      await waitForEscalations(2);
      expect(find.text('No one has answered yet'), findsOneWidget);
      expect(find.text('Need help sooner?'), findsOneWidget);

      // The helpline goes to the demo call sheet, never a real call.
      await tapText(tester, 'Call highway helpline 1033');
      expect(
        find.text('Demo call · no real number is dialled'),
        findsOneWidget,
      );
      await tapText(tester, 'End call');
      // The request stays open until the client cancels it.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(h.requestRepo.escalateCalls, 2);
      expect(h.requestRepo.requestById('req-0')!.isSearching, isTrue);

      await tapText(tester, 'Cancel request');
      expect(find.text('Request cancelled'), findsOneWidget);
      expect(
        h.requestRepo.requestById('req-0')!.status,
        RequestStatus.cancelled,
      );
      await AppHarness.unmount(tester);
    },
  );
}
