import 'dart:convert';

import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/mover_service.dart';
import 'package:atg/core/services/payment_service.dart';
import 'package:atg/core/utils/geo.dart';
import 'package:atg/core/utils/invoice.dart';
import 'package:atg/features/mechanic/domain/trip_broadcaster.dart';
import 'package:atg/core/utils/live_job_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('TripBroadcaster', () {
    late DateTime now;
    late List<LocationFix> sent;
    late List<LatLng> saved;
    late TripBroadcaster tb;

    MoverFix fix(double traveled, {bool done = false}) => MoverFix(
      point: LatLng(18.559 + traveled / 100, 73.7868),
      traveledKm: traveled,
      remainingKm: 3 - traveled,
      speedKmh: 30,
      done: done,
    );

    setUp(() {
      now = DateTime.utc(2026, 12, 16, 10);
      sent = [];
      saved = [];
      tb = TripBroadcaster(
        send: (f) async => sent.add(f),
        save: (p) async => saved.add(p),
        clock: () => now,
      );
    });

    test('sends the first fix at once, then one every 2 seconds', () {
      // The mover ticks every second; only every second tick goes out.
      for (var s = 0; s < 7; s++) {
        tb.onFix(fix(s * 0.01));
        now = now.add(const Duration(seconds: 1));
      }
      expect(sent, hasLength(4)); // t = 0, 2, 4, 6
      expect(sent.every((f) => f.role == 'mechanic'), isTrue);
    });

    test('saves the last point at once, then every 15 seconds', () {
      for (var s = 0; s < 31; s++) {
        tb.onFix(fix(s * 0.001));
        now = now.add(const Duration(seconds: 1));
      }
      expect(saved, hasLength(3)); // t = 0, 15, 30
    });

    test('the last fix always goes out and is saved', () {
      tb.onFix(fix(0));
      now = now.add(const Duration(milliseconds: 100));
      tb.onFix(fix(3, done: true));
      expect(sent, hasLength(2));
      expect(saved, hasLength(2));
      expect(sent.last.etaMin, 0);
      expect(sent.last.leftKm, 0);
    });

    test('the ETA is the real time left, so time warp shortens it', () {
      tb.onFix(fix(0));
      expect(sent.single.etaMin, closeTo(6, 1e-9)); // 3 km at 30 km/h
      now = now.add(const Duration(seconds: 2));
      tb.onFix(fix(0), timeWarp: 5);
      expect(sent.last.etaMin, closeTo(1.2, 1e-9));
      expect(sent.last.speedKmh, 150);
    });

    test('the broadcast carries the exact position and a timestamp', () {
      tb.onFix(fix(1));
      final p = sent.single.toPayload();
      expect(p['role'], 'mechanic');
      expect(p['lat'], closeTo(18.569, 1e-9));
      expect(p['ts'], now.millisecondsSinceEpoch);
      expect(LocationFix.tryParse(p)!.point, sent.single.point);
    });
  });

  group('LocationFix', () {
    test('round-trips through a broadcast payload', () {
      final fix = LocationFix(
        role: 'client',
        point: const LatLng(18.5, 73.8),
        at: DateTime.utc(2026, 12, 16, 10, 30),
        speedKmh: 12,
        etaMin: 4.5,
        leftKm: 1.2,
      );
      final back = LocationFix.tryParse(
        jsonDecode(jsonEncode(fix.toPayload())),
      );
      expect(back!.role, 'client');
      expect(back.point, const LatLng(18.5, 73.8));
      expect(back.at, DateTime.utc(2026, 12, 16, 10, 30));
      expect(back.etaMin, 4.5);
      expect(back.leftKm, 1.2);
    });

    test('rejects payloads that are not a position', () {
      expect(LocationFix.tryParse(const {}), isNull);
      expect(
        LocationFix.tryParse(const {'lat': 'x', 'lng': 1, 'role': 'm'}),
        isNull,
      );
      expect(
        LocationFix.tryParse(const {'lat': 91, 'lng': 1, 'role': 'mechanic'}),
        isNull,
      );
      expect(
        LocationFix.tryParse(const {'lat': 1, 'lng': 181, 'role': 'mechanic'}),
        isNull,
      );
      expect(LocationFix.tryParse(const {'lat': 1, 'lng': 1}), isNull);
    });
  });

  group('live job helpers', () {
    test('etaLabel rounds up and never says 0 min', () {
      expect(etaLabel(null), '—');
      expect(etaLabel(0), 'Arriving');
      expect(etaLabel(0.4), 'Arriving');
      expect(etaLabel(0.6), '1 min');
      expect(etaLabel(5.2), '6 min');
      expect(etaLabel(12), '12 min');
    });

    test('distanceLabel uses metres under a kilometre', () {
      expect(distanceLabel(null), '');
      expect(distanceLabel(0.35), '350 m');
      expect(distanceLabel(1.24), '1.2 km');
    });

    test('Signal lost waits for a position, or 12 seconds of silence', () {
      final now = DateTime.utc(2026, 12, 21, 12);
      // Not on the way: never.
      expect(signalLost(onTheWay: false, now: now), isFalse);
      // Just set off, nothing yet: not lost (it showed here before Phase 7a).
      expect(signalLost(onTheWay: true, now: now, waitingSince: now), isFalse);
      // Still nothing after 13 seconds: lost.
      expect(
        signalLost(
          onTheWay: true,
          now: now,
          waitingSince: now.subtract(const Duration(seconds: 13)),
        ),
        isTrue,
      );
      // A fresh position, then an old one.
      expect(
        signalLost(
          onTheWay: true,
          now: now,
          fixAt: now.subtract(const Duration(seconds: 2)),
        ),
        isFalse,
      );
      expect(
        signalLost(
          onTheWay: true,
          now: now,
          fixAt: now.subtract(const Duration(seconds: 13)),
          waitingSince: now,
        ),
        isTrue,
      );
    });

    test('a fix older than 12 seconds is stale', () {
      final now = DateTime.utc(2026, 12, 16, 10);
      expect(isStale(null, now), isTrue);
      expect(isStale(now.subtract(const Duration(seconds: 5)), now), isFalse);
      expect(isStale(now.subtract(const Duration(seconds: 13)), now), isTrue);
    });

    test('demoTripStart keeps a far mechanic and moves a near one away', () {
      const client = LatLng(18.559, 73.7868);
      const far = LatLng(18.5612, 73.8045);
      expect(demoTripStart(far, client), far);
      final moved = demoTripStart(client, client);
      expect(haversineKm(moved, client), closeTo(1.5, 0.02));
      // Slightly south-west, never on top of the client.
      expect(moved.latitude, lessThan(client.latitude));
      expect(moved.longitude, lessThan(client.longitude));
    });

    test('clockText is a 12 hour clock', () {
      expect(clockText(null), '');
      expect(clockText(DateTime(2026, 12, 16, 0, 5)), '12:05 am');
      expect(clockText(DateTime(2026, 12, 16, 18, 42)), '6:42 pm');
      expect(clockText(DateTime(2026, 12, 16, 12, 0)), '12:00 pm');
    });
  });

  group('quote and payment models', () {
    const items = [
      QuoteItem(label: 'Tube repair', qty: 1, price: 200),
      QuoteItem(label: 'Visiting charge', qty: 2, price: 75.5),
    ];

    test('the total is quantity x price over every line', () {
      expect(quoteTotal(items), 351);
      expect(quoteTotal(const []), 0);
    });

    test('a quote reads from the database row', () {
      final q = Quote.fromJson({
        'id': 'q1',
        'request_id': 'r1',
        'items': [for (final i in items) i.toJson()],
        'total': 351.0,
        'status': 'proposed',
        'created_at': '2026-12-16T10:00:00Z',
      });
      expect(q.items, hasLength(2));
      expect(q.items.last.lineTotal, 151);
      expect(q.total, 351);
      expect(q.isProposed, isTrue);
      expect(q.isAccepted, isFalse);
    });

    test('a start code answer reads ok, tries left and the lock', () {
      expect(StartCodeResult.fromJson(const {'ok': true}).ok, isTrue);
      final wrong = StartCodeResult.fromJson(const {
        'ok': false,
        'attempts_left': 3,
      });
      expect(wrong.ok, isFalse);
      expect(wrong.attemptsLeft, 3);
      expect(wrong.isLocked, isFalse);
      final locked = StartCodeResult.fromJson(const {
        'ok': false,
        'attempts_left': 0,
        'locked_seconds': 60,
      });
      expect(locked.isLocked, isTrue);
      expect(locked.lockedSeconds, 60);
    });

    test('a history row knows when it still needs paying', () {
      JobEntry entry({
        RequestStatus s = RequestStatus.completed,
        double? total,
        bool paid = false,
      }) => JobEntry(
        requestId: 'r',
        kind: RequestKind.sos,
        problem: Problem.flatTyre,
        status: s,
        total: total,
        paid: paid,
      );
      expect(entry(total: 351).needsPayment, isTrue);
      expect(entry(total: 351, paid: true).needsPayment, isFalse);
      expect(entry().needsPayment, isFalse); // no quote, nothing to pay
      expect(
        entry(s: RequestStatus.cancelled, total: 351).needsPayment,
        isFalse,
      );
    });

    test('a history row reads from job_history', () {
      final e = JobEntry.fromJson({
        'request_id': 'r1',
        'kind': 'sos',
        'problem': 'dead_battery',
        'status': 'completed',
        'created_at': '2026-12-16T09:00:00Z',
        'completed_at': '2026-12-16T10:00:00Z',
        'other_name': 'Rahul Patil',
        'other_workshop': 'Shivaji Nagar Garage',
        'total': 351,
        'paid': true,
        'paid_method': 'upi',
        'receipt_no': 'ATG-261216-1001',
        'rating': 5,
      });
      expect(e.problem, Problem.deadBattery);
      expect(e.total, 351);
      expect(e.paidMethod, PayMethod.upi);
      expect(e.rating, 5);
      expect(e.when, e.completedAt);
    });
  });

  group('chat unread count', () {
    ChatMessage m(String from, {bool read = false}) => ChatMessage(
      id: '${from}_${read}_${DateTime.now().microsecond}',
      requestId: 'r',
      senderId: from,
      body: 'hi',
      sentAt: DateTime(2026),
      readAt: read ? DateTime(2026) : null,
    );

    test('counts only the other party\'s unread messages', () {
      final list = [
        m('them'),
        m('them'),
        m('them', read: true),
        m('me'),
        m('me', read: true),
      ];
      expect(unreadFrom(list, 'me'), 2);
      expect(unreadFrom(list, 'them'), 1);
      expect(unreadFrom(const [], 'me'), 0);
    });
  });

  group('invoice', () {
    const items = [
      QuoteItem(label: 'Tube repair', qty: 1, price: 200),
      QuoteItem(label: 'Visiting charge', qty: 2, price: 75.5),
    ];
    final data = InvoiceData(
      receiptNo: 'ATG-261216-1001',
      issuedAt: DateTime(2026, 12, 16, 18, 42),
      clientName: 'Aarav Kulkarni',
      providerName: 'Rahul Patil',
      workshop: 'Shivaji Nagar Garage',
      problem: 'Flat tyre',
      vehicle: 'Maruti Swift',
      regNumber: 'MH12 AB 4521',
      items: items,
      method: PayMethod.upi,
    );

    test('rupees groups thousands and drops empty paise', () {
      expect(rupees(0), 'Rs 0');
      expect(rupees(351), 'Rs 351');
      expect(rupees(351.5), 'Rs 351.50');
      expect(rupees(1250), 'Rs 1,250');
      expect(rupees(123456.75), 'Rs 123,456.75');
      expect(rupeeText(1250), '₹1,250');
    });

    test('the invoice total is the quote total', () {
      expect(data.total, 351);
    });

    test('builds a PDF whose text carries the right total and names', () async {
      final bytes = await buildInvoicePdf(data, compress: false);
      expect(bytes.length, greaterThan(1000));
      final head = String.fromCharCodes(bytes.take(5));
      expect(head, '%PDF-');
      // The PDF writes each word as a (text) string; join them back up.
      final raw = latin1.decode(bytes, allowInvalid: true);
      final text = RegExp(r'\[\(([^)]*)\)\]TJ')
          .allMatches(raw)
          .map((m) => m.group(1))
          .join(' ');
      expect(text, contains('Total Rs 351'));
      expect(text, contains('ATG-261216-1001'));
      expect(text, contains('Aarav Kulkarni'));
      expect(text, contains('Rahul Patil'));
      expect(text, contains('Tube repair'));
      expect(text, contains('Rs 151')); // 2 x 75.50
      expect(text, contains('Paid by UPI'));
    });

    test('also builds compressed, as the app does', () async {
      final bytes = await buildInvoicePdf(data);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });
}
