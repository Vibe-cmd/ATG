import 'package:latlong2/latlong.dart';

import '../../../core/models/nearby_mechanic.dart';
import '../../../core/models/request_models.dart';
import '../../../core/utils/geo.dart';

/// The ranking weights from `DESIGN.md` section 6. One place, mirrored by the
/// SQL function `_eligible_mechanics` in `0005_nearby.sql`; change both or
/// neither (the golden-value tests on each side catch a mismatch).
abstract final class RankWeights {
  static const proximity = 0.45;
  static const rating = 0.25;
  static const speciality = 0.20;
  static const responseSpeed = 0.10;

  /// A mechanic with no jobs yet counts as 3.5 stars out of 5.
  static const unratedRating = 0.7;
}

/// Does a mechanic's speciality list answer this problem? Mirrors the SQL
/// `problem_matches`: a car that will not start is a battery or engine
/// problem, an accident needs towing, out of fuel needs fuel delivery, and
/// `other` (or no problem chosen) matches everyone.
bool problemMatches(
  Problem? problem,
  List<String> specialities, {
  bool offersFuelDelivery = false,
}) {
  return switch (problem) {
    null || Problem.other => true,
    Problem.wontStart =>
      specialities.contains('dead_battery') ||
          specialities.contains('engine_trouble'),
    Problem.accident => specialities.contains('towing'),
    Problem.outOfFuel => offersFuelDelivery,
    _ => specialities.contains(problem.db),
  };
}

/// The score for one mechanic, rounded to 4 places like the SQL.
double scoreMechanic({
  required double distanceKm,
  required double radiusKm,
  required double ratingAvg,
  required int jobsCount,
  required bool specialityMatch,
  required double responseSpeed,
}) {
  final proximity = (1 - distanceKm / radiusKm).clamp(0.0, 1.0);
  final rating = jobsCount == 0
      ? RankWeights.unratedRating
      : (ratingAvg.clamp(0.0, 5.0)) / 5;
  final raw =
      RankWeights.proximity * proximity +
      RankWeights.rating * rating +
      RankWeights.speciality * (specialityMatch ? 1 : 0) +
      RankWeights.responseSpeed * responseSpeed;
  return (raw * 10000).round() / 10000;
}

/// A mechanic with the numbers the list and the popup card show.
class RankedMechanic {
  const RankedMechanic({
    required this.mechanic,
    required this.distanceKm,
    required this.specialityMatch,
    required this.score,
  });

  final NearbyMechanic mechanic;
  final double distanceKm;
  final bool specialityMatch;
  final double score;
}

/// Ranks mechanics for a client at [origin]: only those inside [radiusKm],
/// best score first, nearer first on a tie. With a [problem] chosen,
/// [onlyMatching] keeps just the mechanics whose speciality answers it.
List<RankedMechanic> rankMechanics(
  Iterable<NearbyMechanic> mechanics, {
  required LatLng origin,
  required double radiusKm,
  Problem? problem,
  bool onlyMatching = false,
}) {
  final ranked = <RankedMechanic>[];
  for (final m in mechanics) {
    final d = haversineKm(origin, m.point);
    if (d > radiusKm) continue;
    final match = problemMatches(
      problem,
      m.specialities,
      offersFuelDelivery: m.offersFuelDelivery,
    );
    if (onlyMatching && !match) continue;
    ranked.add(
      RankedMechanic(
        mechanic: m,
        distanceKm: d,
        specialityMatch: match,
        score: scoreMechanic(
          distanceKm: d,
          radiusKm: radiusKm,
          ratingAvg: m.ratingAvg,
          jobsCount: m.jobsCount,
          specialityMatch: match,
          responseSpeed: m.responseSpeed,
        ),
      ),
    );
  }
  ranked.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.distanceKm.compareTo(b.distanceKm);
  });
  return ranked;
}
