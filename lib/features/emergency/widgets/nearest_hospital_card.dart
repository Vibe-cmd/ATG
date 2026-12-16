import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/place.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/route_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/live_job_text.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/places_map.dart';

/// The hospitals nearest [here], found from the bundled OpenStreetMap list
/// (so it works with the network off).
final nearestHospitalsProvider = FutureProvider.autoDispose
    .family<List<PlaceHit>, LatLng>((ref, here) async {
      final hits = await ref
          .watch(placesServiceProvider)
          .nearby(PlaceKind.hospital, here, radiusKm: 15);
      return hits.take(5).toList();
    });

/// The nearest hospital, with a map and a route when asked for.
class NearestHospitalCard extends ConsumerStatefulWidget {
  const NearestHospitalCard({super.key, required this.here});

  final LatLng here;

  @override
  ConsumerState<NearestHospitalCard> createState() =>
      _NearestHospitalCardState();
}

class _NearestHospitalCardState extends ConsumerState<NearestHospitalCard> {
  bool _showMap = false;

  @override
  Widget build(BuildContext context) {
    final hits = ref.watch(nearestHospitalsProvider(widget.here));
    return GlassCard(
      radius: AtgRadii.card,
      child: hits.when(
        loading: () => Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 12),
            Text('Finding the nearest hospital…', style: AtgText.body()),
          ],
        ),
        error: (_, _) => _Plain(
          'We could not look up hospitals. Call 112 and they will send help.',
        ),
        data: (list) {
          if (list.isEmpty) {
            return _Plain(
              'No hospital found within 15 km on our map. Call 112 and they '
              'will send help.',
            );
          }
          final nearest = list.first;
          final route = _showMap
              ? ref.watch(
                  placeRouteProvider((widget.here, nearest.place.point)),
                )
              : null;
          final eta = route?.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('NEAREST HOSPITAL', style: AtgText.label()),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      color: AtgColors.red.withValues(alpha: 0.14),
                    ),
                    child: const Icon(
                      Icons.local_hospital_rounded,
                      color: AtgColors.red,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nearest.place.name,
                          style: AtgText.title(size: 17),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          eta == null
                              ? '${distanceLabel(nearest.distanceKm)} away'
                              : '${distanceLabel(eta.distanceKm)} · '
                                    '${eta.isEstimate ? '~' : ''}'
                                    '${etaLabel(eta.durationMin)} by road',
                          style: AtgText.caption(size: 12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_showMap) ...[
                PlacesMap(
                  key: const ValueKey('hospital-map'),
                  here: widget.here,
                  places: [for (final h in list) h.place],
                  selectedId: nearest.place.id,
                  route: eta?.points ?? const [],
                  height: 230,
                ),
                const SizedBox(height: 12),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: GlassPill(
                  label: _showMap ? 'Hide map' : 'Show route',
                  icon: _showMap
                      ? Icons.map_outlined
                      : Icons.directions_rounded,
                  onTap: () => setState(() => _showMap = !_showMap),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Plain extends StatelessWidget {
  const _Plain(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Icon(Icons.info_outline_rounded, color: AtgColors.azure),
      const SizedBox(width: 12),
      Expanded(child: Text(text, style: AtgText.body(size: 13.5))),
    ],
  );
}
