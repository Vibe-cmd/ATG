import 'package:atg/app.dart';
import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/mechanic.dart';
import 'package:atg/core/models/nearby_mechanic.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/models/vehicle.dart';
import 'package:atg/core/router/app_router.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/services/request_providers.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/core/widgets/glass/glass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/ui.dart';

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AtgApp)));

Future<void> go(WidgetTester tester, String location) async {
  containerOf(tester).read(routerProvider).push(location);
  await AppHarness.settle(tester);
}

/// A signed-in client, Aarav, with a Swift in the garage.
Future<AppHarness> clientHarness(WidgetTester tester) async {
  final h = AppHarness();
  final id = h.backend.addAccount(
    email: 'aarav@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Aarav Shah',
    phone: '+919876504521',
  );
  h.backend.currentUserId = id;
  h.backend.vehicles.add(
    Vehicle(
      id: 'v1',
      ownerId: id,
      kind: VehicleKind.car,
      make: 'Maruti Suzuki',
      model: 'Swift',
      fuel: FuelType.petrol,
      regNumber: 'MH12 AB 4521',
      isDefault: true,
    ),
  );
  await h.pump(tester);
  return h;
}

/// An approved, online mechanic who is one of the request fake's candidates.
AppHarness mechanicHarness({required String clientId}) {
  final h = AppHarness();
  // The client who will have an open request, made before the app starts.
  final client = h.backend.addAccount(
    email: 'aarav@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Aarav Shah',
    phone: '+919876504521',
  );
  h.backend.vehicles.add(
    Vehicle(
      id: 'v1',
      ownerId: client,
      kind: VehicleKind.car,
      make: 'Maruti Suzuki',
      model: 'Swift',
      fuel: FuelType.petrol,
      regNumber: 'MH12 AB 4521',
      isDefault: true,
    ),
  );
  final mech = h.backend.addAccount(
    email: 'rahul@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Rahul Patil',
    roles: const [AppRole.client, AppRole.mechanic],
    activeRole: AppRole.mechanic,
  );
  h.backend.mechanics[mech] = MechanicProfile(
    userId: mech,
    workshopName: 'Shivaji Nagar Garage',
    verification: Verification.approved,
    isOnline: true,
    area: 'Aundh',
    experienceYears: 9,
    specialitySlugs: const ['flat_tyre', 'dead_battery'],
    vehicleKinds: const [VehicleKind.car],
    serviceRadiusKm: 6,
    submittedAt: DateTime(2026, 12, 14),
  );
  h.nearbyRepo.mechanics
    ..clear()
    ..add(
      NearbyMechanic(
        userId: mech,
        fullName: 'Rahul Patil',
        workshopName: 'Shivaji Nagar Garage',
        area: 'Aundh',
        point: const LatLng(18.5612, 73.8045),
        phone: '+91 90000 00001',
        specialities: const ['flat_tyre', 'dead_battery'],
        ratingAvg: 4.9,
        jobsCount: 120,
      ),
    );
  // The client sends an SOS before the mechanic opens the app.
  h.backend.currentUserId = client;
  return h;
}

Future<String> clientSendsSos(AppHarness h) async {
  final result = await h.requestRepo.create(
    const NewRequest(
      kind: RequestKind.sos,
      problem: Problem.deadBattery,
      position: LatLng(18.5590, 73.7868),
      vehicleId: 'v1',
      description: 'Clicking sound, no lights',
      addressText: 'Baner, Pune',
      estMin: 400,
      estMax: 700,
    ),
  );
  return result.valueOrNull!;
}

