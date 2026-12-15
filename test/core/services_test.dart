import 'package:atg/core/config/app_config.dart';
import 'package:atg/core/data/pune_areas.dart';
import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/profile.dart';
import 'package:atg/core/models/sms_message.dart';
import 'package:atg/core/services/crash_sensor_service.dart';
import 'package:atg/core/services/dialer_service.dart';
import 'package:atg/core/services/location_service.dart';
import 'package:atg/core/services/payment_service.dart';
import 'package:atg/core/services/places_service.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/services/realtime_service.dart';
import 'package:atg/core/services/routing_service.dart';
import 'package:atg/core/services/sms_service.dart';
import 'package:atg/core/utils/geo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../helpers/fakes.dart';

ProviderContainer containerFor(SimProfile profile) {
  final c = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(
        AppConfig(
          supabaseUrl: 'https://x.supabase.co',
          supabaseAnonKey: 'k',
          simProfile: profile,
        ),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('safety rule: the dialer', () {
    test('in the demo profile the dialer is the fake one', () {
      final c = containerFor(SimProfile.demo);
      expect(c.read(dialerServiceProvider), isA<DemoDialer>());
    });

    test('switching the profile at runtime swaps the dialer', () {
      final c = containerFor(SimProfile.demo);
      expect(c.read(dialerServiceProvider), isA<DemoDialer>());
      c.read(simProfileProvider.notifier).set(SimProfile.live);
      expect(c.read(dialerServiceProvider), isA<UrlLauncherDialer>());
      c.read(simProfileProvider.notifier).set(SimProfile.demo);
      expect(c.read(dialerServiceProvider), isA<DemoDialer>());
    });

    test('the demo dialer records calls and never dials', () async {
      final c = containerFor(SimProfile.demo);
      final dialer = c.read(dialerServiceProvider);
      final calls = <DemoCall>[];
      final sub = c.read(demoDialerProvider).calls.listen(calls.add);
      addTearDown(sub.cancel);

      // 112 and 108 must be safe: nothing here can reach a phone.
      await dialer.dial('112', label: 'Emergency 112');
      await dialer.dial('108', label: 'Ambulance');
      await Future<void>.delayed(Duration.zero);

      expect(calls.map((c) => c.number), ['112', '108']);
      expect(calls.first.label, 'Emergency 112');
      expect(c.read(demoDialerProvider).history, hasLength(2));
    });
  });

  group('providers pick simulated services in the demo profile', () {
    test('location, routing, places, payment, sensor', () {
      final c = containerFor(SimProfile.demo);
      expect(c.read(locationServiceProvider), isA<SimLocationService>());
      expect(c.read(routingServiceProvider), isA<StraightLineRoutingService>());
      expect(c.read(placesServiceProvider), isA<CachedPlacesService>());
      expect(c.read(paymentServiceProvider), isA<SimulatedPaymentService>());
      expect(c.read(crashSensorServiceProvider), isA<SimulatedImpactSensor>());
    });

    test(
      'live implementations that are not built yet throw UnimplementedError',
      () {
        final c = containerFor(SimProfile.live);
        expect(
          () => c.read(locationServiceProvider).current,
          throwsUnimplementedError,
        );
        expect(
          () => c
              .read(routingServiceProvider)
              .route(const LatLng(0, 0), const LatLng(1, 1)),
          throwsUnimplementedError,
        );
        expect(
          () => c
              .read(placesServiceProvider)
              .nearby(PlaceKind.fuel, const LatLng(0, 0)),
          throwsUnimplementedError,
        );
        expect(
          () => c
              .read(paymentServiceProvider)
              .pay(amount: 1, method: PayMethod.cash),
          throwsUnimplementedError,
        );
        expect(
          () => c.read(crashSensorServiceProvider).gForce,
          throwsUnimplementedError,
        );
        expect(
          () => c.read(realtimeServiceProvider).subscribe('x'),
          throwsUnimplementedError,
        );
      },
    );
  });

  group('SimLocationService', () {
    test('starts in Baner and moves on setPosition', () async {
      final s = SimLocationService();
      expect(s.current, defaultPunePosition);
      final seen = <LatLng>[];
      final sub = s.changes.listen(seen.add);
      s.setPosition(puneAreas[1].point);
      await Future<void>.delayed(Duration.zero);
      expect(s.current, puneAreas[1].point);
      expect(seen, [puneAreas[1].point]);
      await sub.cancel();
      s.dispose();
    });
  });

  group('StraightLineRoutingService', () {
    test('gives the haversine distance and a time at 25 km/h', () async {
      const a = LatLng(18.5590, 73.7868);
      const b = LatLng(18.5308, 73.8474);
      final r = await const StraightLineRoutingService().route(a, b);
      expect(r.points, [a, b]);
      expect(r.distanceKm, closeTo(haversineKm(a, b), 1e-9));
      expect(r.durationMin, closeTo(r.distanceKm / 25 * 60, 1e-9));
    });
  });

  group('SimulatedSmsService', () {
    test('writes to the outbox store', () async {
      final backend = FakeBackend();
      final sms = SimulatedSmsService(FakeSmsStore(backend));
      await sms.send(
        toUserId: 'u1',
        toPhone: '+919876543210',
        body: 'hi',
        kind: SmsKind.alert,
      );
      expect(backend.sms.single.toUserId, 'u1');
      expect(backend.sms.single.kind, SmsKind.alert);
      expect(backend.sms.single.read, isFalse);
    });
    test('the live SMS service is a stub that throws', () {
      expect(
        () => LiveSmsService().send(toUserId: 'u', body: 'b'),
        throwsUnimplementedError,
      );
    });
  });

  group('SimulatedPaymentService', () {
    test('returns a receipt number after the processing delay', () async {
      final pay = SimulatedPaymentService(
        processingDelay: Duration.zero,
        clock: () => DateTime(2026, 12, 15),
      );
      final r = await pay.pay(amount: 550, method: PayMethod.upi);
      expect(r.receiptNo, matches(RegExp(r'^ATG-261215-\d{4}$')));
      expect(r.amount, 550);
      expect(r.method, PayMethod.upi);
    });
  });

  group('InMemoryRealtimeService', () {
    test(
      'delivers a broadcast to subscribers of the same channel only',
      () async {
        final rt = InMemoryRealtimeService();
        final a = <Map<String, dynamic>>[];
        final b = <Map<String, dynamic>>[];
        final s1 = rt.subscribe('loc:1').listen(a.add);
        final s2 = rt.subscribe('loc:2').listen(b.add);
        await rt.broadcast('loc:1', {'lat': 1.0});
        await Future<void>.delayed(Duration.zero);
        expect(a, [
          {'lat': 1.0},
        ]);
        expect(b, isEmpty);
        await s1.cancel();
        await s2.cancel();
      },
    );
  });

  group('SimulatedImpactSensor', () {
    test('emits the g-force it is given', () async {
      final s = SimulatedImpactSensor();
      final seen = <double>[];
      final sub = s.gForce.listen(seen.add);
      s.emit(3.5);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [3.5]);
      await sub.cancel();
      s.dispose();
    });
  });

  group('SimProfile', () {
    test('parse defaults to demo for anything but "live"', () {
      expect(SimProfile.parse('live'), SimProfile.live);
      expect(SimProfile.parse(' LIVE '), SimProfile.live);
      expect(SimProfile.parse('demo'), SimProfile.demo);
      expect(SimProfile.parse(''), SimProfile.demo);
      expect(SimProfile.parse('prod'), SimProfile.demo);
    });
  });

  group('AppConfig.isConfigured', () {
    test('is false for empty values and the example placeholders', () {
      const empty = AppConfig(
        supabaseUrl: '',
        supabaseAnonKey: '',
        simProfile: SimProfile.demo,
      );
      const example = AppConfig(
        supabaseUrl: 'https://YOUR-PROJECT.supabase.co',
        supabaseAnonKey: 'YOUR-ANON-KEY',
        simProfile: SimProfile.demo,
      );
      const real = AppConfig(
        supabaseUrl: 'https://abc.supabase.co',
        supabaseAnonKey: 'key',
        simProfile: SimProfile.demo,
      );
      expect(empty.isConfigured, isFalse);
      expect(example.isConfigured, isFalse);
      expect(real.isConfigured, isTrue);
    });
  });

  group('models', () {
    test('AppRole.tryParse', () {
      expect(AppRole.tryParse('mechanic'), AppRole.mechanic);
      expect(AppRole.tryParse('root'), isNull);
      expect(AppRole.tryParse(null), isNull);
    });

    test('Profile.fromJson reads the database row', () {
      final p = Profile.fromJson({
        'id': 'u1',
        'full_name': 'Aarav Shah',
        'phone': '+919876543210',
        'phone_verified': true,
        'email': 'a@x.com',
        'roles': ['client', 'admin'],
        'active_role': 'admin',
        'emergency_contact_name': 'Mum',
        'emergency_contact_phone': '+919800000000',
        'language': 'en',
      });
      expect(p.firstName, 'Aarav');
      expect(p.isAdmin, isTrue);
      expect(p.isMechanic, isFalse);
      expect(p.activeRole, AppRole.admin);
      expect(p.phoneVerified, isTrue);
      expect(p.emergencyContactName, 'Mum');
    });

    test('Profile.fromJson is defensive about bad data', () {
      final p = Profile.fromJson({
        'id': 'u2',
        'roles': [],
        'active_role': 'mechanic',
      });
      expect(p.roles, [AppRole.client]);
      expect(p.activeRole, AppRole.client);
      expect(p.fullName, '');
      expect(p.firstName, 'there');
      expect(p.phoneVerified, isFalse);
    });

    test('SmsMessage.fromJson and copyWith', () {
      final m = SmsMessage.fromJson({
        'id': 's1',
        'to_user_id': 'u1',
        'body': 'code 123456',
        'kind': 'otp',
        'read': false,
        'created_at': '2026-12-15T10:00:00Z',
      });
      expect(m.kind, SmsKind.otp);
      expect(m.read, isFalse);
      expect(m.copyWith(read: true).read, isTrue);
      expect(SmsKind.parse('weird'), SmsKind.info);
    });
  });

  group('geo', () {
    test('haversineKm is zero for the same point and symmetric', () {
      const a = LatLng(18.5590, 73.7868);
      const b = LatLng(18.5308, 73.8474);
      expect(haversineKm(a, a), 0);
      expect(haversineKm(a, b), closeTo(haversineKm(b, a), 1e-9));
    });
    test('one degree of latitude is about 111.2 km', () {
      expect(
        haversineKm(const LatLng(0, 0), const LatLng(1, 0)),
        closeTo(111.2, 0.2),
      );
    });
    test('Baner to Shivajinagar is about 7 km', () {
      expect(
        haversineKm(puneAreas[0].point, puneAreas[1].point),
        closeTo(7.0, 0.5),
      );
    });
  });

  group('pune areas', () {
    test('there are 14 and every one is inside greater Pune', () {
      expect(puneAreas, hasLength(14));
      for (final a in puneAreas) {
        expect(
          a.point.latitude,
          inInclusiveRange(18.40, 18.70),
          reason: a.name,
        );
        expect(
          a.point.longitude,
          inInclusiveRange(73.70, 74.00),
          reason: a.name,
        );
      }
    });
    test('nearestPuneArea finds the closest locality', () {
      expect(nearestPuneArea(const LatLng(18.5595, 73.7870)).name, 'Baner');
      expect(nearestPuneArea(const LatLng(18.4580, 73.8670)).name, 'Katraj');
    });
  });
}
