import 'package:atg/app.dart';
import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/router/app_router.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/core/services/job_providers.dart';
import 'package:atg/core/services/payment_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/ui.dart';
import 'phase3_flow_test.dart' show clientSendsSos, mechanicHarness;

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AtgApp)));

Future<void> _go(WidgetTester tester, String location) async {
  _container(tester).read(routerProvider).push(location);
  await AppHarness.settle(tester);
}

/// Acts as the other person for one call, then restores who is signed in.
Future<T> _as<T>(
  AppHarness h,
  String? userId,
  Future<T> Function() body,
) async {
  final was = h.backend.currentUserId;
  h.backend.currentUserId = userId;
  try {
    return await body();
  } finally {
    h.backend.currentUserId = was;
  }
}

class _Job {
  _Job(this.h, this.rid, this.clientId, this.mechanicId);
  final AppHarness h;
  final String rid;
  final String clientId;
  final String mechanicId;
}

/// An accepted job between Aarav (client) and Rahul (mechanic). [as] decides
/// who is signed in on this device.
Future<_Job> _acceptedJob(
  WidgetTester tester, {
  required bool asMechanic,
}) async {
  final h = mechanicHarness(clientId: 'x');
  final rid = await clientSendsSos(h);
  final client = h.backend.idsByEmail['aarav@example.com']!;
  final mech = h.backend.idsByEmail['rahul@example.com']!;
  h.requestRepo.acceptAs(rid, mech);
  h.backend.currentUserId = asMechanic ? mech : client;
  await h.pump(tester);
  // Tall enough that the whole live screen is built (lists build lazily).
  tester.view.physicalSize = const Size(1080, 5400);
  await tester.pump();
  return _Job(h, rid, client, mech);
}

Finder _tf() => find.byType(TextField).first;

