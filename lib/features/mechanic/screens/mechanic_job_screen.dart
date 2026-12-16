import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/pune_areas.dart';
import '../../../core/models/job_models.dart';
import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/services/mover_service.dart';
import '../../../core/services/realtime_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/utils/live_job_text.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/chat_pill.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/invoice_pill.dart';
import '../../../core/widgets/live_job_map.dart';
import '../../../core/widgets/fuel_order_card.dart';
import '../../../core/widgets/quote_lines.dart';
import '../../../core/widgets/request_media_view.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../domain/trip_broadcaster.dart';

/// How fast the simulated mechanic drives, before time warp.
const _simSpeedKmh = 30.0;

/// `/m/job/:id`: the mechanic's working screen after accepting. Start driving,
/// share the live position, mark arrival, enter the client's start code, send
/// a quote, finish the job and see the payment land.
class MechanicJobScreen extends ConsumerStatefulWidget {
  const MechanicJobScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<MechanicJobScreen> createState() => _MechanicJobScreenState();
}

class _MechanicJobScreenState extends ConsumerState<MechanicJobScreen> {
  // The trip.
  StreamSubscription<MoverFix>? _trip;
  List<LatLng> _route = const [];
  LatLng? _here;
  double? _etaMin;
  double? _leftKm;
  bool _tripDone = false;
  bool _tripStarting = false;

  // The start code.
  final _code = TextEditingController();
  bool _checking = false;
  String? _codeMessage;
  int _lockLeft = 0;
  Timer? _lockTick;

  bool _busy = false;
  String? _error;

  String get _id => widget.requestId;

  // Kept in a field: `ref` cannot be read once the widget is being disposed.
  late final RealtimeService _realtime;

  @override
  void initState() {
    super.initState();
    _realtime = ref.read(realtimeServiceProvider);
  }

