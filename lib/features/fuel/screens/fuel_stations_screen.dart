import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/place.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/route_providers.dart';
import '../../../core/services/routing_service.dart' show RouteResult;
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/live_job_text.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/places_map.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../providers/fuel_providers.dart';
import '../widgets/station_tile.dart';

/// `/fuel/stations`: fuel stations and chargers near you, from OpenStreetMap.
/// Filter by petrol, diesel, CNG or EV; tap a station to draw the route.
/// `?fuel=cng` starts on a filter (the chatbot does this).
class FuelStationsScreen extends ConsumerStatefulWidget {
  const FuelStationsScreen({super.key, this.initial});

  final FuelOption? initial;

  @override
  ConsumerState<FuelStationsScreen> createState() => _FuelStationsScreenState();
}

class _FuelStationsScreenState extends ConsumerState<FuelStationsScreen> {
  late FuelOption _fuel = widget.initial ?? FuelOption.petrol;
  double _radiusKm = 10;
  String? _selectedId;

  static const _wideKm = 25.0;

  void _pick(FuelOption f) => setState(() {
    _fuel = f;
    _selectedId = null;
  });

  @override
  Widget build(BuildContext context) {
    final here = ref.watch(locationProvider).position;
    final stations = ref.watch(
      stationsProvider((fuel: _fuel, here: here, radiusKm: _radiusKm)),
    );
    final hits = stations.value ?? const <PlaceHit>[];
    final shown = hits.take(30).toList();

    PlaceHit? selected;
    for (final h in shown) {
      if (h.place.id == _selectedId) selected = h;
    }
    final route = selected == null
        ? null
        : ref.watch(placeRouteProvider((here, selected.place.point)));

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Row(
                children: [
                  GlassPill(
                    label: 'Back',
                    icon: Icons.arrow_back_rounded,
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Fuel stations', style: AtgText.headline(32)),
              const SizedBox(height: 6),
              Text(
                'Near ${ref.watch(locationProvider).areaText}. Tap a station to '
                'see the way.',
                style: AtgText.caption(size: 13.5),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in FuelOption.values)
                    QuickReplyChip(
                      label: f.label,
                      selected: f == _fuel,
                      onTap: () => _pick(f),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              PlacesMap(
                key: const ValueKey('stations-map'),
                here: here,
                places: [for (final h in shown) h.place],
                selectedId: _selectedId,
                route: route?.value?.points ?? const [],
                onSelect: (p) => setState(() => _selectedId = p.id),
              ),
              if (selected != null) ...[
                const SizedBox(height: 10),
                _RouteSummary(
                  name: selected.place.name,
                  straightKm: selected.distanceKm,
                  route: route?.value,
                  loading: route?.isLoading ?? false,
                  onClear: () => setState(() => _selectedId = null),
                ),
              ],
              const SizedBox(height: 14),
              if (stations.hasError)
                ErrorCard(
                  message: 'We could not load the stations. Please try again.',
                  onRetry: () => ref.invalidate(stationsProvider),
                )
              else if (stations.isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                )
              else if (shown.isEmpty)
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fuel == FuelOption.ev
                            ? 'No chargers within ${_radiusKm.round()} km'
                            : 'No ${_fuel.label} stations within '
                                  '${_radiusKm.round()} km',
                        style: AtgText.title(size: 17),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Try another fuel, or look further out.',
                        style: AtgText.caption(size: 13),
                      ),
                      if (_radiusKm < _wideKm) ...[
                        const SizedBox(height: 12),
                        GlassPill(
                          label: 'Search wider',
                          icon: Icons.zoom_out_map_rounded,
                          onTap: () => setState(() => _radiusKm = _wideKm),
                        ),
                      ],
                    ],
                  ),
                )
              else
                for (final h in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: StationTile(
                      hit: h,
                      selected: h.place.id == _selectedId,
                      onSelect: () => setState(() => _selectedId = h.place.id),
                    ),
                  ),
              const SizedBox(height: 6),
              Text(
                'Map data © OpenStreetMap contributors. Fuel types are as '
                'tagged there; a station with no tags is shown as petrol and '
                'diesel.',
                style: AtgText.caption(size: 11.5),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteSummary extends StatelessWidget {
  const _RouteSummary({
    required this.name,
    required this.straightKm,
    required this.route,
    required this.loading,
    required this.onClear,
  });

  final String name;
  final double straightKm;
  final RouteResult? route;
  final bool loading;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final r = route;
    final text = loading
        ? 'Finding the way…'
        : r == null
        ? '${distanceLabel(straightKm)} away'
        : '${distanceLabel(r.distanceKm)} · '
              '${r.isEstimate ? '~' : ''}${etaLabel(r.durationMin)}';
    return GlassCard(
      radius: AtgRadii.cardSm,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.route_rounded, color: AtgColors.azure),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AtgText.title(size: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(text, style: AtgText.caption(size: 12.5)),
                ],
              ),
            ),
          ),
          GlassPill(label: 'Clear', onTap: onClear),
        ],
      ),
    );
  }
}
