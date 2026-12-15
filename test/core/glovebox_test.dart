import 'package:atg/core/models/vehicle.dart';
import 'package:atg/core/utils/expiry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 15, 21, 30); // evening: time of day is ignored

  group('expiryOf', () {
    test('no date is "Not set"', () {
      final e = expiryOf(null, now);
      expect(e.level, ExpiryLevel.unknown);
      expect(e.label, 'Not set');
      expect(e.days, isNull);
    });

    test('far away is ok and says N days', () {
      final e = expiryOf(DateTime(2027, 3, 1), now);
      expect(e.level, ExpiryLevel.ok);
      expect(e.days, 76);
      expect(e.label, 'Expires in 76 days');
    });

    test('within 30 days is "soon"; day 31 is still ok', () {
      expect(expiryOf(DateTime(2027, 1, 14), now).level, ExpiryLevel.soon);
      expect(expiryOf(DateTime(2027, 1, 14), now).days, 30);
      expect(expiryOf(DateTime(2027, 1, 15), now).level, ExpiryLevel.ok);
    });

    test('tomorrow is singular, today is "today"', () {
      expect(expiryOf(DateTime(2026, 12, 16), now).label, 'Expires in 1 day');
      final today = expiryOf(DateTime(2026, 12, 15, 0, 1), now);
      expect(today.label, 'Expires today');
      expect(today.level, ExpiryLevel.soon);
    });

    test('past dates are expired', () {
      final e = expiryOf(DateTime(2026, 12, 12), now);
      expect(e.level, ExpiryLevel.expired);
      expect(e.days, -3);
      expect(e.label, 'Expired 3 days ago');
      expect(expiryOf(DateTime(2026, 12, 14), now).label, 'Expired 1 day ago');
    });

    test('a service date is "due", not "expires"', () {
      const k = ExpiryKind.due;
      expect(
        expiryOf(DateTime(2026, 12, 25), now, kind: k).label,
        'Due in 10 days',
      );
      expect(expiryOf(DateTime(2026, 12, 15), now, kind: k).label, 'Due today');
      expect(
        expiryOf(DateTime(2026, 12, 10), now, kind: k).label,
        'Overdue by 5 days',
      );
    });

    test('counts calendar days across a month and a year end', () {
      expect(
        daysUntil(DateTime(2027, 1, 1), DateTime(2026, 12, 31, 23, 59)),
        1,
      );
      expect(
        daysUntil(DateTime(2028, 3, 1), DateTime(2028, 2, 28)),
        2,
      ); // leap year
    });
  });

  group('Vehicle', () {
    test('parses a row, including date-only columns', () {
      final v = Vehicle.fromJson({
        'id': 'v1',
        'owner_id': 'u1',
        'kind': 'suv',
        'make': 'Tata',
        'model': 'Nexon',
        'year': 2021,
        'fuel': 'diesel',
        'reg_number': 'MH12 EF 1111',
        'color': null,
        'is_default': true,
        'insurance_expiry': '2027-02-01',
        'puc_expiry': null,
        'service_due_date': '2026-12-20',
      });
      expect(v.kind, VehicleKind.suv);
      expect(v.fuel, FuelType.diesel);
      expect(v.isDefault, isTrue);
      expect(v.insuranceExpiry, DateTime(2027, 2, 1));
      expect(v.pucExpiry, isNull);
      expect(v.headline, 'Nexon · MH12 EF 1111');
      expect(v.fullName, 'Tata Nexon, 2021');
    });

    test('unknown enum values fall back to safe defaults', () {
      final v = Vehicle.fromJson({
        'id': 'v',
        'owner_id': 'u',
        'kind': 'rocket',
        'fuel': 'plasma',
        'make': 'X',
        'model': 'Y',
        'reg_number': 'MH01 AA 0001',
      });
      expect(v.kind, VehicleKind.car);
      expect(v.fuel, FuelType.petrol);
    });

    test('a draft writes dates as yyyy-mm-dd and clears removed ones', () {
      final json = VehicleDraft(
        kind: VehicleKind.bike,
        make: ' Honda ',
        model: 'Activa',
        fuel: FuelType.petrol,
        regNumber: 'MH14 CD 7788',
        insuranceExpiry: DateTime(2027, 3, 5),
      ).toJson();
      expect(json['make'], 'Honda');
      expect(json['insurance_expiry'], '2027-03-05');
      expect(json['puc_expiry'], isNull);
      expect(json.containsKey('puc_expiry'), isTrue); // sent as null to clear
      expect(json['color'], isNull);
    });

    test('formatDateOnly and parseDateOnly round-trip', () {
      expect(formatDateOnly(DateTime(2026, 1, 9)), '2026-01-09');
      expect(parseDateOnly('2026-01-09T00:00:00'), DateTime(2026, 1, 9));
      expect(parseDateOnly('nope'), isNull);
      expect(parseDateOnly(null), isNull);
    });
  });
}
