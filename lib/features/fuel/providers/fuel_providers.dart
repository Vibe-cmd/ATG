import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/models/place.dart';
import '../../../core/services/providers.dart';

/// What to look up: a filter and how far to look.
typedef StationQuery = ({FuelOption fuel, LatLng here, double radiusKm});

/// Stations that sell [StationQuery.fuel] (or chargers, for EV) near the user,
/// nearest first. Reads the bundled list in the demo profile, so it works with
/// the network off.
final stationsProvider = FutureProvider.autoDispose
    .family<List<PlaceHit>, StationQuery>((ref, q) async {
      final service = ref.watch(placesServiceProvider);
      if (q.fuel == FuelOption.ev) {
        return service.nearby(PlaceKind.charging, q.here, radiusKm: q.radiusKm);
      }
      final hits = await service.nearby(
        PlaceKind.fuel,
        q.here,
        radiusKm: q.radiusKm,
      );
      return [
        for (final h in hits)
          if (h.place.sells(q.fuel)) h,
      ];
    });
