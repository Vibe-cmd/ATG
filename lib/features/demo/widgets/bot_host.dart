import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/demo.dart';
import '../../../core/models/request_models.dart';
import '../../../core/services/demo_providers.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/utils/live_job_text.dart';
import '../../mechanic/domain/trip_broadcaster.dart';
import '../domain/bot_engine.dart';
import '../providers/director_providers.dart';

/// How fast the simulated mechanic drives, in km/h (the same as a real mechanic
/// in the Demo profile).
const _botSpeedKmh = 30.0;

/// The "bot mode": while Autopilot is on, a simulated mechanic plays the
/// mechanic side of the presenter's own request, from accept to complete, and
/// drives to the client on the map. It lives above the router, so it keeps
/// working whatever screen is open. Demo profile only.
class BotHost extends ConsumerStatefulWidget {
  const BotHost({super.key});

  @override
  ConsumerState<BotHost> createState() => _BotHostState();
}

class _BotHostState extends ConsumerState<BotHost> {
  /// The request the bot is working on (or has declined to work on).
  String? _handling;
  BotEngine? _engine;
  Timer? _grace;

  @override
  void dispose() {
    _grace?.cancel();
    _engine?.cancel();
    super.dispose();
  }

  void _consider() {
    final demo = ref.read(simProfileProvider) == SimProfile.demo;
    final auto = ref.read(autopilotProvider);
    final request = ref.read(activeRequestProvider).value;

    // The bots were turned off, or the profile left Demo: stop now.
    if (!demo || !auto) {
      _stop();
      return;
    }
    // The request left the active slot. When the bot just finished the job,
    // that is the job ending, and the bot is about to report it. Otherwise (the
    // client cancelled) stop it once it has had a moment to finish.
    if (request == null || !request.status.isOpen) {
      _grace?.cancel();
      _grace = Timer(const Duration(seconds: 1), () {
        if (_engine != null && !_activeRequestOpen()) _stop();
      });
      return;
    }
    if (request.id == _handling) return;
    if (!request.isSearching) return; // someone else already holds it

    _stop();
    _handling = request.id;
    unawaited(_run(request));
  }

  bool _activeRequestOpen() =>
      ref.read(activeRequestProvider).value?.status.isOpen ?? false;

  void _stop() {
    final running = _engine;
    _engine = null;
    _handling = null;
    if (running != null) {
      running.cancel();
      ref.read(botStatusProvider.notifier).set(BotStatus.idle);
    }
  }

  Future<void> _run(ServiceRequest request) async {
    final status = ref.read(botStatusProvider.notifier);
    final plan = ref.read(botPlanProvider);
    final repo = ref.read(demoRepositoryProvider);
    final engine = BotEngine(
      repo: repo,
      travel: (id, cancelled) => _drive(request, cancelled),
    );
    _engine = engine;

    status.set(
      BotStatus(
        plan.holdBack
            ? 'Holding back: nobody will accept'
            : 'A demo mechanic is reading the request…',
      ),
    );

    final run = await engine.drive(
      request.id,
      plan: plan,
      fuel: request.kind == RequestKind.fuelDelivery,
      onStep: (step) {
        if (!mounted) return;
        status.set(BotStatus(_say(step), step: step));
      },
    );
    if (!mounted || !identical(_engine, engine)) return;
    _engine = null; // finished: the last status stays on show
    status.set(
      BotStatus(switch (run.outcome) {
        BotOutcome.completed => 'Job completed by the demo mechanic',
        BotOutcome.heldBack => 'Holding back: nobody accepted',
        BotOutcome.cancelled => 'Stopped',
        BotOutcome.failed => 'Stopped: ${run.message ?? 'a step failed'}',
      }, outcome: run.outcome),
    );
  }

  String _say(BotAction step) => switch (step) {
    BotAction.accept => 'Accepted. Driving over…',
    BotAction.enRoute => 'En route',
    BotAction.arrived => 'Arrived',
    BotAction.start => 'Job started',
    BotAction.quote => 'Quote sent: waiting for you to accept',
    BotAction.complete => 'Completed',
  };

  /// The simulated drive: positions go out on the job's channel, so the
  /// client's map shows the mechanic coming, exactly as for a real mechanic.
  Future<void> _drive(ServiceRequest request, bool Function() cancelled) async {
    final rt = ref.read(realtimeServiceProvider);
    final routing = ref.read(jobRoutingServiceProvider);
    final mover = ref.read(moverServiceProvider);
    double warp() => ref.read(timeWarpProvider);

    final start = demoTripStart(request.position, request.position);
    final route = await routing.route(start, request.position);
    if (cancelled()) return;

    final broadcaster = TripBroadcaster(
      send: (fix) => rt.broadcast(locChannel(request.id), fix.toPayload()),
      save: (LatLng p) async {},
    );
    final done = Completer<void>();
    final sub = mover
        .follow(route.points, speedKmh: _botSpeedKmh, timeWarp: warp)
        .listen(
          (fix) {
            broadcaster.onFix(fix, timeWarp: warp());
            if (fix.done && !done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
        );
    // Wake up to notice a cancel without waiting for the trip to end.
    final poll = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (cancelled() && !done.isCompleted) done.complete();
    });
    await done.future;
    poll.cancel();
    unawaited(sub.cancel());
    unawaited(rt.leave(locChannel(request.id)));
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(activeRequestProvider, (_, _) => _consider())
      ..listen(autopilotProvider, (_, _) => _consider())
      ..listen(simProfileProvider, (_, _) => _consider());
    return const SizedBox.shrink();
  }
}
