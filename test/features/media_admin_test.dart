import 'package:atg/app.dart';
import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/emergency.dart';
import 'package:atg/core/models/place.dart' show FuelOption;
import 'package:atg/core/router/app_router.dart';
import 'package:atg/core/services/document_image_source.dart';
import 'package:atg/core/utils/result.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/fake_media.dart';
import 'phase3_flow_test.dart'
    show clientHarness, clientSendsSos, mechanicHarness;

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AtgApp)));

Future<void> _go(WidgetTester tester, String location) async {
  _container(tester).read(routerProvider).push(location);
  await AppHarness.settle(tester);
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 5400);
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await AppHarness.settle(tester);
}

void main() {
  group('photo and voice note in the request builder', () {
    testWidgets('both are optional and the card says who can see them', (
      tester,
    ) async {
      await clientHarness(tester);
      _tall(tester);
      await _go(tester, '/request/new');
      expect(find.byKey(const ValueKey('attach-media')), findsOneWidget);
      expect(
        find.text(
          'Only the mechanic who accepts your request can see or hear these.',
        ),
        findsOneWidget,
      );
      // Nothing attached: the request goes without media.
      await _tap(tester, 'Flat tyre');
      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);
      expect(find.text('Looking for a mechanic'), findsOneWidget);
    });

    testWidgets('a photo and a voice note are uploaded with the request', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      _tall(tester);
      await _go(tester, '/request/new');

      await _tap(tester, 'Add a photo');
      expect(find.text('Photo added'), findsOneWidget);
      expect(find.byKey(const ValueKey('attached-photo')), findsOneWidget);

      await _tap(tester, 'Record a voice note');
      expect(find.textContaining('Recording'), findsOneWidget);
      expect(h.voiceRecorder.recording, isTrue);
      await _tap(tester, 'Stop');
      expect(h.voiceRecorder.recording, isFalse);
      expect(find.text('Voice note 0:03'), findsOneWidget);

      await _tap(tester, 'Flat tyre');
      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);

      final uid = h.backend.currentUserId!;
      expect(
        h.mediaRepo.files.keys,
        unorderedEquals(['$uid/req-0/photo.png', '$uid/req-0/voice.wav']),
      );
      final r = h.requestRepo.requestById('req-0')!;
      expect(r.photoPath, '$uid/req-0/photo.png');
      expect(r.voicePath, '$uid/req-0/voice.wav');
    });

    testWidgets('Remove takes a photo or a note back off', (tester) async {
      final h = await clientHarness(tester);
      _tall(tester);
      await _go(tester, '/request/new');
      await _tap(tester, 'Add a photo');
      await _tap(tester, 'Record a voice note');
      await _tap(tester, 'Stop');
      expect(find.text('Remove'), findsNWidgets(2));
      await tester.tap(find.text('Remove').first);
      await AppHarness.settle(tester);
      await tester.tap(find.text('Remove').first);
      await AppHarness.settle(tester);
      expect(find.text('Add a photo'), findsOneWidget);
      expect(find.text('Record a voice note'), findsOneWidget);

      await _tap(tester, 'Flat tyre');
      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);
      expect(h.mediaRepo.files, isEmpty);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final h = await clientHarness(tester);
      _tall(tester);
      h.photoPicker.cancel = true;
      await _go(tester, '/request/new');
      await _tap(tester, 'Add a photo');
      expect(h.photoPicker.picks, 1);
      expect(find.text('Photo added'), findsNothing);
      expect(find.text('Add a photo'), findsOneWidget);
    });

    testWidgets('a refused microphone says so and keeps the other option', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      _tall(tester);
      h.voiceRecorder.permission = false;
      await _go(tester, '/request/new');
      await _tap(tester, 'Record a voice note');
      expect(
        find.textContaining('The microphone is off for this app'),
        findsOneWidget,
      );
      expect(find.textContaining('Recording'), findsNothing);
      await _tap(tester, 'Add a photo');
      expect(find.text('Photo added'), findsOneWidget);
    });

    testWidgets('if the upload fails the request still stands, and says so', (
      tester,
    ) async {
      final h = await clientHarness(tester);
      _tall(tester);
      h.mediaRepo.uploadFailure = const Failure(
        FailureKind.network,
        'Check your connection.',
      );
      await _go(tester, '/request/new');
      await _tap(tester, 'Add a photo');
      await _tap(tester, 'Flat tyre');
      await tester.tap(find.text('Find a mechanic').last);
      await AppHarness.settle(tester);
      expect(find.text('Looking for a mechanic'), findsOneWidget);
      expect(h.requestRepo.allRequests, hasLength(1));
      expect(
        find.textContaining(
          'Your request was sent, but the photo or voice note was not',
        ),
        findsOneWidget,
      );
    });
  });

  group('the mechanic sees the media only after accepting', () {
    testWidgets(
      'a candidate cannot read the files; the assigned mechanic can',
      (tester) async {
        final h = mechanicHarness(clientId: 'x');
        final rid = await clientSendsSos(h);
        final client = h.backend.idsByEmail['aarav@example.com']!;
        final mech = h.backend.idsByEmail['rahul@example.com']!;
        final recorder = FakeVoiceRecorder();
        await recorder.start();
        await h.mediaRepo.upload(
          userId: client,
          requestId: rid,
          photo: await FakePhotoPicker().pick(ImageOrigin.sample),
          voice: await recorder.stop(),
        );
        final photo = '$client/$rid/photo.png';

        // The client reads their own file.
        h.backend.currentUserId = client;
        expect((await h.mediaRepo.download(photo)) is Ok, isTrue);
        // A candidate who has not accepted does not.
        h.backend.currentUserId = mech;
        expect((await h.mediaRepo.download(photo)) is Err, isTrue);
        // After accepting, the mechanic does.
        h.requestRepo.acceptAs(rid, mech);
        expect((await h.mediaRepo.download(photo)) is Ok, isTrue);
        // Someone else never does.
        h.backend.currentUserId = 'someone-else';
        expect((await h.mediaRepo.download(photo)) is Err, isTrue);
      },
    );

    testWidgets('the job screen shows the photo and plays the voice note', (
      tester,
    ) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      final client = h.backend.idsByEmail['aarav@example.com']!;
      final mech = h.backend.idsByEmail['rahul@example.com']!;
      final recorder = FakeVoiceRecorder();
      await recorder.start();
      await h.mediaRepo.upload(
        userId: client,
        requestId: rid,
        photo: await FakePhotoPicker().pick(ImageOrigin.sample),
        voice: await recorder.stop(),
      );
      h.requestRepo.acceptAs(rid, mech);
      h.backend.currentUserId = mech;
      await h.pump(tester);
      _tall(tester);
      await _go(tester, '/m/job/$rid');

      expect(find.text('FROM THE CLIENT'), findsOneWidget);
      expect(find.byKey(const ValueKey('request-photo')), findsOneWidget);
      expect(find.byKey(const ValueKey('request-voice')), findsOneWidget);
      await tester.tap(find.text('Play voice note'));
      await AppHarness.settle(tester);
      expect(h.voicePlayer.played, hasLength(1));
      expect(find.text('Stop'), findsOneWidget);
    });

    testWidgets('a job with no media shows no media card', (tester) async {
      final h = mechanicHarness(clientId: 'x');
      final rid = await clientSendsSos(h);
      final mech = h.backend.idsByEmail['rahul@example.com']!;
      h.requestRepo.acceptAs(rid, mech);
      h.backend.currentUserId = mech;
      await h.pump(tester);
      _tall(tester);
      await _go(tester, '/m/job/$rid');
      expect(find.byKey(const ValueKey('request-media')), findsNothing);
    });
  });

  group('admin master data', () {
    Future<AppHarness> adminHarness(WidgetTester tester) async {
      final h = AppHarness();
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
      _tall(tester);
      await tester.pump();
      return h;
    }

    testWidgets('is reached from the queue and lists rates and numbers', (
      tester,
    ) async {
      await adminHarness(tester);
      await _tap(tester, 'Master data');
      expect(find.text('FUEL RATES (DEMO VALUES)'), findsOneWidget);
      expect(find.text('Petrol'), findsOneWidget);
      expect(find.text('Diesel'), findsOneWidget);
      expect(find.text('EMERGENCY NUMBERS'), findsOneWidget);
      // The kind as a title, and the name on the tile in its field.
      expect(find.text('Ambulance'), findsWidgets);
      expect(find.text('Highway helpline'), findsOneWidget);
    });

    testWidgets('a saved rate is what the next order costs', (tester) async {
      final h = await adminHarness(tester);
      await _go(tester, '/a/master');
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '110');
      await tester.enterText(fields.at(1), '60');
      await tester.tap(find.text('Save').first);
      await AppHarness.settle(tester);
      expect(find.text('Saved.'), findsOneWidget);
      final rate = h.requestRepo.rates[FuelOption.petrol]!;
      expect(rate.pricePerLitre, 110);
      expect(rate.deliveryFee, 60);
      expect(rate.total(5), 610);
    });

    testWidgets('a bad rate is refused before it is sent', (tester) async {
      final h = await adminHarness(tester);
      await _go(tester, '/a/master');
      await tester.enterText(find.byType(TextField).at(0), '0');
      await tester.tap(find.text('Save').first);
      await AppHarness.settle(tester);
      expect(
        find.text('The price per litre is more than 0 and at most 500.'),
        findsOneWidget,
      );
      expect(h.requestRepo.rates[FuelOption.petrol]!.pricePerLitre, 104.5);
      await tester.enterText(find.byType(TextField).at(0), '104.5');
      await tester.enterText(find.byType(TextField).at(1), '2000');
      await tester.tap(find.text('Save').first);
      await AppHarness.settle(tester);
      expect(find.text('The delivery fee is 0 to 1000.'), findsOneWidget);
    });

    testWidgets('a server refusal is shown, not hidden', (tester) async {
      final h = await adminHarness(tester);
      h.fuelRepo.setFailure = const Failure(
        FailureKind.permission,
        'Only admins can change rates.',
      );
      await _go(tester, '/a/master');
      await tester.tap(find.text('Save').first);
      await AppHarness.settle(tester);
      expect(find.text('Only admins can change rates.'), findsOneWidget);
      expect(find.text('Saved.'), findsNothing);
    });

    testWidgets('an emergency number can be changed, and bad ones cannot', (
      tester,
    ) async {
      final h = await adminHarness(tester);
      await _go(tester, '/a/master');
      // Fields: petrol (2), diesel (2), then name and number per emergency kind.
      final ambulanceNumber = find.byType(TextField).at(7);
      await tester.enterText(ambulanceNumber, '12');
      // Save buttons: petrol, diesel, general, ambulance...
      await tester.tap(find.text('Save').at(3));
      await AppHarness.settle(tester);
      expect(find.text('A number is 3 to 5 digits.'), findsOneWidget);
      expect(
        h.emergencyRepo.rows
            .firstWhere((r) => r.kind == EmergencyKind.ambulance)
            .number,
        '108',
      );

      await tester.enterText(ambulanceNumber, '109');
      await tester.tap(find.text('Save').at(3));
      await AppHarness.settle(tester);
      expect(find.text('Saved.'), findsOneWidget);
      expect(
        h.emergencyRepo.rows
            .firstWhere((r) => r.kind == EmergencyKind.ambulance)
            .number,
        '109',
      );
    });
  });
}
