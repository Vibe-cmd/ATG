import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/tokens.dart';
import '../utils/live_job_text.dart';
import 'glass/glass.dart';

/// The map of a live job, shared by both sides: the client's pin, the
/// mechanic's marker gliding between positions, the route and an ETA pill.
/// It only draws; the screens decide what the positions and the ETA are.
class LiveJobMap extends ConsumerStatefulWidget {
  const LiveJobMap({
    super.key,
    required this.client,
    this.mechanic,
    this.route = const [],
    this.etaMin,
    this.leftKm,
    this.stale = false,
    this.viewerIsMechanic = false,
    this.height = 280,
    this.arrived = false,
  });

  final LatLng client;

  /// The mechanic's latest point, or null before any is known.
  final LatLng? mechanic;
  final List<LatLng> route;
  final double? etaMin;
  final double? leftKm;

  /// No position has arrived for a while.
  final bool stale;

  /// The viewer is the mechanic: they are the blue dot and the client is the
  /// red pin. Otherwise the other way round.
  final bool viewerIsMechanic;
  final double height;

  /// The mechanic is at the pin; the ETA pill says so.
  final bool arrived;

  @override
  ConsumerState<LiveJobMap> createState() => _LiveJobMapState();
}

class _LiveJobMapState extends ConsumerState<LiveJobMap>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  LatLng? _from;
  LatLng? _to;

  LatLng? get _shown {
    final to = _to;
    if (to == null) return null;
    final from = _from ?? to;
    final t = Curves.linear.transform(_glide.value);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  @override
  void initState() {
    super.initState();
    _to = widget.mechanic;
    _from = widget.mechanic;
  }

  @override
  void didUpdateWidget(LiveJobMap old) {
    super.didUpdateWidget(old);
    final next = widget.mechanic;
    if (next != null && next != old.mechanic) {
      final firstSight = old.mechanic == null;
      _from = _shown ?? next;
      _to = next;
      _glide.forward(from: 0);
      if (firstSight) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fit();
        });
      }
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    _map.dispose();
    super.dispose();
  }

  CameraFit _cameraFit() => CameraFit.coordinates(
    coordinates: [widget.client, ?widget.mechanic],
    padding: const EdgeInsets.fromLTRB(56, 70, 56, 56),
    maxZoom: 16,
  );

  void _fit() {
    if (widget.mechanic == null) {
      _map.move(widget.client, 15);
    } else {
      _map.fitCamera(_cameraFit());
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final mechanic = widget.mechanic;
    final eta = widget.arrived
        ? 'Arrived'
        : mechanic == null
        ? 'Waiting for a location…'
        : [
            'ETA ${etaLabel(widget.etaMin)}',
            if (widget.leftKm != null) distanceLabel(widget.leftKm),
          ].join(' · ');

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
                  initialCenter: widget.client,
                  initialZoom: 15,
                  minZoom: 9,
                  maxZoom: 18,
                  initialCameraFit: mechanic == null ? null : _cameraFit(),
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
                  AnimatedBuilder(
                    animation: _glide,
                    builder: (context, _) {
                      final at = _shown;
                      return MarkerLayer(
                        markers: [
                          Marker(
                            point: widget.client,
                            width: 60,
                            height: 60,
                            child: widget.viewerIsMechanic
                                ? const _ClientPin()
                                : const _Dot(label: 'Your position'),
                          ),
                          if (at != null)
                            Marker(
                              point: at,
                              width: 60,
                              height: 60,
                              child: widget.viewerIsMechanic
                                  ? const _Dot(label: 'Your position')
                                  : _MechanicMarker(stale: widget.stale),
                            ),
                        ],
                      );
                    },
                  ),
                  SimpleAttributionLayer.singleLink(
                    text: '© OpenStreetMap contributors',
                  ),
                ],
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: Row(
                children: [
                  // The pills take every pixel the Fit button leaves, so the
                  // ETA never shrinks to "ETA 5 mi…" on a narrow phone.
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Semantics(
                              liveRegion: true,
                              child: GlassPill(
                                label: eta,
                                icon: widget.arrived
                                    ? Icons.check_circle_rounded
                                    : Icons.timer_rounded,
                                color: widget.arrived
                                    ? AtgColors.ok
                                    : AtgColors.azure,
                                iconColor: widget.arrived
                                    ? AtgColors.ok
                                    : AtgColors.azure,
                              ),
                            ),
                          ),
                          if (widget.stale && mechanic != null) ...[
                            const SizedBox(width: 6),
                            const Flexible(
                              child: GlassPill(
                                label: 'Signal lost',
                                icon: Icons.signal_wifi_off_rounded,
                                color: AtgColors.warn,
                                iconColor: AtgColors.warn,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GlassPill(
                    label: 'Fit',
                    icon: Icons.center_focus_strong_rounded,
                    onTap: _fit,
                    semanticLabel: 'Show both positions',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Center(
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AtgColors.azure.withValues(alpha: 0.18),
        ),
        child: Center(
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AtgColors.azure,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ClientPin extends StatelessWidget {
  const _ClientPin();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'The driver',
    child: const Icon(
      Icons.location_on_rounded,
      color: AtgColors.red,
      size: 46,
    ),
  );
}

class _MechanicMarker extends StatelessWidget {
  const _MechanicMarker({required this.stale});

  final bool stale;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Your mechanic',
    child: Center(
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(colors: AtgColors.ctaGradient),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: AtgColors.azure.withValues(alpha: 0.4),
              blurRadius: 12,
            ),
          ],
        ),
        child: Icon(
          Icons.build_rounded,
          color: Colors.white.withValues(alpha: stale ? 0.5 : 1),
          size: 22,
        ),
      ),
    ),
  );
}
