import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/pune_areas.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../widgets/you_are_here.dart';
import 'map_spike_screen.dart' show skyTint;

/// `/map/live`: where you are. A position marker, a recentre button and an
/// address pill with the nearest Pune area. In the demo profile you can tap
/// the map or pick a preset place to move the simulated position; the live
/// profile follows the real GPS.
class LiveMapScreen extends ConsumerStatefulWidget {
  const LiveMapScreen({super.key});

  @override
  ConsumerState<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends ConsumerState<LiveMapScreen> {
  final _map = MapController();

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _moveTo(LatLng point) {
    if (ref.read(simProfileProvider) != SimProfile.demo) return;
    ref.read(simLocationServiceProvider).setPosition(point);
  }

  void _recentre(LatLng position) => _map.move(position, 14.5);

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final location = ref.watch(locationProvider);
    final demo = ref.watch(simProfileProvider) == SimProfile.demo;
    final top = MediaQuery.paddingOf(context).top + 10;
    // Leave a strip under the card so the OpenStreetMap credit stays readable.
    final bottom = MediaQuery.paddingOf(context).bottom + 34;
    final here = nearestPuneArea(location.position);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: location.position,
                initialZoom: 14.5,
                minZoom: 9,
                maxZoom: 18,
                onTap: (_, point) => _moveTo(point),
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
                      point: location.position,
                      width: 60,
                      height: 60,
                      child: YouAreHere(
                        label: demo
                            ? 'Your simulated position'
                            : 'Your position',
                      ),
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
                    label: location.isReady
                        ? '${location.areaText} · live'
                        : location.areaText,
                    icon: Icons.place_rounded,
                    color: location.isReady ? AtgColors.ink : AtgColors.red,
                    iconColor: location.isReady
                        ? AtgColors.azure
                        : AtgColors.red,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: bottom,
            child: GlassCard(
              radius: AtgRadii.cardLg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Where you are',
                          style: AtgText.title(size: 18),
                        ),
                      ),
                      GlassPill(
                        label: 'Recentre',
                        icon: Icons.my_location_rounded,
                        onTap: () => _recentre(location.position),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    demo
                        ? 'Simulated position. Tap the map or pick a place to '
                              'move it.'
                        : 'Your phone’s location, shown on the map.',
                    style: AtgText.caption(size: 12.5),
                  ),
                  if (!location.isReady &&
                      location.status != LocationStatus.locating) ...[
                    const SizedBox(height: 12),
                    ErrorCard(
                      message: switch (location.status) {
                        LocationStatus.serviceOff =>
                          'Location is switched off on this phone. Turn it on '
                              'and try again.',
                        LocationStatus.deniedForever =>
                          'Location is blocked for ATG. Allow it in the phone’s '
                              'app settings, then try again.',
                        _ => 'ATG needs your location to find help near you.',
                      },
                      onRetry: () =>
                          ref.read(locationProvider.notifier).retry(),
                    ),
                  ],
                  if (demo) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: puneAreas.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final area = puneAreas[i];
                          return Center(
                            child: QuickReplyChip(
                              label: area.name,
                              selected: area.name == here.name,
                              onTap: () {
                                _moveTo(area.point);
                                _map.move(area.point, 14.5);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
