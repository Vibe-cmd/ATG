import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/live_job_text.dart';
import '../../../core/widgets/chat_pill.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/live_job_map.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import 'assigned_mechanic_card.dart';
import '../../../core/widgets/fuel_order_card.dart';
import 'quote_panel.dart';
import 'start_code_card.dart';

/// The client's screen from accept to the end of the work: the live map with
/// both positions and a falling ETA, the mechanic, the start code, the quote,
/// the timeline, chat and call.
class LiveJobView extends ConsumerStatefulWidget {
  const LiveJobView({super.key, required this.request});

  final ServiceRequest request;

  @override
  ConsumerState<LiveJobView> createState() => _LiveJobViewState();
}

class _LiveJobViewState extends ConsumerState<LiveJobView> {
  Timer? _clock;
  LatLng? _routeFrom;

  /// When this screen first saw the mechanic on the way with no position yet.
  /// "Signal lost" needs a position that went quiet, or a silence that has
  /// lasted [staleAfter] from the moment they set off; not the first second.
  DateTime? _waitingSince;
  bool _cancelling = false;
  String? _error;

  static const _steps = [
    TimelineStep('Request sent'),
    TimelineStep('Mechanic accepted'),
    TimelineStep('On the way'),
    TimelineStep('Arrived'),
    TimelineStep('Work in progress'),
    TimelineStep('Done'),
  ];

  @override
  void initState() {
    super.initState();
    // Re-check "signal lost" even when no new position arrives.
    _clock = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  int _index(RequestStatus s) => switch (s) {
    RequestStatus.accepted => 2,
    RequestStatus.enRoute => 3,
    RequestStatus.arrived => 4,
    RequestStatus.inService => 5,
    _ => 6,
  };

  String _headline(RequestStatus s) => switch (s) {
    RequestStatus.accepted => 'A mechanic is on it',
    RequestStatus.enRoute => 'Help is on the way',
    RequestStatus.arrived => 'Your mechanic has arrived',
    RequestStatus.inService => 'Work in progress',
    _ => 'Your request',
  };

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: const Text(
          'Your mechanic is already helping you. They will be told you '
          'cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _cancelling = true;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .cancel(widget.request.id, reason: 'Cancelled by the client');
    if (!mounted) return;
    setState(() {
      _cancelling = false;
      _error = result.failureOrNull?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final details = ref.watch(counterpartProvider(r.id));
    final fix = ref.watch(mechanicFixProvider(r.id)).value;
    final arrived =
        r.status == RequestStatus.arrived ||
        r.status == RequestStatus.inService;
    final onTheWay = r.status == RequestStatus.enRoute;
    final now = DateTime.now().toUtc();
    if (!onTheWay) {
      _waitingSince = null;
    } else if (fix == null) {
      _waitingSince ??= now;
    }
    final lost = signalLost(
      onTheWay: onTheWay,
      now: now,
      fixAt: fix?.at,
      waitingSince: _waitingSince,
    );

    final saved = details.value?.mechanicPoint;
    final mechanic = fix?.point ?? saved;
    _routeFrom ??= fix?.point;

    // ETA: the mechanic's own figure, else a straight-line guess at 25 km/h.
    double? eta = fix?.etaMin;
    double? leftKm = fix?.leftKm;
    if (eta == null && mechanic != null && !arrived) {
      leftKm = haversineKm(mechanic, r.position);
      eta = leftKm / 25 * 60;
    }

    var route = const <LatLng>[];
    final from = _routeFrom;
    if (onTheWay && from != null) {
      route =
          ref
              .watch(jobRouteProvider((from: from, to: r.position)))
              .value
              ?.points ??
          const <LatLng>[];
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GlassPill(
              label: 'Home',
              icon: Icons.home_rounded,
              onTap: () => context.go('/'),
            ),
            const Spacer(),
            StatusChip(label: r.status.label, color: AtgColors.ok, dot: true),
          ],
        ),
        const SizedBox(height: 14),
        Text(_headline(r.status), style: AtgText.headline(30)),
        const SizedBox(height: 12),
        LiveJobMap(
          client: r.position,
          mechanic: mechanic,
          route: route,
          etaMin: eta,
          leftKm: leftKm,
          arrived: arrived,
          stale: lost,
        ),
        const SizedBox(height: 14),
        details.when(
          loading: () => const GlassCard(
            child: Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
          ),
          error: (_, _) => ErrorCard(
            message: 'We could not load the mechanic’s details.',
            onRetry: () => ref.invalidate(counterpartProvider(r.id)),
          ),
          data: (c) => AssignedMechanicCard(details: c),
        ),
        if (r.fuel != null) ...[
          const SizedBox(height: 12),
          FuelOrderCard(order: r.fuel!),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ChatPill(
              requestId: r.id,
              onTap: () => context.push(AppRoutes.requestChat(r.id)),
            ),
          ],
        ),
        if (r.status == RequestStatus.arrived) ...[
          const SizedBox(height: 14),
          StartCodeCard(requestId: r.id),
        ],
        // A fuel delivery has a fixed price, so there is no quote to answer.
        if (r.status == RequestStatus.inService && !r.isFuelDelivery) ...[
          const SizedBox(height: 14),
          QuotePanel(requestId: r.id),
        ],
        const SizedBox(height: 14),
        GlassCard(
          child: StatusTimeline(steps: _steps, currentIndex: _index(r.status)),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          ErrorCard(message: _error!),
        ],
        if (r.status != RequestStatus.inService) ...[
          const SizedBox(height: 18),
          Center(
            child: GlassPill(
              label: _cancelling ? 'Cancelling…' : 'Cancel request',
              icon: Icons.close_rounded,
              color: AtgColors.red,
              iconColor: AtgColors.red,
              onTap: _cancelling ? null : _cancel,
            ),
          ),
        ],
      ],
    );
  }
}