  @override
  void dispose() {
    _stopTrip();
    _lockTick?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _stopTrip() {
    _trip?.cancel();
    _trip = null;
    _realtime.leave(locChannel(_id));
  }

  /// Starts moving and sharing position for a request that is en route. Safe
  /// to call again: it does nothing while a trip is running.
  Future<void> _startTrip(ServiceRequest r) async {
    if (_trip != null || _tripStarting || _tripDone) return;
    _tripStarting = true;
    final config = ref.read(appConfigProvider);
    final location = ref.read(locationServiceProvider);
    final rt = ref.read(realtimeServiceProvider);
    final repo = ref.read(jobRepositoryProvider);

    final broadcaster = TripBroadcaster(
      send: (fix) => rt.broadcast(locChannel(_id), fix.toPayload()),
      save: (p) async {
        await repo.savePosition(p);
      },
    );
    double warp() => ref.read(timeWarpProvider);

    void onFix(MoverFix fix) {
      broadcaster.onFix(
        fix,
        timeWarp: config.simProfile == SimProfile.demo ? warp() : 1,
      );
      if (!mounted) return;
      setState(() {
        _here = fix.point;
        _leftKm = fix.remainingKm;
        _etaMin = etaMinutes(
          fix.remainingKm,
          fix.speedKmh,
          timeWarp: config.simProfile == SimProfile.demo ? warp() : 1,
        );
        if (fix.done) _tripDone = true;
      });
    }

    if (config.simProfile == SimProfile.demo) {
      // The mechanic's phone position is simulated: drive from there (or from
      // 1.5 km away if it is on top of the client) along the street route.
      final start = demoTripStart(location.current, r.position);
      final result = await ref
          .read(jobRoutingServiceProvider)
          .route(start, r.position);
      if (!mounted) return;
      setState(() => _route = result.points);
      _trip = ref
          .read(moverServiceProvider)
          .follow(result.points, speedKmh: _simSpeedKmh, timeWarp: warp)
          .listen(onFix);
    } else {
      // Live: the phone's GPS is the position.
      MoverFix gps(LatLng p) => MoverFix(
        point: p,
        traveledKm: 0,
        remainingKm: haversineKm(p, r.position),
        speedKmh: 25,
      );
      onFix(gps(location.current));
      _trip = location.changes.map(gps).listen(onFix);
    }
    _tripStarting = false;
  }

  Future<void> _run(Future<Result<void>> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull?.message;
    });
  }

  Future<void> _setStatus(RequestStatus next) =>
      _run(() => ref.read(jobRepositoryProvider).setStatus(_id, next));

  Future<void> _arrived() async {
    await _setStatus(RequestStatus.arrived);
    if (mounted && _error == null) _stopTrip();
  }

  Future<void> _finish(Quote? quote, {bool fixedPrice = false}) async {
    // A fuel delivery is billed at the price shown when it was ordered, so
    // there is no quote to warn about.
    if (quote == null && !fixedPrice) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Finish without a quote?'),
          content: const Text(
            'No bill will be sent and the client will not be asked to pay. '
            'Send a quote first if you want to be paid.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Finish job'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await _setStatus(RequestStatus.completed);
  }

  Future<void> _checkCode() async {
    final entered = _code.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(entered)) {
      setState(() => _codeMessage = 'Enter the 4 digits the client reads out.');
      return;
    }
    setState(() {
      _checking = true;
      _codeMessage = null;
    });
    final result = await ref
        .read(jobRepositoryProvider)
        .verifyStartCode(_id, entered);
    if (!mounted) return;
    switch (result) {
      case Ok(:final value):
        if (value.ok) {
          _code.clear();
          setState(() {
            _checking = false;
            _codeMessage = null;
          });
        } else if (value.isLocked) {
          _lock(value.lockedSeconds!);
          _code.clear();
          setState(() => _checking = false);
        } else {
          _code.clear();
          setState(() {
            _checking = false;
            _codeMessage =
                'That code is not right. ${value.attemptsLeft} '
                '${value.attemptsLeft == 1 ? 'try' : 'tries'} left.';
          });
        }
      case Err(:final failure):
        setState(() {
          _checking = false;
          _codeMessage = failure.message;
        });
    }
  }

  /// Counts the lock down once a second (ticks, not the clock, so it is exact
  /// under test).
  void _lock(int seconds) {
    _lockLeft = seconds;
    _lockTick?.cancel();
    _lockTick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _lockLeft = _lockLeft > 0 ? _lockLeft - 1 : 0);
      if (_lockLeft == 0) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionUserIdProvider).value;
    final requestAsync = ref.watch(requestByIdProvider(_id));
    final r = requestAsync.value;

    // Money arrived: today's earnings change.
    ref.listen(paymentProvider(_id), (_, next) {
      if (next.value != null) ref.invalidate(earningsTodayProvider);
    });

    Widget body;
    if (requestAsync.isLoading && r == null) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator(color: AtgColors.azure)),
      );
    } else if (r == null || r.mechanicId != me) {
      body = GlassCard(
        child: Text(
          'This is not one of your jobs, or it is no longer available.',
          style: AtgText.body(size: 14),
        ),
      );
    } else {
      // Resume sharing if the screen was reopened mid-trip.
      if (r.status == RequestStatus.enRoute) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _startTrip(r);
        });
      } else if (r.status != RequestStatus.accepted && _trip != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _stopTrip();
        });
      }
      body = _buildJob(context, r);
    }

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GlassPill(
                    label: 'Dashboard',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go(AppRoutes.mechanicDashboard),
                  ),
                  const SizedBox(width: 10),
                  if (r != null)
                    Flexible(
                      child: StatusChip(
                        label: r.status.label,
                        color: switch (r.status) {
                          RequestStatus.cancelled => AtgColors.red,
                          RequestStatus.completed => AtgColors.azure,
                          _ => AtgColors.ok,
                        },
                        dot: r.status.isAssigned,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              body,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJob(BuildContext context, ServiceRequest r) {
    final details = ref.watch(counterpartProvider(r.id));
    final quote = ref.watch(quoteProvider(r.id)).value;
    final clientFix = ref.watch(clientFixProvider(r.id)).value;
    final saved = ref.watch(mechanicProvider).value;
    final here =
        _here ??
        (saved?.lat != null && saved?.lng != null
            ? LatLng(saved!.lat!, saved.lng!)
            : null);
    final clientPoint = clientFix?.point ?? r.position;
    final arrived =
        r.status == RequestStatus.arrived ||
        r.status == RequestStatus.inService ||
        r.status == RequestStatus.completed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(switch (r.status) {
          RequestStatus.accepted => 'You have the job',
          RequestStatus.enRoute => 'Heading to the client',
          RequestStatus.arrived => 'You have arrived',
          RequestStatus.inService => 'Work in progress',
          RequestStatus.completed => 'Job done',
          RequestStatus.cancelled => 'Job cancelled',
          _ => 'Job',
        }, style: AtgText.headline(30)),
        const SizedBox(height: 12),
        if (r.status != RequestStatus.cancelled &&
            r.status != RequestStatus.completed) ...[
          LiveJobMap(
            client: clientPoint,
            mechanic: here,
            route: _route,
            etaMin: _etaMin,
            leftKm: _leftKm,
            arrived: arrived,
            viewerIsMechanic: true,
          ),
          const SizedBox(height: 14),
        ],
        details.when(
          loading: () => const GlassCard(
            child: Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
          ),
          error: (_, _) => r.status.isAssigned
              ? ErrorCard(
                  message: 'We could not load the client’s details.',
                  onRetry: () => ref.invalidate(counterpartProvider(r.id)),
                )
              : const SizedBox.shrink(),
          data: (c) => _ClientCard(request: r, details: c),
        ),
        if (r.fuel != null) ...[
          const SizedBox(height: 12),
          FuelOrderCard(
            order: r.fuel!,
            note: 'Fixed price. You cannot change it, and no quote is needed.',
          ),
        ],
        // Unlocked by accepting: the storage policy refuses a candidate.
        if (r.status.isAssigned && r.hasMedia) ...[
          const SizedBox(height: 12),
          RequestMediaView(photoPath: r.photoPath, voicePath: r.voicePath),
        ],
        if (r.status.isAssigned) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ChatPill(
                requestId: r.id,
                onTap: () => context.push(AppRoutes.mechanicJobChat(r.id)),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        ..._actions(context, r, quote),
        if (_error != null) ...[
          const SizedBox(height: 12),
          ErrorCard(message: _error!),
        ],
      ],
    );
  }

  List<Widget> _actions(BuildContext context, ServiceRequest r, Quote? quote) {
    switch (r.status) {
      case RequestStatus.accepted:
        return [
          PrimaryCta(
            label: _busy ? 'Starting…' : 'Start driving',
            icon: Icons.navigation_rounded,
            loading: _busy,
            onPressed: _busy ? null : () => _setStatus(RequestStatus.enRoute),
          ),
          const SizedBox(height: 8),
          Text(
            'The client sees you moving on their map as soon as you start.',
            textAlign: TextAlign.center,
            style: AtgText.caption(size: 12.5),
          ),
        ];
      case RequestStatus.enRoute:
        return [
          if (_tripDone)
            GlassCard(
              child: Row(
                children: [
                  const Icon(Icons.flag_rounded, color: AtgColors.ok),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'You are at the client’s pin. Tap “I’ve arrived”.',
                      style: AtgText.body(size: 13),
                    ),
                  ),
                ],
              ),
            ),
          if (_tripDone) const SizedBox(height: 10),
          PrimaryCta(
            label: _busy ? 'Saving…' : 'I’ve arrived',
            icon: Icons.place_rounded,
            loading: _busy,
            onPressed: _busy ? null : _arrived,
          ),
        ];
      case RequestStatus.arrived:
        final lock = _lockLeft;
        return [
          GlassCard(
            radius: AtgRadii.cardLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Enter the start code', style: AtgText.title(size: 18)),
                const SizedBox(height: 4),
                Text(
                  'Ask the client for the 4-digit code on their screen. The '
                  'job starts when it matches.',
                  style: AtgText.caption(size: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  enabled: !_checking && lock == 0,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: AtgText.headline(34),
                  onSubmitted: (_) => _checkCode(),
                  decoration: const InputDecoration(
                    hintText: '••••',
                    counterText: '',
                    labelText: 'Start code',
                  ),
                ),
                if (lock > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Too many wrong codes. Try again in $lock s.',
                      style: AtgText.body(size: 13, color: AtgColors.red),
                    ),
                  )
                else if (_codeMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _codeMessage!,
                        style: AtgText.body(size: 13, color: AtgColors.red),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                PrimaryCta(
                  label: _checking ? 'Checking…' : 'Start job',
                  icon: Icons.play_arrow_rounded,
                  loading: _checking,
                  onPressed: _checking || lock > 0 ? null : _checkCode,
                ),
              ],
            ),
          ),
        ];
      case RequestStatus.inService:
        final fixed = r.isFuelDelivery;
        final canFinish = fixed || quote == null || quote.isAccepted;
        return [
          if (!fixed) ...[
            _QuoteStatus(request: r, quote: quote),
            const SizedBox(height: 12),
          ],
          PrimaryCta(
            label: _busy ? 'Saving…' : 'Mark job done',
            icon: Icons.check_circle_rounded,
            loading: _busy,
            onPressed: _busy || !canFinish
                ? null
                : () => _finish(quote, fixedPrice: fixed),
          ),
          if (!canFinish) ...[
            const SizedBox(height: 8),
            Text(
              quote.isProposed
                  ? 'Waiting for the client to answer your quote.'
                  : 'The client declined. Send a new quote to continue.',
              textAlign: TextAlign.center,
              style: AtgText.caption(size: 12.5),
            ),
          ],
        ];
      case RequestStatus.completed:
        return [_CompletedPanel(requestId: r.id)];
      case RequestStatus.cancelled:
        return [
          GlassCard(
            child: Text(
              'The client cancelled this job. You are free to take new ones.',
              style: AtgText.body(size: 14),
            ),
          ),
          const SizedBox(height: 12),
          PrimaryCta(
            label: 'Back to dashboard',
            onPressed: () => context.go(AppRoutes.mechanicDashboard),
          ),
        ];
      default:
        return const [];
    }
  }
}

