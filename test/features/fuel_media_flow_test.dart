import 'package:atg/app.dart';
import 'package:atg/core/models/fuel.dart';
import 'package:atg/core/models/nearby_mechanic.dart';
import 'package:atg/core/models/place.dart' show FuelOption;
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/router/app_router.dart';
import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/utils/result.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/ui.dart';
import 'phase3_flow_test.dart' show clientHarness, mechanicHarness;

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AtgApp)));

Future<void> _go(WidgetTester tester, String location) async {
  _container(tester).read(routerProvider).push(location);
  await AppHarness.settle(tester);
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 5400);
}

/// A mechanic harness where Rahul also delivers fuel, and the client Aarav has
/// ordered 5 L of petrol before the app opens.
Future<(AppHarness, String)> _fuelOrderForRahul(WidgetTester tester) async {
  final h = mechanicHarness(clientId: 'x');
  final rahul = h.nearbyRepo.mechanics.single;
  h.nearbyRepo.mechanics[0] = NearbyMechanic(
    userId: rahul.userId,
    fullName: rahul.fullName,
    workshopName: rahul.workshopName,
    area: rahul.area,
    point: rahul.point,
    phone: rahul.phone,
    specialities: rahul.specialities,
    ratingAvg: rahul.ratingAvg,
    jobsCount: rahul.jobsCount,
    offersFuelDelivery: true,
  );
  final client = h.backend.idsByEmail['aarav@example.com']!;
  final mech = h.backend.idsByEmail['rahul@example.com']!;
  h.backend.currentUserId = client;
  final result = await h.requestRepo.createFuel(
    const NewFuelRequest(
      fuel: FuelOption.petrol,
      litres: 5,
      position: LatLng(18.5590, 73.7868),
      vehicleId: 'v1',
      addressText: 'Baner, Pune',
    ),
  );
  final rid = result.valueOrNull!;
  h.backend.currentUserId = mech;
  await h.pump(tester);
  _tall(tester);
  await tester.pump();
  return (h, rid);
}

