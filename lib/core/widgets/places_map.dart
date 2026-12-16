import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../models/place.dart';
import '../theme/tokens.dart';
import 'glass/glass.dart';

/// A map of places around you (fuel stations, chargers, hospitals), with an
/// optional route line to the selected one. It only draws; the screens decide
/// which places and which route to show. Shared by Fuel stations and Emergency.
class PlacesMap extends ConsumerStatefulWidget {
  const PlacesMap({
    super.key,
    required this.here,
    required this.places,
    this.selectedId,
    this.onSelect,
    this.route = const [],
    this.height = 260,
  });

  final LatLng here;
  final List<Place> places;
  final String? selectedId;
  final ValueChanged<Place>? onSelect;

  /// The road (or straight line) from [here] to the selected place.
  final List<LatLng> route;
  final double height;

  @override
  ConsumerState<PlacesMap> createState() => _PlacesMapState();
}

class _PlacesMapState extends ConsumerState<PlacesMap> {
  final _map = MapController();

  Place? get _selected {
    for (final p in widget.places) {
      if (p.id == widget.selectedId) return p;
    }
    return null;
  }

  CameraFit _fit() => CameraFit.coordinates(
    coordinates: [
      widget.here,
      ?_selected?.point,
      if (_selected == null) ...widget.places.take(3).map((p) => p.point),
    ],
    padding: const EdgeInsets.fromLTRB(48, 64, 48, 48),
    maxZoom: 16,
  );

  @override
  void didUpdateWidget(PlacesMap old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId ||
        old.places.length != widget.places.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _map.fitCamera(_fit());
      });
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final selected = _selected;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AtgRadii.card),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: widget.here,
                  initialZoom: 14,
                  minZoom: 9,
                  maxZoom: 18,
                  initialCameraFit: widget.places.isEmpty && selected == null
                      ? null
                      : _fit(),
                ),
                children: [
                  TileLayer(
                    urlTemplate: config.tileUrl,
                    userAgentPackageName: 'com.atg.anytimegarage',
                  ),
                  if (widget.route.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: widget.route,
                          strokeWidth: 5,
                          color: AtgColors.azure.withValues(alpha: 0.8),
                          borderStrokeWidth: 2,
                          borderColor: Colors.white,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      for (final p in widget.places)
                        if (p.id != selected?.id)
                          Marker(
                            point: p.point,
                            width: 44,
                            height: 44,
                            child: _PlacePin(
                              place: p,
                              selected: false,
                              onTap: widget.onSelect == null
                                  ? null
                                  : () => widget.onSelect!(p),
                            ),
                          ),
                      if (selected != null)
                        Marker(
                          point: selected.point,
                          width: 56,
                          height: 56,
                          child: _PlacePin(place: selected, selected: true),
                        ),
                      Marker(
                        point: widget.here,
                        width: 44,
                        height: 44,
                        child: const _HereDot(),
                      ),
                    ],
                  ),
                  SimpleAttributionLayer.singleLink(
                    text: '© OpenStreetMap contributors',
                  ),
                ],
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: GlassPill(
                label: 'Fit',
                icon: Icons.center_focus_strong_rounded,
                onTap: () => _map.fitCamera(_fit()),
                semanticLabel: 'Show you and the place on the map',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _colorOf(PlaceKind kind) => switch (kind) {
  PlaceKind.fuel => AtgColors.azure,
  PlaceKind.charging => AtgColors.ok,
  PlaceKind.hospital => AtgColors.red,
};

IconData iconOfPlace(PlaceKind kind) => switch (kind) {
  PlaceKind.fuel => Icons.local_gas_station_rounded,
  PlaceKind.charging => Icons.ev_station_rounded,
  PlaceKind.hospital => Icons.local_hospital_rounded,
};

class _PlacePin extends StatelessWidget {
  const _PlacePin({required this.place, required this.selected, this.onTap});

  final Place place;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = _colorOf(place.kind);
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: '${place.name}${selected ? ', selected' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Center(
            child: Container(
              width: selected ? 44 : 32,
              height: selected ? 44 : 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.45),
                    blurRadius: selected ? 14 : 8,
                  ),
                ],
              ),
              child: Icon(
                iconOfPlace(place.kind),
                color: Colors.white,
                size: selected ? 24 : 18,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HereDot extends StatelessWidget {
  const _HereDot();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Your position',
      child: ExcludeSemantics(
        child: Center(
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AtgColors.navy,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
      ),
    );
  }
}
