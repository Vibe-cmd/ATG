import 'package:atg/core/models/crash.dart';
import 'package:atg/core/models/emergency.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/models/sms_message.dart';
import 'package:atg/core/services/crash_alert_service.dart';
import 'package:atg/core/services/sms_service.dart';
import 'package:atg/core/utils/result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../helpers/fake_crash.dart';
import '../helpers/fake_places.dart';
import '../helpers/fake_requests.dart';
import '../helpers/fakes.dart';

void main() {
  late FakeBackend backend;
  late FakeRequestRepository requests;
  late FakeEmergencyRepository emergency;
  late FakeCrashRepository crash;
  late CrashAlertService service;
  late String uid;

  const baner = LatLng(18.5590, 73.7868);
  AlertContext context({String? phone = '+91 90000 00200'}) => AlertContext(
    userId: uid,
    name: 'Aarav Kulkarni',
    position: baner,
    areaText: 'Baner, Pune',
    contactName: 'Meera',
    contactPhone: phone,
  );

  setUp(() {
    backend = FakeBackend();
    uid = backend.addAccount(email: 'a@atg.test', password: 'pw');
    backend.emitUser(uid);
    requests = FakeRequestRepository(backend, const []);
    emergency = FakeEmergencyRepository();
    crash = FakeCrashRepository();
    service = CrashAlertService(
      requests: requests,
      emergency: emergency,
      crash: crash,
      sms: SimulatedSmsService(FakeSmsStore(backend)),
    );
  });

  final all = CrashSettings.defaults.copyWith(
    enabled: true,
    alertContact: true,
    autoOpenSos: true,
  );

  group('texts', () {
    test('the link carries the position to five decimals', () {
      expect(
        locationLink(baner),
        'https://maps.google.com/?q=18.55900,73.78680',
      );
    });

    test('the crash alert names the person, the place and the link', () {
      final t = crashAlertText(context());
      expect(t, contains('Aarav Kulkarni'));
      expect(t, contains('may have been in a crash'));
      expect(t, contains('Baner, Pune'));
      expect(t, contains('maps.google.com/?q=18.55900,73.78680'));
      expect(t.length, lessThan(320), reason: 'about two SMS parts');
    });

    test('the SOS alert says what the problem was', () {
      final t = sosAlertText(context(), problem: 'Flat tyre');
      expect(t, contains('sent an SOS (Flat tyre)'));
      expect(t, contains('maps.google.com'));
    });

    test('a missing place leaves no dangling words', () {
      final t = crashAlertText(
        AlertContext(userId: uid, name: 'Aarav', position: baner),
      );
      expect(t, isNot(contains('near')));
    });
  });

  group('the countdown ran out', () {
    test(
      'creates the accident SOS, logs both events and texts the contact',
      () async {
        final r = await service.onSosSent(
          all,
          context(),
          peakG: 6.2,
          stillnessOk: true,
        );
        expect(r.requestId, isNotNull);
        final req = requests.requestById(r.requestId!)!;
        expect(req.problem, Problem.accident);
        expect(req.kind, RequestKind.sos);
        expect(req.triage['source'], 'crash_detect');

        expect(emergency.events, hasLength(1));
        expect(emergency.events.single.kind, EmergencyKind.crash);
        expect(emergency.events.single.source, EmergencySource.crashDetect);
        expect(emergency.events.single.position, baner);

        expect(crash.events, hasLength(1));
        expect(crash.events.single.outcome, CrashOutcome.sosSent);
        expect(crash.events.single.peakG, 6.2);
        expect(crash.events.single.requestId, r.requestId);

        final sms = backend.smsFor(uid);
        expect(sms, hasLength(1));
        expect(sms.single.kind, SmsKind.alert);
        expect(sms.single.toPhone, '+91 90000 00200');
        expect(sms.single.body, contains('maps.google.com'));
        expect(r.smsSent, isTrue);
        expect(r.eventLogged && r.crashLogged, isTrue);
      },
    );

    test(
      'without auto-open no request is made, but the rest still happens',
      () async {
        final r = await service.onSosSent(
          all.copyWith(autoOpenSos: false),
          context(),
          peakG: 5,
          stillnessOk: true,
        );
        expect(r.requestId, isNull);
        expect(r.requestSkipped, isTrue);
        expect(requests.allRequests, isEmpty);
        expect(backend.smsFor(uid), hasLength(1));
        expect(crash.events.single.requestId, isNull);
      },
    );

    test('with contact alerts off no SMS is written', () async {
      final r = await service.onSosSent(
        all.copyWith(alertContact: false),
        context(),
        peakG: 5,
        stillnessOk: true,
      );
      expect(r.smsSent, isFalse);
      expect(r.contactMissing, isFalse);
      expect(backend.smsFor(uid), isEmpty);
    });

    test('with no trusted contact the response says so', () async {
      final r = await service.onSosSent(
        all,
        context(phone: null),
        peakG: 5,
        stillnessOk: true,
      );
      expect(r.contactMissing, isTrue);
      expect(r.smsSent, isFalse);
      expect(r.requestId, isNotNull, reason: 'the SOS still goes out');
    });

    test('a failed SOS request does not stop the SMS or the log', () async {
      requests.nextCreateFailure = const Failure(
        FailureKind.network,
        'offline',
      );
      final r = await service.onSosSent(
        all,
        context(),
        peakG: 5,
        stillnessOk: true,
      );
      expect(r.requestId, isNull);
      expect(r.requestFailure?.message, 'offline');
      expect(r.smsSent, isTrue);
      expect(emergency.events, hasLength(1));
      expect(crash.events, hasLength(1));
    });

    test('an open request already exists: the other steps still run', () async {
      await requests.create(
        NewRequest(
          kind: RequestKind.sos,
          problem: Problem.flatTyre,
          position: baner,
        ),
      );
      final r = await service.onSosSent(
        all,
        context(),
        peakG: 5,
        stillnessOk: true,
      );
      expect(r.requestFailure, isNotNull);
      expect(r.smsSent, isTrue);
    });

    test('failed logs are reported, not thrown', () async {
      emergency.logFailure = const Failure(FailureKind.network, 'x');
      crash.logFailure = const Failure(FailureKind.network, 'x');
      final r = await service.onSosSent(
        all,
        context(),
        peakG: 5,
        stillnessOk: true,
      );
      expect(r.eventLogged, isFalse);
      expect(r.crashLogged, isFalse);
      expect(r.smsSent, isTrue);
    });
  });

  group('the other outcomes', () {
    test('a cancelled countdown only writes the crash log', () async {
      await service.onCancelled(peakG: 4.4, stillnessOk: true);
      expect(crash.events.single.outcome, CrashOutcome.cancelled);
      expect(requests.allRequests, isEmpty);
      expect(emergency.events, isEmpty);
      expect(backend.smsFor(uid), isEmpty);
    });

    test('a test run sends nothing and is logged as a test', () async {
      await service.onTestFinished(peakG: 2.8, stillnessOk: true);
      expect(crash.events.single.outcome, CrashOutcome.test);
      expect(requests.allRequests, isEmpty);
      expect(emergency.events, isEmpty);
      expect(backend.smsFor(uid), isEmpty);
    });
  });

  group('a normal SOS', () {
    test('texts the contact when contact alerts are on', () async {
      final sent = await service.onManualSos(
        all,
        context(),
        problem: 'Flat tyre',
      );
      expect(sent, isTrue);
      expect(backend.smsFor(uid).single.body, contains('sent an SOS'));
      expect(requests.allRequests, isEmpty, reason: 'the request is the SOS');
    });

    test(
      'does nothing when contact alerts are off or there is no contact',
      () async {
        expect(
          await service.onManualSos(
            all.copyWith(alertContact: false),
            context(),
          ),
          isFalse,
        );
        expect(await service.onManualSos(all, context(phone: '  ')), isFalse);
        expect(backend.smsFor(uid), isEmpty);
      },
    );
  });
}
