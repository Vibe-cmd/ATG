import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../../map/widgets/you_are_here.dart';
import '../domain/ranking.dart';
import '../widgets/mechanic_card.dart';
import '../widgets/mechanic_pin.dart';

/// The problems offered as speciality chips on the map.
const _chipProblems = <Problem>[
  Problem.flatTyre,
  Problem.deadBattery,
  Problem.wontStart,
  Problem.engineTrouble,
  Problem.outOfFuel,
  Problem.accident,
  Problem.towing,
];

const _radii = [5.0, 10.0, 25.0];

/// Straight-line ETA used while the route loads or when it fails.
int straightLineEtaMin(double km) => (km / 25 * 60).ceil().clamp(1, 999);

/// `/map/mechanics`: verified mechanics near you, best match first (mockup B).
/// Avatar pins on the map, a "N verified nearby" pill, speciality chips, a
/// popup card for the selected mechanic and a peek strip of the others.
class NearbyMechanicsScreen extends ConsumerStatefulWidget {
  const NearbyMechanicsScreen({super.key, this.problem});

  /// A problem already chosen elsewhere; it pre-selects the speciality chip.
  final Problem? problem;

  @override
  ConsumerState<NearbyMechanicsScreen> createState() =>
      _NearbyMechanicsScreenState();
}

class _NearbyMechanicsScreenState extends ConsumerState<NearbyMechanicsScreen> {
  final _map = MapController();
  Problem? _problem;
  int _radiusIndex = 0;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _problem = widget.problem;
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _select(String id, LatLng point) {
    setState(() => _selectedId = id);
    _map.move(point, _map.camera.zoom);
  }

  void _send(RankedMechanic ranked) {
    final m = ranked.mechanic;
    final params = <String, String>{
      'mechanic': m.userId,
      'name': m.firstName,
      if (_problem != null) 'problem': _problem!.db,
    };
    context.push(Uri(path: '/request/new', queryParameters: params).toString());
  }

