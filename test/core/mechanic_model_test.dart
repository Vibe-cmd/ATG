import 'package:atg/core/models/mechanic.dart';
import 'package:atg/core/models/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DocType: three documents are required, the licence is optional', () {
    expect(DocType.requiredTypes, [
      DocType.govtId,
      DocType.tradeCert,
      DocType.selfie,
    ]);
    expect(DocType.workshopLicence.required, isFalse);
    expect(DocType.tryParse('trade_cert'), DocType.tradeCert);
    expect(DocType.tryParse('x'), isNull);
  });

  test('Verification and ReviewStatus parse the database values', () {
    expect(Verification.tryParse('suspended'), Verification.suspended);
    expect(ReviewStatus.tryParse('approved'), ReviewStatus.approved);
    expect(Verification.tryParse(null), isNull);
  });

  test('speciality slugs match problem_t values and have labels', () {
    expect(specialityLabel('dead_battery'), 'Battery');
    expect(specialityLabel('unknown_thing'), 'unknown_thing');
    expect(specialities.map((s) => s.slug), contains('flat_tyre'));
  });

  test('MechanicProfile.fromJson reads an admin row with joins', () {
    final m = MechanicProfile.fromJson({
      'user_id': 'u1',
      'workshop_name': 'Shivaji Nagar Garage',
      'verification': 'pending',
      'experience_years': 9,
      'specialities': ['flat_tyre', 'dead_battery'],
      'vehicle_kinds': ['car', 'bike'],
      'service_radius_km': 6.5,
      'is_online': false,
      'offers_fuel_delivery': true,
      'submitted_at': '2026-12-15T10:00:00+00:00',
      'profiles': {
        'full_name': 'Rahul Patil',
        'phone': '+919800000001',
        'email': 'r@x.in',
      },
      'mechanic_documents': [
        {'id': 'd1', 'review_status': 'approved'},
        {'id': 'd2', 'review_status': 'pending'},
        {'id': 'd3', 'review_status': 'approved'},
      ],
    });
    expect(m.ownerName, 'Rahul Patil');
    expect(m.docsApproved, 2);
    expect(m.docsSubmitted, 3);
    expect(m.vehicleKinds, [VehicleKind.car, VehicleKind.bike]);
    expect(m.specialitiesText, 'Flat tyre, Battery');
    expect(m.serviceRadiusKm, 6.5);
    expect(m.canGoOnline, isFalse);
  });

  test('MechanicProfile.fromJson survives a bare row', () {
    final m = MechanicProfile.fromJson({'user_id': 'u', 'workshop_name': 'W'});
    expect(m.verification, Verification.pending);
    expect(m.specialitySlugs, isEmpty);
    expect(m.ownerName, isNull);
    expect(m.docsSubmitted, 0);
  });

  test('copyWith can clear the reject reason', () {
    const m = MechanicProfile(
      userId: 'u',
      workshopName: 'W',
      verification: Verification.rejected,
      rejectReason: 'Blurry',
    );
    expect(m.copyWith(clearRejectReason: true).rejectReason, isNull);
    expect(m.copyWith(isOnline: true).rejectReason, 'Blurry');
  });

  test('MechanicApplication builds the RPC parameters', () {
    const a = MechanicApplication(
      workshopName: ' Garage ',
      address: '  FC Road ',
      area: 'Shivajinagar',
      experienceYears: 9,
      specialitySlugs: ['towing'],
      vehicleKinds: [VehicleKind.car],
      serviceRadiusKm: 8,
      offersFuelDelivery: true,
    );
    expect(a.toRpcParams(), {
      'p_workshop_name': 'Garage',
      'p_address': 'FC Road',
      'p_area': 'Shivajinagar',
      'p_experience_years': 9,
      'p_specialities': ['towing'],
      'p_vehicle_kinds': ['car'],
      'p_service_radius_km': 8,
      'p_offers_fuel_delivery': true,
    });
  });

  test('MechanicDocument parses a row', () {
    final d = MechanicDocument.fromJson({
      'id': 'd1',
      'mechanic_id': 'u1',
      'doc_type': 'selfie',
      'file_path': 'u1/selfie.png',
      'review_status': 'rejected',
      'note': 'Face not visible',
    });
    expect(d.docType, DocType.selfie);
    expect(d.reviewStatus, ReviewStatus.rejected);
    expect(d.note, 'Face not visible');
  });
}