class _ClientCard extends ConsumerWidget {
  const _ClientCard({required this.request, required this.details});

  final ServiceRequest request;
  final Counterpart details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarBadge(name: details.fullName, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Text(details.fullName, style: AtgText.title(size: 19)),
              ),
              StatusChip(label: request.problem.label, color: AtgColors.red),
            ],
          ),
          if (triageChipsFrom(request.triage).isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              key: const ValueKey('job-triage-chips'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final chip in triageChipsFrom(request.triage))
                  StatusChip(label: chip, color: AtgColors.ink),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: KvTile(
                  label: 'Vehicle',
                  value: details.vehicleLabel.isEmpty
                      ? '—'
                      : details.vehicleLabel,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(
                  label: 'Registration',
                  value: details.regNumber ?? '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.place_rounded, size: 16, color: AtgColors.mute),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  details.clientPoint == null
                      ? 'Location unavailable'
                      : '${areaLabel(details.clientPoint!)} · '
                            '${details.clientPoint!.latitude.toStringAsFixed(5)}, '
                            '${details.clientPoint!.longitude.toStringAsFixed(5)}',
                  style: AtgText.body(size: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.phone_rounded, size: 16, color: AtgColors.mute),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  details.phone ?? 'No number',
                  style: AtgText.body(size: 13),
                ),
              ),
              GlassPill(
                label: 'Call',
                icon: Icons.call_rounded,
                onTap: details.phone == null
                    ? null
                    : () => ref
                          .read(dialerServiceProvider)
                          .dial(details.phone!, label: details.fullName),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The quote state while working: not sent, waiting, declined or accepted.
class _QuoteStatus extends StatelessWidget {
  const _QuoteStatus({required this.request, required this.quote});

  final ServiceRequest request;
  final Quote? quote;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Quote', style: AtgText.title(size: 18))),
              if (q != null)
                switch (q.status) {
                  QuoteStatus.proposed => const StatusChip(
                    label: 'Waiting for the client',
                    color: AtgColors.warn,
                  ),
                  QuoteStatus.accepted => const StatusChip(
                    label: 'Accepted',
                    color: AtgColors.ok,
                    dot: true,
                  ),
                  QuoteStatus.rejected => const StatusChip(
                    label: 'Declined',
                    color: AtgColors.red,
                  ),
                },
            ],
          ),
          const SizedBox(height: 8),
          if (q == null)
            Text(
              'Send the client a price. They accept it before you finish.',
              style: AtgText.caption(size: 13),
            )
          else
            QuoteLines(items: q.items, total: q.total),
          if (q == null || !q.isAccepted) ...[
            const SizedBox(height: 12),
            GlassPill(
              label: q == null
                  ? 'Send a quote'
                  : q.isProposed
                  ? 'Edit quote'
                  : 'Send a new quote',
              icon: Icons.receipt_long_rounded,
              onTap: () => context.push(AppRoutes.mechanicJobQuote(request.id)),
            ),
          ],
        ],
      ),
    );
  }
}

