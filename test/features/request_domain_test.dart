import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/models/vehicle.dart';
import 'package:atg/core/utils/phone_mask.dart';
import 'package:atg/features/requests/domain/escalation.dart';
import 'package:atg/features/requests/domain/price_estimator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('estimatePrice', () {
    test('every problem has a sensible range', () {
      for (final p in Problem.values) {
        final r = estimatePrice(p);
        expect(r.min, greaterThan(0), reason: p.db);
        expect(r.max, greaterThan(r.min), reason: p.db);
      }
    });

    test('a dead battery is 400 to 700 rupees', () {
      expect(estimatePrice(Problem.deadBattery).label, '₹400–700');
    });

    test('a bike costs less than a car, rounded to 50', () {
      final car = estimatePrice(Problem.engineTrouble);
      final bike = estimatePrice(
        Problem.engineTrouble,
        vehicleKind: VehicleKind.bike,
      );
      expect(bike.max, lessThan(car.max));
      expect(bike.min % 50, 0);
      expect(bike.max % 50, 0);
    });

    test('other vehicle kinds use the standard range', () {
      expect(
        estimatePrice(Problem.flatTyre, vehicleKind: VehicleKind.suv).label,
        estimatePrice(Problem.flatTyre).label,
      );
    });
  });

  group('escalation', () {
    test('counts down to zero and never goes negative', () {
      const interval = Duration(seconds: 90);
      expect(
        escalationRemaining(
          elapsed: const Duration(seconds: 30),
          interval: interval,
        ),
        const Duration(seconds: 60),
      );
      expect(
        escalationRemaining(
          elapsed: const Duration(seconds: 200),
          interval: interval,
        ),
        Duration.zero,
      );
    });

    test('headlines follow the three levels', () {
      expect(searchHeadline(0), 'Looking for a mechanic');
      expect(searchHeadline(1), 'Searching wider');
      expect(searchHeadline(2), 'No one has answered yet');
      expect(searchHeadline(7), 'No one has answered yet');
    });

    test('formats a countdown as m:ss', () {
      expect(formatCountdown(const Duration(seconds: 90)), '1:30');
      expect(formatCountdown(const Duration(seconds: 5)), '0:05');
      expect(formatCountdown(const Duration(seconds: -3)), '0:00');
    });
  });

  group('maskPhone', () {
    test('hides the middle of an Indian number', () {
      expect(maskPhone('+91 98765 04521'), '+91 98•••• 4521');
      expect(maskPhone('+919876504521'), '+91 98•••• 4521');
    });

    test('never shows more than the last four digits of the rest', () {
      expect(maskPhone('09876504521'), '09•••• 4521');
    });

    test('short or missing numbers are fully hidden', () {
      expect(maskPhone(null), '••••');
      expect(maskPhone('1234'), '••••');
    });
  });

  group('request models', () {
    test('a candidate card keeps only approximate data', () {
      final card = RequestCard.fromJson({
        'client_name': 'Aarav',
        'kind': 'sos',
        'problem': 'dead_battery',
        'distance_km': 1.2,
        'eta_min': 3,
        'vehicle': {
          'make': 'Maruti Suzuki',
          'model': 'Swift',
          'fuel': 'petrol',
        },
        'triage': {
          'likely_cause': 'Likely dead battery',
          'symptoms': ['Clicks, no crank'],
        },
        'area': 'Baner, Pune',
        'est_min': 400,
        'est_max': 700,
        'approx_lat': 18.56,
        'approx_lng': 73.79,
        // A leak the server must never send: the model ignores it anyway.
        'reg_number': 'MH12 AB 4521',
        'phone': '+91 98765 04521',
      });
      expect(card.clientName, 'Aarav');
      expect(card.vehicleLabel, 'Swift');
      expect(card.triageChips, ['Likely dead battery', 'Clicks, no crank']);
      expect(card.approxPoint, const LatLng(18.56, 73.79));
      expect(card.toString(), isNot(contains('MH12')));
    });

    test('a request row parses its status and position', () {
      final r = ServiceRequest.fromJson({
        'id': 'r1',
        'client_id': 'c1',
        'kind': 'booking',
        'problem': 'flat_tyre',
        'status': 'searching',
        'client_lat': 18.559,
        'client_lng': 73.7868,
        'search_radius_km': 5,
        'escalation_level': 1,
        'est_min': 200,
        'est_max': 500,
        'created_at': '2026-12-16T10:00:00Z',
      });
      expect(r.kind, RequestKind.booking);
      expect(r.problem, Problem.flatTyre);
      expect(r.isSearching, isTrue);
      expect(r.escalationLevel, 1);
      expect(r.position, const LatLng(18.559, 73.7868));
    });

    test('unknown enum values fall back instead of crashing', () {
      final r = ServiceRequest.fromJson({
        'id': 'r1',
        'client_id': 'c1',
        'kind': 'martian',
        'problem': 'ghost',
        'status': 'weird',
        'client_lat': 18.5,
        'client_lng': 73.8,
      });
      expect(r.problem, Problem.other);
      expect(r.status, RequestStatus.searching);
    });

    test('status helpers', () {
      expect(RequestStatus.searching.isOpen, isTrue);
      expect(RequestStatus.searching.isAssigned, isFalse);
      expect(RequestStatus.enRoute.isAssigned, isTrue);
      expect(RequestStatus.completed.isOpen, isFalse);
      expect(RequestStatus.cancelled.isOpen, isFalse);
    });

    test('NewRequest sends the exact RPC parameter names', () {
      const request = NewRequest(
        kind: RequestKind.sos,
        problem: Problem.flatTyre,
        position: LatLng(18.559, 73.7868),
        description: '  ',
        addressText: 'Baner, Pune',
        estMin: 200,
        estMax: 500,
      );
      final p = request.toRpcParams();
      expect(p['p_kind'], 'sos');
      expect(p['p_problem'], 'flat_tyre');
      expect(p['p_lat'], 18.559);
      expect(p['p_description'], isNull, reason: 'blank text is not sent');
      expect(p['p_target_mechanic_id'], isNull);
      expect(p['p_search_radius_km'], 5);
      expect(
        p.keys,
        containsAll([
          'p_kind',
          'p_problem',
          'p_lat',
          'p_lng',
          'p_vehicle_id',
          'p_description',
          'p_address_text',
          'p_triage',
          'p_est_min',
          'p_est_max',
          'p_target_mechanic_id',
          'p_search_radius_km',
        ]),
      );
    });

    test('a counterpart reads the side and the unlocked fields', () {
      final c = Counterpart.fromJson({
        'side': 'client',
        'full_name': 'Aarav Shah',
        'phone': '+91 98765 04521',
        'vehicle_make': 'Maruti Suzuki',
        'vehicle_model': 'Swift',
        'reg_number': 'MH12 AB 4521',
        'client_lat': 18.559,
        'client_lng': 73.7868,
        'status': 'accepted',
      });
      expect(c.isClientSide, isTrue);
      expect(c.vehicleLabel, 'Maruti Suzuki Swift');
      expect(c.regNumber, 'MH12 AB 4521');
      expect(c.clientPoint, const LatLng(18.559, 73.7868));
    });
  });
}
