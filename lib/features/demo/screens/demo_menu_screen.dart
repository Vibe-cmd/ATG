import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/pune_areas.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/backend_service.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/glass_scope.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../widgets/director_sections.dart';

/// The Demo Director (`/demo`, long-press the logo): five scenes, the bot, the
/// triggers (impact, nobody accepts, a text), the data reset, the demo accounts
/// and the environment (profile, position, time warp, escalation timer).
class DemoMenuScreen extends ConsumerStatefulWidget {
  const DemoMenuScreen({super.key});

  @override
  ConsumerState<DemoMenuScreen> createState() => _DemoMenuScreenState();
}

class _DemoMenuScreenState extends ConsumerState<DemoMenuScreen> {
  bool _pinging = false;
  bool _botBusy = false;
  String? _botText;
  bool _botOk = false;
  String? _pingText;
  bool _pingOk = false;

  Future<void> _ping() async {
    setState(() {
      _pinging = true;
      _pingText = null;
    });
    final Result<PingResult> result = await ref
        .read(backendServiceProvider)
        .ping();
    if (!mounted) return;
    setState(() {
      _pinging = false;
      _pingOk = result.failureOrNull == null;
      _pingText = result.when(
        ok: (p) =>
            'Connected. ping() answered in ${p.latency.inMilliseconds} ms.',
        err: (f) => f.message,
      );
    });
  }

  /// A simulated mechanic accepts the open request (`demo_bot_act`).
  Future<void> _botAccepts() async {
    final open = ref.read(activeRequestProvider).value;
    if (open == null || !open.isSearching) {
      setState(() {
        _botOk = false;
        _botText = 'No request is searching. Send an SOS from Home first.';
      });
      return;
    }
    setState(() {
      _botBusy = true;
      _botText = null;
    });
    final result = await ref.read(requestRepositoryProvider).botAccept(open.id);
    if (!mounted) return;
    setState(() {
      _botBusy = false;
      _botOk = result.failureOrNull == null;
      _botText = result.when(
        ok: (_) => 'A demo mechanic accepted your request.',
        err: (f) => f.message,
      );
    });
  }