/// After the job is done: waiting for the client's payment, then the receipt.
class _CompletedPanel extends ConsumerWidget {
  const _CompletedPanel({required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quote = ref.watch(quoteProvider(requestId)).value;
    final payment = ref.watch(paymentProvider(requestId)).value;
    final entry = ref
        .watch(jobEntryProvider((id: requestId, asMechanic: true)))
        .value;
    final billed = quote != null && quote.isAccepted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          radius: AtgRadii.cardLg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!billed)
                Text(
                  'No bill was sent for this job.',
                  style: AtgText.body(size: 14),
                )
              else if (payment == null) ...[
                Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AtgColors.azure,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Waiting for the client to pay ${rupeeText(quote.total)}',
                        style: AtgText.title(size: 16),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Row(
                  children: [
                    const Icon(Icons.verified_rounded, color: AtgColors.ok),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Paid ${rupeeText(payment.amount)} by '
                        '${payment.method.label}',
                        style: AtgText.title(size: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Receipt ${payment.receiptNo}',
                  style: AtgText.caption(size: 12.5),
                ),
              ],
            ],
          ),
        ),
        if (entry != null && entry.paid) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: InvoicePill(entry: entry, forMechanic: true),
          ),
        ],
        const SizedBox(height: 18),
        PrimaryCta(
          label: 'Back to dashboard',
          icon: Icons.dashboard_rounded,
          onPressed: () => context.go(AppRoutes.mechanicDashboard),
        ),
      ],
    );
  }
}