void main() {
  group('nearby mechanics map', () {
    testWidgets('lists the verified mechanics near you, best first', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await go(tester, '/map/mechanics');
      expect(find.text('3 verified nearby'), findsOneWidget);
      // The best match is selected: its card shows the call to action.
      expect(find.text('Send request to Rahul'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('ARRIVES'), findsOneWidget);
      expect(find.text('EXPERIENCE'), findsOneWidget);
      expect(h.nearbyRepo.calls, 1);
      await AppHarness.unmount(tester);
    });

    testWidgets('the phone is masked and Call goes through the demo dialer', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/map/mechanics');
      expect(find.text('+91 90•••• 0001'), findsOneWidget);
      expect(find.textContaining('90000 00001'), findsNothing);
      await tester.tap(find.text('Call').first);
      await AppHarness.settle(tester);
      final dialer = containerOf(tester).read(demoDialerProvider);
      expect(dialer.history.single.number, '+91 90000 00001');
      await AppHarness.unmount(tester);
    });

    testWidgets('a speciality chip filters the pins and the count', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/map/mechanics');
      await tester.tap(find.text('Dead battery'));
      await AppHarness.settle(tester);
      // Rahul and Suresh list dead_battery; Imran does not.
      expect(find.text('2 verified nearby'), findsOneWidget);
      expect(find.text('Send request to Rahul'), findsOneWidget);
      expect(find.text('Imran Shaikh'), findsNothing);
      await tester.tap(find.text('All'));
      await AppHarness.settle(tester);
      expect(find.text('3 verified nearby'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('tapping a peek card selects that mechanic', (tester) async {
      await clientHarness(tester);
      await go(tester, '/map/mechanics');
      await tester.tap(find.text('Imran Shaikh'));
      await AppHarness.settle(tester);
      expect(find.text('Send request to Imran'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an empty area offers a wider search, then SOS', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      h.nearbyRepo.mechanics.clear();
      await go(tester, '/map/mechanics');
      expect(find.text('0 verified nearby'), findsOneWidget);
      expect(find.text('No mechanics within 5 km'), findsOneWidget);
      await tester.tap(find.text('Search wider'));
      await AppHarness.settle(tester);
      expect(find.text('No mechanics within 10 km'), findsOneWidget);
      expect(find.text('Send an SOS'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('a failed load shows a retry card, not a stack trace', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      h.nearbyRepo.nextFailure = const Failure(
        FailureKind.network,
        'No connection.',
      );
      await go(tester, '/map/mechanics');
      expect(find.text('We could not load nearby mechanics.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await AppHarness.settle(tester);
      expect(find.text('3 verified nearby'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('request builder', () {
    testWidgets('a booking from the map goes to that mechanic only', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await go(tester, '/map/mechanics');
      await tester.tap(find.text('Send request to Rahul'));
      await AppHarness.settle(tester);
      expect(find.text('Request Rahul'), findsOneWidget);

      // The button waits for a problem; the estimate follows the problem.
      expect(find.text('ESTIMATE'), findsNothing);
      await tapText(tester, 'Flat tyre');
      await scrollTo(tester, '₹200–500');
      expect(find.text('₹200–500'), findsOneWidget);
      await tapText(tester, 'Send request to Rahul');

      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(
        find.textContaining('Sent to 1 verified mechanic'),
        findsOneWidget,
      );
      final request = h.requestRepo.requestById('req-0')!;
      expect(request.kind, RequestKind.booking);
      expect(request.problem, Problem.flatTyre);
      expect(request.vehicleId, 'v1');
      expect(h.requestRepo.candidateIdsOf('req-0'), ['mech-rahul']);
      await AppHarness.unmount(tester);
    });

    testWidgets('the form will not send without a problem', (tester) async {
      await clientHarness(tester);
      await go(tester, '/request/new');
      expect(find.text('Find a mechanic'), findsWidgets);
      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);
      // Still on the form.
      expect(find.text('What is wrong?'.toUpperCase()), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the server refusing is shown in plain words', (tester) async {
      final h = await clientHarness(tester);
      h.requestRepo.nextCreateFailure = const Failure(
        FailureKind.invalid,
        'You already have a request in progress. Cancel it first.',
      );
      await go(tester, '/request/new');
      await tapText(tester, 'Flat tyre');
      await tapText(tester, 'Find a mechanic');
      expect(
        find.text('You already have a request in progress. Cancel it first.'),
        findsOneWidget,
      );
      await AppHarness.unmount(tester);
    });
  });

  group('SOS and the searching screen', () {
    testWidgets('holding SOS broadcasts straight away to everyone near', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SosButton)),
      );
      await tester.pump(); // the first frame starts the hold clock
      await tester.pump(const Duration(milliseconds: 1600));
      await gesture.up();
      await AppHarness.settle(tester);

      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(
        find.textContaining('Sent to 3 verified mechanics'),
        findsOneWidget,
      );
      final request = h.requestRepo.requestById('req-0')!;
      expect(request.kind, RequestKind.sos);
      expect(request.addressText, 'Baner, Pune');
      expect(h.requestRepo.candidateIdsOf('req-0'), hasLength(3));
      await AppHarness.unmount(tester);
    });

    testWidgets('a mechanic accepting shows the client who and the rest drop', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await go(tester, '/request/new?sos=1');
      expect(find.text('Looking for a mechanic'), findsOneWidget);

      h.requestRepo.acceptAs('req-0', 'mech-rahul');
      await AppHarness.settle(tester);

      expect(find.text('A mechanic is on it'), findsOneWidget);
      expect(find.text('Rahul Patil'), findsOneWidget);
      expect(find.text('Shivaji Nagar Garage'), findsOneWidget);
      expect(find.text('+91 90•••• 0001'), findsOneWidget);
      expect(find.text('Mechanic accepted'), findsOneWidget);
      expect(
        h.requestRepo.responseOf('req-0', 'mech-imran'),
        CandidateResponse.expired,
      );
      expect(
        h.requestRepo.responseOf('req-0', 'mech-rahul'),
        CandidateResponse.accepted,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('a second request opens the one already in progress', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await go(tester, '/request/new?sos=1');
      await go(tester, '/request/new?sos=1');
      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(h.requestRepo.candidateIdsOf('req-0'), hasLength(3));
      expect(h.requestRepo.requestById('req-1'), isNull);
      await AppHarness.unmount(tester);
    });

    testWidgets('the search widens, then offers a tow or the helpline', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      // Make the third mechanic fall outside the first radius.
      h.nearbyRepo.mechanics[2] = NearbyMechanic(
        userId: 'mech-far',
        fullName: 'Far Farid',
        workshopName: 'Farid Fix',
        point: const LatLng(18.4900, 73.7868), // about 7.7 km away
        phone: '+91 90000 00009',
        ratingAvg: 4.0,
        jobsCount: 5,
      );
      containerOf(tester)
          .read(escalationIntervalProvider.notifier)
          .set(const Duration(seconds: 3));
      await go(tester, '/request/new?sos=1');
      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(
        find.textContaining('Sent to 2 verified mechanics'),
        findsOneWidget,
      );
      expect(find.textContaining('Widening the search in'), findsOneWidget);

      Future<void> waitForEscalations(int n) async {
        for (var i = 0; i < 10 && h.requestRepo.escalateCalls < n; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await AppHarness.settle(tester);
      }

      await waitForEscalations(1);
      expect(h.requestRepo.escalateCalls, 1);
      expect(find.text('Searching wider'), findsOneWidget);
      expect(find.textContaining('within 10 km'), findsOneWidget);
      expect(find.textContaining('1 more mechanic'), findsOneWidget);

      await waitForEscalations(2);
      expect(h.requestRepo.escalateCalls, 2);
      expect(find.text('No one has answered yet'), findsOneWidget);
      expect(find.text('Need help sooner?'), findsOneWidget);

      await tester.tap(find.text('Call highway helpline 1033'));
      await AppHarness.settle(tester);
      expect(
        containerOf(tester).read(demoDialerProvider).history.last.number,
        '1033',
      );
      // The request stays open: no third escalation, still searching.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(h.requestRepo.escalateCalls, 2);
      expect(h.requestRepo.requestById('req-0')!.isSearching, isTrue);
      await AppHarness.unmount(tester);
    });

    testWidgets('cancelling ends the request and lets you go home', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      await go(tester, '/request/new?sos=1');
      await tester.tap(find.text('Cancel request'));
      await AppHarness.settle(tester);
      expect(find.text('Request cancelled'), findsOneWidget);
      expect(
        h.requestRepo.requestById('req-0')!.status,
        RequestStatus.cancelled,
      );
      await tester.tap(find.text('Back to home'));
      await AppHarness.settle(tester);
      expect(find.byType(SosButton), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('mechanic side', () {
    testWidgets('a card shows only approximate data until accepted', (
      tester,
    ) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      h.backend.currentUserId = h.backend.idsByEmail['rahul@example.com'];
      await h.pump(tester);

      expect(find.text('You’re online'), findsWidgets);
      // Mockup C: first name and car, distance, ETA, quote, likely cause.
      expect(find.text('Aarav · Swift'), findsOneWidget);
      expect(find.text('Petrol · Baner, Pune (approx.)'), findsOneWidget);
      expect(find.text('DISTANCE'), findsOneWidget);
      expect(find.text('ARRIVE'), findsOneWidget);
      expect(find.text('₹400–700'), findsOneWidget);
      expect(find.text('Dead battery'), findsOneWidget);
      expect(find.text('“Clicking sound, no lights”'), findsOneWidget);
      expect(find.text('Swipe to accept'), findsOneWidget);
      // Private until accept: no surname, registration or phone number.
      expect(find.textContaining('Shah'), findsNothing);
      expect(find.textContaining('MH12'), findsNothing);
      expect(find.textContaining('98765'), findsNothing);

      // The mechanic cannot read the request row itself.
      expect(h.requestRepo.requestById(rid), isNotNull);
      final fetched = await h.requestRepo.fetch(rid);
      expect(fetched.valueOrNull, isNull);
      await AppHarness.unmount(tester);
    });

    testWidgets('swiping accepts and unlocks the exact details', (
      tester,
    ) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      h.backend.currentUserId = h.backend.idsByEmail['rahul@example.com'];
      await h.pump(tester);

      await tester.ensureVisible(find.byIcon(Icons.arrow_forward_rounded));
      await tester.pump();
      await tester.drag(
        find.byIcon(Icons.arrow_forward_rounded),
        const Offset(600, 0),
      );
      await AppHarness.settle(tester);

      // The offer card hands over to the job screen with the unlocked details.
      expect(find.text('You have the job'), findsOneWidget);
      expect(find.text('Aarav Shah'), findsOneWidget);
      expect(find.text('MH12 AB 4521'), findsOneWidget);
      expect(find.text('+919876504521'), findsOneWidget);
      expect(find.textContaining('18.55900, 73.78680'), findsOneWidget);
      expect(h.requestRepo.requestById(rid)!.status, RequestStatus.accepted);
      await AppHarness.unmount(tester);
    });

    testWidgets('once the job is yours the card gives way to the active job', (
      tester,
    ) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      h.backend.currentUserId = h.backend.idsByEmail['rahul@example.com'];
      await h.pump(tester);
      expect(find.text('Swipe to accept'), findsOneWidget);

      h.requestRepo.acceptAs(rid, h.backend.currentUserId!);
      await AppHarness.settle(tester);
      expect(find.text('Swipe to accept'), findsNothing);
      expect(find.textContaining('You have an active job'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('skip removes the card', (tester) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      final me = h.backend.idsByEmail['rahul@example.com']!;
      h.backend.currentUserId = me;
      await h.pump(tester);
      await tapText(tester, 'Skip');
      expect(find.text('Swipe to accept'), findsNothing);
      expect(h.requestRepo.responseOf(rid, me), CandidateResponse.declined);
      await AppHarness.unmount(tester);
    });

    testWidgets('an offline mechanic is told to go online', (tester) async {
      final h = mechanicHarness(clientId: 'x');
      await clientSendsSos(h);
      final me = h.backend.idsByEmail['rahul@example.com']!;
      h.backend.mechanics[me] = h.backend.mechanics[me]!.copyWith(
        isOnline: false,
      );
      h.backend.currentUserId = me;
      await h.pump(tester);
      expect(
        find.text('Go online to receive nearby requests.'),
        findsOneWidget,
      );
      expect(find.text('Swipe to accept'), findsNothing);
      await AppHarness.unmount(tester);
    });
  });

  group('demo menu', () {
    testWidgets('Bot accepts takes the open request', (tester) async {
      final h = await clientHarness(tester);
      await go(tester, '/request/new?sos=1');
      await go(tester, '/demo');
      await tapText(tester, 'Bot accepts');
      expect(
        find.text('A demo mechanic accepted your request.'),
        findsOneWidget,
      );
      expect(
        h.requestRepo.requestById('req-0')!.status,
        RequestStatus.accepted,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('Bot accepts says so when nothing is searching', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/demo');
      await tapText(tester, 'Bot accepts');
      expect(
        find.text('No request is searching. Send an SOS from Home first.'),
        findsOneWidget,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('the widen timer can be shortened for the demo', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/demo');
      await tapText(tester, '10 s');
      expect(
        containerOf(tester).read(escalationIntervalProvider),
        const Duration(seconds: 10),
      );
      await AppHarness.unmount(tester);
    });
  });
}
