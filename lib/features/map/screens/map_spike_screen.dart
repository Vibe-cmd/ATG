import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/pune_areas.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/glass_scope.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../widgets/frame_stats_pill.dart';

/// Tints the colourful OSM tiles toward the Glass Haven sky: desaturate,
/// lighten and push toward pale blue (DESIGN.md "Map tint").
const skyTint = ColorFilter.matrix(<double>[
  // R
  0.43, 0.41, 0.04, 0, 28,
  // G
  0.12, 0.72, 0.04, 0, 30,
  // B
  0.12, 0.41, 0.36, 0, 36,
  // A
  0, 0, 0, 1, 0,
]);

/// Map spike: tinted OpenStreetMap centred on Pune with glass pills on top.
/// It exists to prove the glass look stays smooth over a moving map on the
/// real phone. In the demo profile, tapping the map moves the simulated
/// position.
class MapSpikeScreen extends ConsumerStatefulWidget {
  const MapSpikeScreen({super.key});

  @override
  ConsumerState<MapSpikeScreen> createState() => _MapSpikeScreenState();
}

class _MapSpikeScreenState extends ConsumerState<MapSpikeScreen> {
  final _map = MapController();
  StreamSubscription<LatLng>? _sub;
  LatLng _position = defaultPunePosition;

  @override
  void initState() {
    super.initState();
    final location = ref.read(locationServiceProvider);
    // The live profile has no location service until Phase 2.
    try {
      _position = location.current;
      _sub = location.changes.listen((p) {
        if (mounted) setState(() => _position = p);
      });
    } on UnimplementedError {
      _position = defaultPunePosition;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _map.dispose();
    super.dispose();
  }

  void _onTap(LatLng point) {
    if (ref.read(simProfileProvider) != SimProfile.demo) return;
    ref.read(simLocationServiceProvider).setPosition(point);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final reduce = ref.watch(reduceEffectsProvider);
    final area = nearestPuneArea(_position);
    final top = MediaQuery.paddingOf(context).top + 10;
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    final demo = ref.watch(simProfileProvider) == SimProfile.demo;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _position,
                initialZoom: 13.5,
                minZoom: 9,
                maxZoom: 18,
                onTap: (_, point) => _onTap(point),
              ),
              children: [
                ColorFiltered(
                  colorFilter: skyTint,
                  child: TileLayer(
                    urlTemplate: config.tileUrl,
                    userAgentPackageName: 'com.atg.anytimegarage',
                  ),
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _position,
                      width: 56,
                      height: 56,
                      child: const _YouAreHere(),
                    ),
                  ],
                ),
                SafeArea(
                  child: SimpleAttributionLayer.singleLink(
                    text: '© OpenStreetMap contributors',
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: top,
            left: 16,
            right: 16,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassPill(
                  label: 'Back',
                  icon: Icons.arrow_back_rounded,
                  onTap: () =>
                      context.canPop() ? context.pop() : context.go('/'),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: GlassPill(
                    label: '${area.name} · live',
                    icon: Icons.place_rounded,
                  ),
                ),
                const Spacer(),
                const GlassPill(
                  label: 'Map spike',
                  color: AtgColors.ok,
                  iconColor: AtgColors.ok,
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: bottom + 26,
            child: GlassCard(
              radius: AtgRadii.cardLg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Does the glass stay smooth?',
                    style: AtgText.title(size: 18),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    demo
                        ? 'Pan and pinch the map. Tap it to move the simulated '
                              'position.'
                        : 'Pan and pinch the map.',
                    style: AtgText.caption(size: 12.5),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      const FrameStatsPill(),
                      GlassPill(
                        label: reduce ? 'Effects: reduced' : 'Effects: full',
                        icon: Icons.blur_on_rounded,
                        onTap: () => ref
                            .read(reduceEffectsProvider.notifier)
                            .set(!reduce),
                      ),
                      GlassPill(
                        label: 'Recentre',
                        icon: Icons.my_location_rounded,
                        onTap: () => _map.move(_position, 14),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _YouAreHere extends StatelessWidget {
  const _YouAreHere();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Your simulated position',
      child: Center(
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AtgColors.azure.withValues(alpha: 0.18),
          ),
          child: Center(
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AtgColors.azure,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: AtgColors.azure.withValues(alpha: 0.5),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