void main() {
  group('fuel delivery screen', () {
    testWidgets('shows the breakdown, labelled as demo rates', (tester) async {
      await clientHarness(tester);
      await _go(tester, '/fuel/delivery');
      expect(find.text('Fuel delivery'), findsOneWidget);
      expect(find.text('Demo rates'), findsOneWidget);
      expect(find.text('5 L × ₹104.50 per litre'), findsOneWidget);
      expect(find.text('₹522.50'), findsOneWidget);
      expect(find.text('Delivery fee'), findsOneWidget);
      expect(find.text('₹50'), findsOneWidget);
      expect(find.text('₹572.50'), findsOneWidget);
      expect(
        find.textContaining('demo values for this project'),
        findsOneWidget,
      );
      expect(find.text('Order 5 L of petrol · ₹572.50'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the fuel and the litres change the price', (tester) async {
      await clientHarness(tester);
      await _go(tester, '/fuel/delivery');
      await tester.tap(find.text('10 L'));
      await AppHarness.settle(tester);
      // 10 x 104.50 + 50
      expect(find.text('Order 10 L of petrol · ₹1,095'), findsOneWidget);
      await tester.tap(find.text('Diesel'));
      await AppHarness.settle(tester);
      // 10 x 92 + 50
      expect(find.text('Order 10 L of diesel · ₹970'), findsOneWidget);
      await tester.tap(find.text('2 L'));
      await AppHarness.settle(tester);
      expect(find.text('Order 2 L of diesel · ₹234'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('only petrol and diesel can be delivered', (tester) async {
      await clientHarness(tester);
      await _go(tester, '/fuel/delivery');
      expect(find.text('CNG'), findsNothing);
      expect(find.text('EV'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('?fuel=diesel starts on diesel', (tester) async {
      await clientHarness(tester);
      await _go(tester, '/fuel/delivery?fuel=diesel');
      expect(find.text('Order 5 L of diesel · ₹510'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an admin rate change is the next price', (tester) async {
      final h = await clientHarness(tester);
      await h.fuelRepo.setRate(
        FuelOption.petrol,
        pricePerLitre: 110,
        deliveryFee: 60,
      );
      await _go(tester, '/fuel/delivery');
      // 5 x 110 + 60
      expect(find.text('Order 5 L of petrol · ₹610'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('ordering sends a fixed-price order to fuel mechanics only', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await _go(tester, '/fuel/delivery');
      await tester.tap(find.text('Order 5 L of petrol · ₹572.50'));
      await AppHarness.settle(tester);

      expect(find.text('Looking for a mechanic'), findsOneWidget);
      final request = h.requestRepo.requestById('req-0')!;
      expect(request.kind, RequestKind.fuelDelivery);
      expect(request.problem, Problem.outOfFuel);
      expect(request.fuel!.amount, 572.5);
      expect(request.fuel!.litres, 5);
      // Of the three sample mechanics only Suresh delivers fuel.
      expect(h.requestRepo.candidateIdsOf('req-0'), ['mech-suresh']);
      await AppHarness.unmount(tester);
    });

    testWidgets('a failed rate load says so and keeps the button off', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      h.fuelRepo.ratesFailure = const Failure(
        FailureKind.network,
        'We could not load the fuel rates.',
      );
      await _go(tester, '/fuel/delivery');
      expect(find.text('We could not load the fuel rates.'), findsOneWidget);
      expect(find.byKey(const ValueKey('fuel-price-card')), findsNothing);
      h.fuelRepo.ratesFailure = null;
      await tester.tap(find.text('Try again'));
      await AppHarness.settle(tester);
      expect(find.byKey(const ValueKey('fuel-price-card')), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an open request opens instead of a second order', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await _go(tester, '/fuel/delivery');
      await tester.tap(find.text('Order 5 L of petrol · ₹572.50'));
      await AppHarness.settle(tester);
      await _go(tester, '/fuel/delivery');
      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(h.requestRepo.allRequests, hasLength(1));
      await AppHarness.unmount(tester);
    });

    testWidgets('the chatbot Out of fuel path ends on fuel delivery', (
      tester,
    ) async {
      await clientHarness(tester);
      await _go(tester, '/chatbot?start=out_of_fuel');
      await tester.tap(find.text('Diesel'));
      await AppHarness.settle(tester);
      await tester.tap(find.text('Order fuel delivery'));
      await AppHarness.settle(tester);
      expect(find.text('Fuel delivery'), findsOneWidget);
      expect(find.text('Order 5 L of diesel · ₹510'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('a fuel order as the mechanic', () {
    testWidgets('the offer shows the order and a fixed price', (tester) async {
      await _fuelOrderForRahul(tester);
      expect(find.text('5 L of petrol'), findsOneWidget);
      expect(find.text('FIXED PRICE'), findsOneWidget);
      expect(find.text('₹572.50'), findsOneWidget);
      expect(find.text('QUOTE'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('there is no quote to send; finishing needs no warning', (
      tester,
    ) async {
      final (h, rid) = await _fuelOrderForRahul(tester);
      final mech = h.backend.idsByEmail['rahul@example.com']!;
      h.requestRepo.acceptAs(rid, mech);
      h.requestRepo.moveTo(rid, RequestStatus.inService);
      await _go(tester, '/m/job/$rid');

      expect(find.byKey(const ValueKey('fuel-order-card')), findsOneWidget);
      expect(
        find.textContaining('You cannot change it, and no quote is needed'),
        findsOneWidget,
      );
      expect(find.text('Send a quote'), findsNothing);

      await tapText(tester, 'Mark job done');
      expect(find.text('Finish without a quote?'), findsNothing);
      expect(h.requestRepo.requestById(rid)!.status, RequestStatus.completed);
      // The bill is the price that was shown.
      final bill = h.jobRepo.quotes.single;
      expect(bill.total, 572.5);
      expect(bill.isAccepted, isTrue);
      await AppHarness.unmount(tester);
    });

    testWidgets('the server-side rule: a fuel job refuses a quote', (
      tester,
    ) async {
      final (h, rid) = await _fuelOrderForRahul(tester);
      final mech = h.backend.idsByEmail['rahul@example.com']!;
      h.requestRepo.acceptAs(rid, mech);
      h.requestRepo.moveTo(rid, RequestStatus.inService);
      final result = await h.jobRepo.proposeQuote(rid, const [
        QuoteItem(label: 'Petrol', qty: 5, price: 200),
      ]);
      expect(result.failureOrNull?.message, contains('fixed price'));
      await AppHarness.unmount(tester);
    });
  });
}
