import 'package:atg/app.dart';
import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/mechanic.dart';
import 'package:atg/core/models/vehicle.dart';
import 'package:atg/core/services/location_service.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/widgets/glass/glass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/ui.dart';

Future<AppHarness> signedIn(
  WidgetTester tester, {
  List<AppRole> roles = const [AppRole.client],
  AppRole active = AppRole.client,
  AppHarness? harness,
}) async {
  final h = harness ?? AppHarness();
  final id = h.backend.addAccount(
    email: 'aarav@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Aarav Shah',
    roles: roles,
    activeRole: active,
  );
  h.backend.currentUserId = id;
  await h.pump(tester);
  return h;
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AtgApp)));

Vehicle seed(
  AppHarness h, {
  String id = 'v1',
  String make = 'Maruti Suzuki',
  String model = 'Swift',
  String reg = 'MH12 AB 4521',
  bool isDefault = true,
  DateTime? insurance,
}) {
  final v = Vehicle(
    id: id,
    ownerId: h.backend.currentUserId!,
    kind: VehicleKind.car,
    make: make,
    model: model,
    fuel: FuelType.petrol,
    regNumber: reg,
    isDefault: isDefault,
    insuranceExpiry: insurance,
  );
  h.backend.vehicles.add(v);
  return v;
}

Future<void> openGarage(WidgetTester tester) async {
  await tester.tap(find.text('A').first); // avatar → profile
  await AppHarness.settle(tester);
  await tapText(tester, 'My garage');
}