  Future<void> _call(String? phone, String name) async {
    if (phone == null) return;
    try {
      await ref.read(dialerServiceProvider).dial(phone, label: name);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the phone dialer.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final location = ref.watch(locationProvider);
    final radius = _radii[_radiusIndex];
    final query = NearbyQuery(location.position, radius);
    final nearby = ref.watch(nearbyMechanicsProvider(query));
    final top = MediaQuery.paddingOf(context).top + 10;
    final bottom = MediaQuery.paddingOf(context).bottom + 34;

    final ranked = nearby.maybeWhen(
      data: (list) => rankMechanics(
        list,
        origin: location.position,
        radiusKm: radius,
        problem: _problem,
        onlyMatching: _problem != null,
      ),
      orElse: () => const <RankedMechanic>[],
    );
    final selected = ranked.isEmpty
        ? null
        : ranked.firstWhere(
            (r) => r.mechanic.userId == _selectedId,
            orElse: () => ranked.first,
          );

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: location.position,
                initialZoom: 13.5,
                minZoom: 9,
                maxZoom: 18,
              ),
              children: [
                TileLayer(
                  urlTemplate: config.tileUrl,
                  userAgentPackageName: 'com.atg.anytimegarage',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: location.position,
                      width: 60,
                      height: 60,
                      child: const YouAreHere(),
                    ),
                    for (final r in ranked)
                      Marker(
                        point: r.mechanic.point,
                        width: 62,
                        height: 62,
                        child: MechanicPin(
                          mechanic: r.mechanic,
                          selected:
                              r.mechanic.userId == selected?.mechanic.userId,
                          onTap: () =>
                              _select(r.mechanic.userId, r.mechanic.point),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GlassPill(
                      label: 'Back',
                      icon: Icons.arrow_back_rounded,
                      onTap: () =>
                          context.canPop() ? context.pop() : context.go('/'),
                    ),
                    const Spacer(),
                    Flexible(
                      child: GlassPill(
                        label: nearby.isLoading
                            ? 'Looking…'
                            : '${ranked.length} verified nearby',
                        color: AtgColors.ok,
                        iconColor: AtgColors.ok,
                        icon: Icons.verified_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                GlassPill(label: location.areaText, icon: Icons.place_rounded),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _Chip(
                        label: 'All',
                        selected: _problem == null,
                        onTap: () => setState(() => _problem = null),
                      ),
                      for (final p in _chipProblems)
                        _Chip(
                          label: p.label,
                          selected: _problem == p,
                          onTap: () => setState(() => _problem = p),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: bottom,
            child: _BottomArea(
              loading: nearby.isLoading,
              error: nearby.hasError
                  ? 'We could not load nearby mechanics.'
                  : null,
              onRetry: () => ref.invalidate(nearbyMechanicsProvider(query)),
              ranked: ranked,
              selected: selected,
              origin: location.position,
              canWiden: _radiusIndex < _radii.length - 1,
              radius: radius,
              problem: _problem,
              onWiden: () => setState(() => _radiusIndex++),
              onSelect: (r) => _select(r.mechanic.userId, r.mechanic.point),
              onSend: _send,
              onCall: (r) => _call(r.mechanic.phone, r.mechanic.fullName),
              onSos: () => context.push(AppRoutes.newRequest),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Center(
      child: QuickReplyChip(label: label, selected: selected, onTap: onTap),
    ),
  );
}

class _BottomArea extends ConsumerWidget {
  const _BottomArea({
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.ranked,
    required this.selected,
    required this.origin,
    required this.canWiden,
    required this.radius,
    required this.problem,
    required this.onWiden,
    required this.onSelect,
    required this.onSend,
    required this.onCall,
    required this.onSos,
  });

  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final List<RankedMechanic> ranked;
  final RankedMechanic? selected;
  final LatLng origin;
  final bool canWiden;
  final double radius;
  final Problem? problem;
  final VoidCallback onWiden;
  final ValueChanged<RankedMechanic> onSelect;
  final ValueChanged<RankedMechanic> onSend;
  final ValueChanged<RankedMechanic> onCall;
  final VoidCallback onSos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (error != null) return ErrorCard(message: error!, onRetry: onRetry);
    final sel = selected;
    if (sel == null) {
      if (loading) return const SizedBox.shrink();
      return GlassCard(
        radius: AtgRadii.cardLg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              problem == null
                  ? 'No mechanics within ${radius.round()} km'
                  : 'No ${problem!.label.toLowerCase()} mechanics within '
                        '${radius.round()} km',
              style: AtgText.title(size: 17),
            ),
            const SizedBox(height: 4),
            Text(
              'Try a wider search, or send an SOS and we will keep looking.',
              style: AtgText.caption(size: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canWiden)
                  GlassPill(
                    label: 'Search wider',
                    icon: Icons.zoom_out_map_rounded,
                    onTap: onWiden,
                  ),
                GlassPill(
                  label: 'Send an SOS',
                  icon: Icons.sos_rounded,
                  color: AtgColors.red,
                  iconColor: AtgColors.red,
                  onTap: onSos,
                ),
              ],
            ),
          ],
        ),
      );
    }

    final route = ref.watch(
      routeProvider((from: sel.mechanic.point, to: origin)),
    );
    int eta(RankedMechanic r, {bool selectedOne = false}) {
      if (selectedOne) {
        final value = route.value;
        if (value != null) return value.durationMin.ceil().clamp(1, 999);
      }
      return straightLineEtaMin(r.distanceKm);
    }

    final others = [
      for (final r in ranked)
        if (r.mechanic.userId != sel.mechanic.userId) r,
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (others.isNotEmpty)
          SizedBox(
            height: 60,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: others.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => MechanicPeek(
                ranked: others[i],
                etaMin: eta(others[i]),
                onTap: () => onSelect(others[i]),
              ),
            ),
          ),
        if (others.isNotEmpty) const SizedBox(height: 12),
        MechanicCard(
          ranked: sel,
          etaMin: eta(sel, selectedOne: true),
          etaIsEstimate: route.value?.isEstimate ?? true,
          onSend: () => onSend(sel),
          onCall: () => onCall(sel),
        ),
      ],
    );
  }
}