void main() {
  group('mechanic job screen', () {
    testWidgets('drives, arrives, and a wrong start code is refused', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: true);
      await _go(tester, '/m/job/${j.rid}');
      expect(find.text('You have the job'), findsOneWidget);
      expect(find.text('Aarav Shah'), findsOneWidget);

      await tapText(tester, 'Start driving');
      expect(j.h.requestRepo.requestById(j.rid)!.status, RequestStatus.enRoute);
      expect(find.text('Heading to the client'), findsOneWidget);

      // The mover broadcasts its first position straight away.
      await tester.pump(const Duration(seconds: 3));
      final rt = j.h.realtime;
      expect(rt.sent, isNotEmpty);
      expect(rt.sent.first.channel, 'loc:${j.rid}');
      expect(rt.sent.first.payload['role'], 'mechanic');
      expect(j.h.jobRepo.saved, isNotEmpty);

      await tapText(tester, 'I’ve arrived');
      expect(j.h.requestRepo.requestById(j.rid)!.status, RequestStatus.arrived);
      expect(find.text('Enter the start code'), findsOneWidget);

      await tester.enterText(_tf(), '0000');
      await tapText(tester, 'Start job');
      expect(find.textContaining('4 tries left'), findsOneWidget);
      expect(j.h.requestRepo.requestById(j.rid)!.status, RequestStatus.arrived);
      await AppHarness.unmount(tester);
    });

    testWidgets('five wrong codes lock the entry', (tester) async {
      final j = await _acceptedJob(tester, asMechanic: true);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.arrived);
      await _go(tester, '/m/job/${j.rid}');
      for (var i = 0; i < 5; i++) {
        await tester.enterText(_tf(), '0000');
        await tapText(tester, 'Start job');
      }
      expect(find.textContaining('Too many wrong codes'), findsOneWidget);
      await tester.pump(const Duration(seconds: 70));
      await tester.pump();
      expect(find.textContaining('Too many wrong codes'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('quote, accept, finish and wait for payment', (tester) async {
      final j = await _acceptedJob(tester, asMechanic: true);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.arrived);
      await _go(tester, '/m/job/${j.rid}');

      final code = j.h.requestRepo.startCodeOf(j.rid)!;
      await tester.enterText(_tf(), code);
      await tapText(tester, 'Start job');
      expect(find.text('Work in progress'), findsWidgets);

      // Send a quote: the first preset line, then one more.
      await tapText(tester, 'Send a quote');
      expect(find.text('Send a quote'), findsWidgets);
      await tapText(tester, 'Jump start · ₹250');
      expect(find.byKey(const ValueKey('quote-builder-total')), findsOneWidget);
      expect(find.text('₹400'), findsOneWidget);
      await tapText(tester, 'Send quote');
      final quote = j.h.jobRepo.quotes.single;
      expect(quote.total, 400);
      expect(quote.status, QuoteStatus.proposed);

      // Cannot finish while the client has not answered.
      expect(
        find.text('Waiting for the client to answer your quote.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Mark job done'), warnIfMissed: false);
      await AppHarness.settle(tester);
      expect(
        j.h.requestRepo.requestById(j.rid)!.status,
        RequestStatus.inService,
      );

      await _as(
        j.h,
        j.clientId,
        () => j.h.jobRepo.respondQuote(quote.id, accept: true),
      );
      await AppHarness.settle(tester);
      await tapText(tester, 'Mark job done');
      expect(
        j.h.requestRepo.requestById(j.rid)!.status,
        RequestStatus.completed,
      );
      expect(
        find.textContaining('Waiting for the client to pay ₹400'),
        findsOneWidget,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('a job that is not yours says so', (tester) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      await _go(tester, '/m/job/${j.rid}');
      // The route guard keeps a client out of the mechanic area.
      expect(find.text('You have the job'), findsNothing);
      await AppHarness.unmount(tester);
    });
  });

  group('client live job', () {
    testWidgets('shows the mechanic, chat and status while accepted', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      await _go(tester, '/request/${j.rid}');
      expect(find.text('A mechanic is on it'), findsOneWidget);
      expect(find.text('Rahul Patil'), findsWidgets);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Cancel request'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the start code appears on arrival, and the quote after', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.arrived);
      await _go(tester, '/request/${j.rid}');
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
      expect(shown, j.h.requestRepo.startCodeOf(j.rid));

      // The mechanic starts and sends a quote; the client answers it.
      j.h.requestRepo.moveTo(j.rid, RequestStatus.inService);
      await _as(
        j.h,
        j.mechanicId,
        () => j.h.jobRepo.proposeQuote(j.rid, const [
          QuoteItem(label: 'Jump start', qty: 1, price: 250),
          QuoteItem(label: 'Visiting charge', qty: 2, price: 100),
        ]),
      );
      await AppHarness.settle(tester);
      expect(find.text('Quote for your approval'), findsOneWidget);
      expect(find.text('Jump start'), findsOneWidget);
      expect(find.text('₹450'), findsOneWidget);
      await tapText(tester, 'Accept quote');
      expect(j.h.jobRepo.quotes.single.status, QuoteStatus.accepted);
      expect(find.text('● Accepted'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('declining a quote lets the mechanic send a new one', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.inService);
      await _as(
        j.h,
        j.mechanicId,
        () => j.h.jobRepo.proposeQuote(j.rid, const [
          QuoteItem(label: 'Labour', qty: 1, price: 900),
        ]),
      );
      await _go(tester, '/request/${j.rid}');
      await tapText(tester, 'Decline');
      expect(j.h.jobRepo.quotes.single.status, QuoteStatus.rejected);
      expect(find.textContaining('You declined this price'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the mechanic marker follows broadcast positions', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.enRoute);
      await _go(tester, '/request/${j.rid}');
      expect(find.text('Help is on the way'), findsOneWidget);

      final fix = LocationFix(
        role: 'mechanic',
        point: const LatLng(18.5600, 73.7900),
        at: DateTime.now().toUtc(),
        speedKmh: 30,
        etaMin: 4,
        leftKm: 2.0,
      );
      await j.h.realtime.broadcast('loc:${j.rid}', fix.toPayload());
      await AppHarness.settle(tester);
      expect(find.textContaining('4 min'), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('Signal lost is not shown before the first position', (
      tester,
    ) async {
      // Phase 7a: it showed the moment the mechanic set off, before any
      // position could have arrived, so a healthy trip looked broken.
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.enRoute);
      await _go(tester, '/request/${j.rid}');
      expect(find.text('Help is on the way'), findsOneWidget);
      expect(find.text('Signal lost'), findsNothing);

      // A position arrives: still nothing to report, and the marker is live.
      final fix = LocationFix(
        role: 'mechanic',
        point: const LatLng(18.5600, 73.7900),
        at: DateTime.now().toUtc(),
        speedKmh: 30,
        etaMin: 4,
        leftKm: 2.0,
      );
      await j.h.realtime.broadcast('loc:${j.rid}', fix.toPayload());
      await AppHarness.settle(tester);
      expect(find.text('Signal lost'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('cancelling asks first', (tester) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      await _go(tester, '/request/${j.rid}');
      await tapText(tester, 'Cancel request');
      expect(find.text('Cancel this request?'), findsOneWidget);
      await tester.tap(find.text('Keep it'));
      await AppHarness.settle(tester);
      expect(
        j.h.requestRepo.requestById(j.rid)!.status,
        RequestStatus.accepted,
      );
      await tapText(tester, 'Cancel request');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel request'));
      await AppHarness.settle(tester);
      expect(
        j.h.requestRepo.requestById(j.rid)!.status,
        RequestStatus.cancelled,
      );
      await AppHarness.unmount(tester);
    });
  });

  group('chat', () {
    testWidgets('a message goes out, the reply shows, ticks follow reads', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      await _go(tester, '/request/${j.rid}/chat');
      expect(find.textContaining('No messages yet'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'I am by the red car');
      await tapText(tester, 'Send');
      expect(find.text('I am by the red car'), findsOneWidget);
      expect(find.byKey(const ValueKey('tick-sent')), findsOneWidget);

      // The mechanic reads it: two ticks.
      await _as(j.h, j.mechanicId, () => j.h.jobRepo.markRead(j.rid));
      await AppHarness.settle(tester);
      expect(find.byKey(const ValueKey('tick-read')), findsOneWidget);

      // The mechanic answers; opening chat marks it read.
      j.h.jobRepo.incoming(j.rid, j.mechanicId, 'On my way');
      await AppHarness.settle(tester);
      expect(find.text('On my way'), findsOneWidget);
      expect(
        j.h.jobRepo.messages.every((m) => m.isRead || m.senderId == j.clientId),
        isTrue,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('the unread badge counts what has not been read', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.jobRepo.incoming(j.rid, j.mechanicId, 'Hello');
      j.h.jobRepo.incoming(j.rid, j.mechanicId, 'Where are you?');
      await _go(tester, '/request/${j.rid}');
      expect(find.byKey(const ValueKey('chat-unread-badge')), findsOneWidget);
      expect(find.text('2'), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('chat is closed on a finished job but still readable', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.jobRepo.incoming(j.rid, j.mechanicId, 'Thanks!');
      j.h.requestRepo.moveTo(j.rid, RequestStatus.completed);
      await _go(tester, '/request/${j.rid}/chat');
      expect(find.text('Thanks!'), findsOneWidget);
      expect(find.textContaining('the chat is closed'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('a failed send shows the reason and keeps the text', (
      tester,
    ) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      await _go(tester, '/request/${j.rid}/chat');
      j.h.jobRepo.nextSendFailure = const Failure(
        FailureKind.network,
        'No connection. Try again.',
      );
      await tester.enterText(find.byType(TextField), 'Hello?');
      await tapText(tester, 'Send');
      expect(find.text('No connection. Try again.'), findsOneWidget);
      expect(find.text('Hello?'), findsOneWidget);
      expect(j.h.jobRepo.messages, isEmpty);
      await AppHarness.unmount(tester);
    });
  });

  group('payment, review and history', () {
    Future<_Job> completedAndBilled(
      WidgetTester tester, {
      double price = 600,
    }) async {
      final j = await _acceptedJob(tester, asMechanic: false);
      j.h.requestRepo.moveTo(j.rid, RequestStatus.inService);
      await _as(j.h, j.mechanicId, () async {
        await j.h.jobRepo.proposeQuote(j.rid, [
          QuoteItem(label: 'Battery', qty: 1, price: price),
        ]);
      });
      await _as(
        j.h,
        j.clientId,
        () => j.h.jobRepo.respondQuote(
          j.h.jobRepo.quotes.single.id,
          accept: true,
        ),
      );
      await _as(
        j.h,
        j.mechanicId,
        () => j.h.jobRepo.setStatus(j.rid, RequestStatus.completed),
      );
      return j;
    }

    testWidgets('the client pays by UPI, gets a receipt, then rates', (
      tester,
    ) async {
      final j = await completedAndBilled(tester);
      await _go(tester, '/request/${j.rid}');
      expect(find.text('Job complete'), findsOneWidget);
      expect(find.text('Pay ₹600'), findsOneWidget);

      await tapText(tester, 'Pay ₹600');
      expect(find.text('Pay for the job'), findsOneWidget);
      await tapText(tester, 'UPI');
      await tapText(tester, 'Pay ₹600');
      // The simulated processing step takes a moment.
      for (var i = 0; i < 40 && j.h.jobRepo.payments.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await AppHarness.settle(tester);
      final p = j.h.jobRepo.payments.single;
      expect(p.amount, 600);
      expect(p.method.db, 'upi');
      expect(RegExp(r'^ATG-\d{6}-\d{4}$').hasMatch(p.receiptNo), isTrue);
      expect(find.text('Payment received'), findsOneWidget);
      expect(find.text(p.receiptNo), findsOneWidget);

      await tapText(tester, 'Rate Rahul Patil');
      await tester.tap(find.byKey(const ValueKey('star-5')));
      await tester.pump();
      await tapText(tester, 'Send review');
      expect(j.h.jobRepo.reviews[j.rid]?.rating, 5);
      await AppHarness.unmount(tester);
    });

    testWidgets('paying twice is refused', (tester) async {
      final j = await completedAndBilled(tester);
      final q = j.h.jobRepo.quotes.single;
      final first = await _as(
        j.h,
        j.clientId,
        () => j.h.jobRepo.pay(j.rid, PayMethod.cash, 'ATG-261216-0001'),
      );
      final second = await _as(
        j.h,
        j.clientId,
        () => j.h.jobRepo.pay(j.rid, PayMethod.cash, 'ATG-261216-0002'),
      );
      expect(first.failureOrNull, isNull);
      expect(second.failureOrNull, isNotNull);
      expect(j.h.jobRepo.payments.single.amount, q.total);
      await AppHarness.unmount(tester);
    });

    testWidgets('history lists the job and Book again prefills a request', (
      tester,
    ) async {
      final j = await completedAndBilled(tester);
      await _as(
        j.h,
        j.clientId,
        () => j.h.jobRepo.pay(j.rid, PayMethod.cash, 'ATG-261216-0003'),
      );
      await _go(tester, '/history');
      expect(find.text('Your history'), findsOneWidget);
      expect(find.text('Dead battery'), findsOneWidget);
      expect(find.textContaining('Paid ₹600'), findsOneWidget);

      await tapText(tester, 'Dead battery');
      expect(find.text('Bill'), findsOneWidget);
      expect(find.text('Battery'), findsOneWidget);
      expect(find.textContaining('ATG-261216-0003'), findsOneWidget);

      await tapText(tester, 'Book Rahul Patil again');
      expect(find.textContaining('Rahul'), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('the mechanic sees the job and today’s earnings', (
      tester,
    ) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      final client = h.backend.idsByEmail['aarav@example.com']!;
      final mech = h.backend.idsByEmail['rahul@example.com']!;
      h.requestRepo.acceptAs(rid, mech);
      h.requestRepo.moveTo(rid, RequestStatus.inService);
      await _as(
        h,
        mech,
        () => h.jobRepo.proposeQuote(rid, const [
          QuoteItem(label: 'Battery', qty: 1, price: 750),
        ]),
      );
      await _as(
        h,
        client,
        () => h.jobRepo.respondQuote(h.jobRepo.quotes.single.id, accept: true),
      );
      await _as(
        h,
        mech,
        () => h.jobRepo.setStatus(rid, RequestStatus.completed),
      );
      await _as(
        h,
        client,
        () => h.jobRepo.pay(rid, PayMethod.upi, 'ATG-261216-0009'),
      );
      h.backend.currentUserId = mech;
      await h.pump(tester);

      expect(find.text('₹750'), findsOneWidget);
      await _go(tester, '/m/history');
      expect(find.text('Your jobs'), findsOneWidget);
      expect(find.textContaining('Paid ₹750'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('demo menu time warp', () {
    testWidgets('x5 sets the warp the mover reads', (tester) async {
      final h = AppHarness();
      h.backend.currentUserId = h.backend.addAccount(
        email: 'a@example.com',
        password: 'x12345678',
        phoneVerified: true,
      );
      await h.pump(tester);
      await _go(tester, '/demo');
      expect(_container(tester).read(timeWarpProvider), 1);
      await tapText(tester, 'x5');
      expect(_container(tester).read(timeWarpProvider), 5);
      await AppHarness.unmount(tester);
    });
  });
}