void main() {
  mechanicTests();
  adminTests();

  group('home', () {
    testWidgets('an empty garage invites you to add a vehicle', (tester) async {
      await signedIn(tester);
      expect(find.text('Add your vehicle'), findsOneWidget);
      expect(find.textContaining('not alone'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the vehicle chip updates when the simulated position moves', (
      tester,
    ) async {
      final h = AppHarness();
      // Seed before the app starts so the garage loads with the vehicle.
      final id = h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Aarav Shah',
      );
      h.backend.currentUserId = id;
      seed(h);
      await h.pump(tester);

      expect(find.text('Swift · MH12 AB 4521'), findsOneWidget);
      expect(find.textContaining('Baner, Pune'), findsOneWidget);

      final sim = containerOf(
        tester,
      ).read(locationServiceProvider) as SimLocationService;
      sim.setPosition(const LatLng(18.4575, 73.8677)); // Katraj
      await AppHarness.settle(tester);
      expect(find.textContaining('Katraj, Pune'), findsOneWidget);
      expect(find.textContaining('Baner, Pune'), findsNothing);

      sim.setPosition(const LatLng(19.0760, 72.8777)); // Mumbai
      await AppHarness.settle(tester);
      expect(find.textContaining('Outside Pune'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('garage', () {
    testWidgets('adds a vehicle; the first one becomes the default', (
      tester,
    ) async {
      final h = await signedIn(tester);
      await openGarage(tester);
      expect(find.text('No vehicles yet'), findsOneWidget);
      await tapText(tester, 'Add a vehicle');
      await enter(tester, 'Make', 'Maruti Suzuki');
      await enter(tester, 'Model', 'Swift');
      await enter(tester, 'Registration number', 'mh12 ab 4521');
      await tapText(tester, 'Save vehicle');

      expect(h.backend.vehicles, hasLength(1));
      final v = h.backend.vehicles.single;
      expect(v.regNumber, 'MH12 AB 4521');
      expect(v.isDefault, isTrue);
      expect(find.text('Swift · MH12 AB 4521'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('validates before saving and does not call the server', (
      tester,
    ) async {
      final h = await signedIn(tester);
      await openGarage(tester);
      await tapText(tester, 'Add a vehicle');
      await tapText(tester, 'Save vehicle');
      expect(h.backend.vehicles, isEmpty);
      expect(find.text('Please enter the make'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('a duplicate registration number is refused calmly', (
      tester,
    ) async {
      final h = AppHarness();
      final id = h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Aarav Shah',
      );
      h.backend.currentUserId = id;
      seed(h);
      await h.pump(tester);
      await openGarage(tester);
      await tapText(tester, 'Add a vehicle');
      await enter(tester, 'Make', 'Tata');
      await enter(tester, 'Model', 'Nexon');
      await enter(tester, 'Registration number', 'MH12AB4521');
      await tapText(tester, 'Save vehicle');
      expect(find.textContaining('already in your garage'), findsOneWidget);
      expect(h.backend.vehicles, hasLength(1));
      await AppHarness.unmount(tester);
    });

    testWidgets('shows "Expires in N days" on the garage list', (tester) async {
      final h = AppHarness();
      final id = h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Aarav Shah',
      );
      h.backend.currentUserId = id;
      final in10 = DateTime.now().add(const Duration(days: 10));
      seed(h, insurance: DateTime(in10.year, in10.month, in10.day));
      await h.pump(tester);
      await openGarage(tester);
      expect(find.textContaining('Expires in 10 days'), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('makes another vehicle the default, then removes the default', (
      tester,
    ) async {
      final h = AppHarness();
      final id = h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Aarav Shah',
      );
      h.backend.currentUserId = id;
      seed(h);
      seed(
        h,
        id: 'v2',
        model: 'Nexon',
        make: 'Tata',
        reg: 'MH14 CD 7788',
        isDefault: false,
      );
      await h.pump(tester);
      await openGarage(tester);

      await tapText(tester, 'Nexon · MH14 CD 7788');
      await tapText(tester, 'Make default');
      expect(h.backend.vehicles.singleWhere((v) => v.isDefault).id, 'v2');
      expect(find.text('Make default'), findsNothing);

      await tapText(tester, 'Remove');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Remove'),
        ),
      );
      await AppHarness.settle(tester);
      expect(h.backend.vehicles.map((v) => v.id), ['v1']);
      expect(h.backend.vehicles.single.isDefault, isTrue); // promoted
      await AppHarness.unmount(tester);
    });
  });
}

AppHarness _mechanicHarness({
  Verification verification = Verification.approved,
  String? reason,
  List<ReviewStatus> docStatuses = const [
    ReviewStatus.approved,
    ReviewStatus.approved,
    ReviewStatus.approved,
  ],
  List<AppRole> roles = const [AppRole.client, AppRole.mechanic],
  AppRole active = AppRole.mechanic,
}) {
  final h = AppHarness();
  final id = h.backend.addAccount(
    email: 'rahul@example.com',
    password: 'x12345678',
    phoneVerified: true,
    fullName: 'Rahul Patil',
    roles: roles,
    activeRole: active,
  );
  h.backend.currentUserId = id;
  h.backend.mechanics[id] = MechanicProfile(
    userId: id,
    workshopName: 'Shivaji Nagar Garage',
    verification: verification,
    rejectReason: reason,
    area: 'Shivajinagar',
    experienceYears: 9,
    specialitySlugs: const ['flat_tyre', 'dead_battery'],
    vehicleKinds: const [VehicleKind.car],
    serviceRadiusKm: 6,
    submittedAt: DateTime(2026, 12, 14),
  );
  for (var i = 0; i < docStatuses.length; i++) {
    h.backend.documents.add(
      MechanicDocument(
        id: 'doc-$i',
        mechanicId: id,
        docType: DocType.values[i],
        filePath: '$id/${DocType.values[i].db}.png',
        reviewStatus: docStatuses[i],
        note: docStatuses[i] == ReviewStatus.rejected ? 'Blurry photo' : null,
      ),
    );
  }
  return h;
}

void mechanicTests() {
  group('mechanic registration', () {
    testWidgets('a client registers, lands in pending, and is now a mechanic', (
      tester,
    ) async {
      final h = await signedIn(tester);
      await tester.tap(find.text('A').first);
      await AppHarness.settle(tester);
      await tapText(tester, 'Become a mechanic');
      expect(find.text('Step 1 of 4'), findsOneWidget);

      // Step 1: an empty form is refused, a filled one moves on.
      await tapText(tester, 'Next');
      expect(find.text('Step 1 of 4'), findsOneWidget);
      await enter(tester, 'Workshop name', 'Shivaji Nagar Garage');
      await enter(tester, 'Years of experience', '9');
      await tapText(tester, 'Next');
      expect(find.text('Step 2 of 4'), findsOneWidget);

      // Step 2: pick a skill.
      await tapText(tester, 'Next');
      expect(find.text('Choose at least one.'), findsOneWidget);
      await tapText(tester, 'Flat tyre');
      await tapText(tester, 'Next');
      expect(find.text('Step 3 of 4'), findsOneWidget);

      // Step 3: both required documents.
      await tapText(tester, 'Next');
      expect(h.backend.mechanics, isEmpty);
      await tapText(tester, 'Add government id');
      await tapText(tester, 'Add trade certificate');
      await tapText(tester, 'Next');
      expect(find.text('Step 4 of 4'), findsOneWidget);

      // Step 4: selfie, then send.
      await tapText(tester, 'Add selfie');
      await tapText(tester, 'Send for review');

      final m = h.backend.mechanics.values.single;
      expect(m.verification, Verification.pending);
      expect(m.workshopName, 'Shivaji Nagar Garage');
      expect(m.specialitySlugs, ['flat_tyre']);
      expect(h.backend.documents.map((d) => d.docType).toSet(), {
        DocType.govtId,
        DocType.tradeCert,
        DocType.selfie,
      });
      final p = h.backend.profiles.values.single;
      expect(p.roles, contains(AppRole.mechanic));
      expect(p.activeRole, AppRole.mechanic);
      expect(find.text('We’re reviewing your application'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('a pending mechanic cannot go online', (tester) async {
      final h = _mechanicHarness(
        verification: Verification.pending,
        docStatuses: [
          ReviewStatus.pending,
          ReviewStatus.pending,
          ReviewStatus.pending,
        ],
      );
      await h.pump(tester);
      expect(find.text('We’re reviewing your application'), findsOneWidget);
      expect(find.text('Go online'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('a rejected mechanic sees the reason and can resubmit', (
      tester,
    ) async {
      final h = _mechanicHarness(
        verification: Verification.rejected,
        reason: 'Trade certificate is blurry',
        docStatuses: [
          ReviewStatus.approved,
          ReviewStatus.rejected,
          ReviewStatus.approved,
        ],
      );
      await h.pump(tester);
      expect(find.text('We need a few changes'), findsOneWidget);
      expect(find.textContaining('Trade certificate is blurry'), findsWidgets);

      await tapText(tester, 'Fix and resubmit');
      expect(find.text('Update your application'), findsOneWidget);
      expect(
        find.textContaining('Trade certificate is blurry'),
        findsOneWidget,
      );

      // Walk through with the details already filled in.
      await tapText(tester, 'Next');
      await tapText(tester, 'Next');
      // Government ID and the trade certificate both show "Replace"; the
      // rejected trade certificate is the second card.
      final replace = find.text('Replace').at(1);
      await tester.ensureVisible(replace);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(replace);
      await AppHarness.settle(tester);
      await tapText(tester, 'Next');
      await tapText(tester, 'Resubmit for review');

      final m = h.backend.mechanics.values.single;
      expect(m.verification, Verification.pending);
      expect(
        h.backend.documents
            .singleWhere((d) => d.docType == DocType.tradeCert)
            .reviewStatus,
        ReviewStatus.pending,
      );
      expect(find.text('We’re reviewing your application'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an approved mechanic can go online and offline', (
      tester,
    ) async {
      final h = _mechanicHarness();
      await h.pump(tester);
      expect(find.text('Go online'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await AppHarness.settle(tester);
      expect(h.backend.mechanics.values.single.isOnline, isTrue);
      expect(find.text('You’re online'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await AppHarness.settle(tester);
      expect(h.backend.mechanics.values.single.isOnline, isFalse);
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'switching back to Mechanic shows an approval made while away',
      (tester) async {
        // Phase 7a: on one phone the presenter approves themselves as admin,
        // then switches to Mechanic. The screen must not keep "Pending".
        final h = _mechanicHarness(
          verification: Verification.pending,
          docStatuses: const [
            ReviewStatus.pending,
            ReviewStatus.pending,
            ReviewStatus.pending,
          ],
        );
        await h.pump(tester);
        expect(find.textContaining('reviewing your application'), findsOne);

        await tapText(tester, 'Switch role');
        await tester.tap(find.text('Client'));
        await AppHarness.settle(tester);
        expect(find.byType(SosButton), findsOneWidget);

        // The admin approval happens on the server meanwhile.
        final id = h.backend.mechanics.keys.single;
        h.backend.mechanics[id] = h.backend.mechanics[id]!.copyWith(
          verification: Verification.approved,
        );

        await tester.tap(find.text('R').first); // avatar → profile
        await AppHarness.settle(tester);
        await tapText(tester, 'Switch');
        await tester.tap(find.text('Mechanic').last);
        await AppHarness.settle(tester);
        expect(find.text('Go online'), findsOneWidget);
        expect(find.textContaining('reviewing your application'), findsNothing);
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('a suspended mechanic is told and cannot go online', (
      tester,
    ) async {
      final h = _mechanicHarness(
        verification: Verification.suspended,
        reason: 'Customer complaint under review',
      );
      await h.pump(tester);
      expect(find.text('Your account is suspended'), findsOneWidget);
      expect(find.text('Go online'), findsNothing);
      await AppHarness.unmount(tester);
    });
  });
}

void adminTests() {
  group('admin verification', () {
    Future<(AppHarness, String)> adminWithApplicant(WidgetTester tester) async {
      final h = AppHarness();
      final applicant = h.backend.addAccount(
        email: 'rahul@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Rahul Patil',
        roles: const [AppRole.client, AppRole.mechanic],
      );
      h.backend.mechanics[applicant] = MechanicProfile(
        userId: applicant,
        workshopName: 'Shivaji Nagar Garage',
        verification: Verification.pending,
        area: 'Shivajinagar',
        experienceYears: 9,
        specialitySlugs: const ['flat_tyre'],
        vehicleKinds: const [VehicleKind.car],
        serviceRadiusKm: 6,
        submittedAt: DateTime(2026, 12, 14),
      );
      for (var i = 0; i < 3; i++) {
        h.backend.documents.add(
          MechanicDocument(
            id: 'doc-$i',
            mechanicId: applicant,
            docType: DocType.values[i],
            filePath: '$applicant/${DocType.values[i].db}.png',
            reviewStatus: ReviewStatus.pending,
          ),
        );
      }
      final admin = h.backend.addAccount(
        email: 'admin@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Asha Admin',
        roles: const [AppRole.client, AppRole.admin],
        activeRole: AppRole.admin,
      );
      h.backend.currentUserId = admin;
      await h.pump(tester);
      return (h, applicant);
    }

    testWidgets('the queue lists a pending application with its progress', (
      tester,
    ) async {
      await adminWithApplicant(tester);
      expect(find.text('Verification queue'), findsOneWidget);
      expect(find.text('Shivaji Nagar Garage'), findsOneWidget);
      expect(find.text('0/3 docs approved'), findsOneWidget);
      expect(find.text('Pending review · 1'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'approve stays locked until every required document is approved',
      (tester) async {
        final (h, applicant) = await adminWithApplicant(tester);
        await tapText(tester, 'Shivaji Nagar Garage');
        expect(find.text('Approve mechanic'), findsOneWidget);
        expect(
          find.textContaining('Approve the government ID, trade certificate'),
          findsOneWidget,
        );
        // Tapping the disabled button changes nothing.
        await scrollTo(tester, 'Approve mechanic');
        await tester.tap(find.text('Approve mechanic'));
        await AppHarness.settle(tester);
        expect(
          h.backend.mechanics[applicant]!.verification,
          Verification.pending,
        );

        for (var i = 0; i < 3; i++) {
          final approve = find.text('Approve').first;
          await tester.ensureVisible(approve);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(approve);
          await AppHarness.settle(tester);
        }
        expect(
          h.backend.documents.every(
            (d) => d.reviewStatus == ReviewStatus.approved,
          ),
          isTrue,
        );
        await tapText(tester, 'Approve mechanic');
        expect(
          h.backend.mechanics[applicant]!.verification,
          Verification.approved,
        );
        expect(h.backend.adminActions, contains('verification_approved'));
        expect(
          h.backend.adminActions.where((a) => a == 'document_approved'),
          hasLength(3),
        );
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('rejecting needs a reason, then the mechanic is sent back', (
      tester,
    ) async {
      final (h, applicant) = await adminWithApplicant(tester);
      await tapText(tester, 'Shivaji Nagar Garage');
      await tapText(tester, 'Reject application');
      // The sheet's own button is the last one on screen. An empty reason is
      // refused.
      await tester.tap(find.text('Reject application').last);
      await AppHarness.settle(tester);
      expect(find.text('Please give a reason'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Photos are blurry');
      await tester.tap(find.text('Reject application').last);
      await AppHarness.settle(tester);

      final m = h.backend.mechanics[applicant]!;
      expect(m.verification, Verification.rejected);
      expect(m.rejectReason, 'Photos are blurry');
      expect(h.backend.adminActions, contains('verification_rejected'));
      await AppHarness.unmount(tester);
    });
  });
}