  Future<void> _setProfile(SimProfile next) async {
    if (next == SimProfile.live) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Switch to the Live profile?'),
          content: const Text(
            'In Live, the Call and Emergency buttons open the real phone '
            'dialer and can ring real numbers. Only do this on purpose, '
            'never during a demo.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Stay in Demo'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Switch to Live'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    ref.read(simProfileProvider.notifier).set(next);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(simProfileProvider);
    final reduce = ref.watch(reduceEffectsProvider);
    final demo = profile == SimProfile.demo;
    final sim = ref.watch(simLocationServiceProvider);
    final signedIn = ref.watch(sessionUserIdProvider).value != null;

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                children: [
                  GlassPill(
                    label: 'Back',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go(signedIn ? '/' : AppRoutes.welcome),
                  ),
                  const Spacer(),
                  StatusChip(
                    label: '${profile.label} profile',
                    color: AtgColors.violet,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Demo Director', style: AtgText.headline(32)),
              const SizedBox(height: 6),
              Text(
                'Presenter controls: scenes, the demo mechanic, triggers and '
                'reset.',
                style: AtgText.caption(size: 14),
              ),
              const SizedBox(height: 12),
              GlassPill(
                label: 'Presenter checklist',
                icon: Icons.checklist_rounded,
                onTap: () => context.push(AppRoutes.demoChecklist),
              ),
              const _Section('Scenes'),
              const DirectorScenes(),
              const _Section('Bot'),
              const DirectorBots(),
              const _Section('Triggers'),
              const DirectorTriggers(),
              const _Section('Data'),
              const DirectorData(),
              const _Section('Demo accounts'),
              const DirectorAccounts(),
              const _Section('Simulation profile'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<SimProfile>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: SimProfile.demo,
                          label: Text('Demo'),
                        ),
                        ButtonSegment(
                          value: SimProfile.live,
                          label: Text('Live'),
                        ),
                      ],
                      selected: {profile},
                      onSelectionChanged: (s) => _setProfile(s.first),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      demo
                          ? 'Demo: simulated location, SMS and payment. Calls show '
                                'a fake call sheet and never dial a real number.'
                          : 'Live: real services where they exist. Calls open the real dialer.',
                      style: AtgText.caption(size: 12.5),
                    ),
                  ],
                ),
              ),
              const _Section('Simulated position'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (demo)
                      _PositionReadout(service: sim)
                    else
                      Text(
                        'Switch to the Demo profile to move the simulated position.',
                        style: AtgText.caption(size: 12.5),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final area in puneAreas)
                          QuickReplyChip(
                            label: area.name,
                            onTap: demo
                                ? () => sim.setPosition(area.point)
                                : null,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    GlassPill(
                      label: 'Pick on the map',
                      icon: Icons.map_rounded,
                      onTap: () => context.push(AppRoutes.mapSpike),
                    ),
                  ],
                ),
              ),
              const _Section('Effects'),
              GlassCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reduce effects',
                            style: AtgText.title(size: 16),
                          ),
                          Text(
                            'Opaque fill instead of backdrop blur.',
                            style: AtgText.caption(size: 12),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: reduce,
                      onChanged: ref.read(reduceEffectsProvider.notifier).set,
                    ),
                  ],
                ),
              ),
              const _Section('Time warp'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Speeds up the simulated mechanic’s drive so a long trip '
                      'fits a short demo. The ETA stays honest: it falls '
                      'faster too.',
                      style: AtgText.caption(size: 12.5),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final w in const [1.0, 5.0, 10.0])
                          QuickReplyChip(
                            key: ValueKey('warp-${w.round()}'),
                            label: 'x${w.round()}',
                            selected: ref.watch(timeWarpProvider) == w,
                            onTap: () =>
                                ref.read(timeWarpProvider.notifier).set(w),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const _Section('Requests'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Widen the search after',
                      style: AtgText.title(size: 16),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final seconds in const [90, 20, 10])
                          QuickReplyChip(
                            label: '$seconds s',
                            selected:
                                ref.watch(escalationIntervalProvider) ==
                                Duration(seconds: seconds),
                            onTap: () => ref
                                .read(escalationIntervalProvider.notifier)
                                .set(Duration(seconds: seconds)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GlassPill(
                      label: _botBusy ? 'Accepting…' : 'Bot accepts',
                      icon: Icons.smart_toy_rounded,
                      onTap: _botBusy || !signedIn ? null : _botAccepts,
                    ),
                    if (_botText != null) ...[
                      const SizedBox(height: 10),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _botText!,
                          style: AtgText.body(
                            size: 13,
                            color: _botOk ? AtgColors.ok : AtgColors.red,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const _Section('Checks'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        GlassPill(
                          label: _pinging ? 'Pinging…' : 'Check connection',
                          icon: Icons.cloud_done_rounded,
                          onTap: _pinging ? null : _ping,
                        ),
                        GlassPill(
                          label: 'Test call to 112',
                          icon: Icons.call_rounded,
                          onTap: () => ref
                              .read(dialerServiceProvider)
                              .dial('112', label: 'Emergency 112'),
                        ),
                      ],
                    ),
                    if (_pingText != null) ...[
                      const SizedBox(height: 10),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _pingText!,
                          style: AtgText.body(
                            size: 13,
                            color: _pingOk ? AtgColors.ok : AtgColors.red,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const _Section('Developer'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GlassPill(
                    label: 'Component gallery',
                    icon: Icons.widgets_rounded,
                    onTap: () => context.push(AppRoutes.gallery),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PositionReadout extends StatelessWidget {
  const _PositionReadout({required this.service});

  final SimLocationService service;

  @override
  Widget build(BuildContext context) {
    // StreamBuilder keeps the readout current when a chip or the map moves it.
    return StreamBuilder<LatLng>(
      stream: service.changes,
      initialData: service.current,
      builder: (context, snapshot) {
        final point = snapshot.data ?? service.current;
        final area = nearestPuneArea(point);
        return Text(
          '${area.name} · ${point.latitude.toStringAsFixed(4)}, '
          '${point.longitude.toStringAsFixed(4)}',
          style: AtgText.title(size: 16),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(title.toUpperCase(), style: AtgText.label()),
  );
}
