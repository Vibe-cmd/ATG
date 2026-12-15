import 'package:atg/core/models/nearby_mechanic.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/utils/geo.dart';
import 'package:atg/features/mechanics/domain/ranking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

// The same fixtures and golden numbers as supabase/tests/0005_nearby.test.sql:
// if one side's weights change without the other, one of the two tests fails.
const baner = LatLng(18.5590, 73.7868);

const nina = NearbyMechanic(
  userId: 'nina',
  fullName: 'Near Nina',
  workshopName: 'Nina Garage',
  point: LatLng(18.5680, 73.7868),
  specialities: ['flat_tyre', 'dead_battery'],
  ratingAvg: 4.9,
  jobsCount: 40,
);
const manoj = NearbyMechanic(
  userId: 'manoj',
  fullName: 'Mid Manoj',
  workshopName: 'Manoj Motors',
  point: LatLng(18.5590, 73.8100),
  specialities: ['engine_trouble', 'towing'],
  ratingAvg: 4.7,
  jobsCount: 12,
  offersFuelDelivery: true,
);
const farid = NearbyMechanic(
  userId: 'farid',
  fullName: 'Far Farid',
  workshopName: 'Farid Fix',
  point: LatLng(18.5300, 73.7868),
  specialities: ['flat_tyre'],
);

void main() {
  group('haversine', () {
    test('matches the SQL golden distance', () {
      expect(
        haversineKm(baner, const LatLng(18.5680, 73.7868)),
        closeTo(1.000756, 0.0001),
      );
    });
  });

  group('scoreMechanic', () {
    test('golden values match the SQL scores', () {
      final ranked = rankMechanics(
        [nina, manoj, farid],
        origin: baner,
        radiusKm: 5,
        problem: Problem.flatTyre,
      );
      double score(String id) =>
          ranked.firstWhere((r) => r.mechanic.userId == id).score;
      expect(score('nina'), closeTo(0.8549, 0.0001));
      expect(score('manoj'), closeTo(0.5149, 0.0001));
      expect(score('farid'), closeTo(0.5848, 0.0001));
    });

    test('response history moves the score like the SQL (0.8883)', () {
      final s = scoreMechanic(
        distanceKm: 1.000756,
        radiusKm: 5,
        ratingAvg: 4.9,
        jobsCount: 40,
        specialityMatch: true,
        responseSpeed: 0.8333,
      );
      expect(s, closeTo(0.8883, 0.00006));
    });

    test('an unrated mechanic counts as 3.5 stars, not zero', () {
      final unrated = scoreMechanic(
        distanceKm: 0,
        radiusKm: 5,
        ratingAvg: 0,
        jobsCount: 0,
        specialityMatch: false,
        responseSpeed: 0.5,
      );
      // 0.45 + 0.25 * 0.7 + 0 + 0.10 * 0.5
      expect(unrated, closeTo(0.675, 0.0001));
    });

    test('the weights add up to one', () {
      expect(
        RankWeights.proximity +
            RankWeights.rating +
            RankWeights.speciality +
            RankWeights.responseSpeed,
        closeTo(1.0, 1e-9),
      );
    });
  });

  group('rankMechanics', () {
    test('sorts best first and drops anyone outside the radius', () {
      final ranked = rankMechanics(
        [farid, manoj, nina],
        origin: baner,
        radiusKm: 2,
        problem: Problem.flatTyre,
      );
      // Farid is 3.1 km away, outside 2 km. Manoj is 2.4 km: outside too.
      expect(ranked.map((r) => r.mechanic.userId), ['nina']);
    });

    test('a speciality match beats a slightly nearer non-match', () {
      final ranked = rankMechanics(
        [nina, manoj, farid],
        origin: baner,
        radiusKm: 5,
        problem: Problem.flatTyre,
      );
      expect(ranked.map((r) => r.mechanic.userId), ['nina', 'farid', 'manoj']);
    });

    test('onlyMatching keeps just the speciality matches', () {
      final ranked = rankMechanics(
        [nina, manoj, farid],
        origin: baner,
        radiusKm: 5,
        problem: Problem.deadBattery,
        onlyMatching: true,
      );
      expect(ranked.map((r) => r.mechanic.userId), ['nina']);
    });

    test('ties go to the nearer mechanic', () {
      const a = NearbyMechanic(
        userId: 'a',
        fullName: 'A',
        workshopName: 'A',
        point: LatLng(18.5600, 73.7868),
        ratingAvg: 4,
        jobsCount: 1,
      );
      final ranked = rankMechanics([a, a], origin: baner, radiusKm: 5);
      expect(ranked.first.distanceKm, closeTo(ranked.last.distanceKm, 1e-9));
    });
  });

  group('problemMatches', () {
    test('follows the SQL problem map', () {
      expect(problemMatches(null, const []), isTrue);
      expect(problemMatches(Problem.other, const []), isTrue);
      expect(problemMatches(Problem.flatTyre, const ['flat_tyre']), isTrue);
      expect(problemMatches(Problem.flatTyre, const ['towing']), isFalse);
      expect(problemMatches(Problem.wontStart, const ['dead_battery']), isTrue);
      expect(
        problemMatches(Problem.wontStart, const ['engine_trouble']),
        isTrue,
      );
      expect(problemMatches(Problem.wontStart, const ['flat_tyre']), isFalse);
      expect(problemMatches(Problem.accident, const ['towing']), isTrue);
      expect(problemMatches(Problem.accident, const ['flat_tyre']), isFalse);
      expect(problemMatches(Problem.outOfFuel, const []), isFalse);
      expect(
        problemMatches(Problem.outOfFuel, const [], offersFuelDelivery: true),
        isTrue,
      );
    });
  });
}
