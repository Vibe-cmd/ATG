import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/demo.dart';
import '../../../core/models/sms_message.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/services/demo_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/scenes.dart';
import '../providers/director_providers.dart';

/// One line under a control: green when it worked, red when it did not.
class DirectorMessage extends StatelessWidget {
  const DirectorMessage(this.text, {super.key, required this.ok});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: AtgText.body(size: 13, color: ok ? AtgColors.ok : AtgColors.red),
      ),
    ),
  );
}

/// The five scenes: tap Prepare, and the data is reset and the app is set up.
class DirectorScenes extends ConsumerStatefulWidget {
  const DirectorScenes({super.key});

  @override
  ConsumerState<DirectorScenes> createState() => _DirectorScenesState();
}

class _DirectorScenesState extends ConsumerState<DirectorScenes> {
  SceneKey? _open;
  SceneKey? _busy;
  String? _text;
  bool _ok = true;

  Future<void> _prepare(DemoScene scene) async {
    setState(() {
      _busy = scene.key;
      _text = null;
    });
    final done = await ref.read(sceneRunnerProvider).prepare(scene);
    if (!mounted) return;
    ref.read(activeSceneProvider.notifier).set(scene.key);
    if (done.reset != null) {
      ref.read(checklistTicksProvider.notifier).add('reset');
    }
    final secs = (done.took.inMilliseconds / 1000).toStringAsFixed(1);
    setState(() {
      _busy = null;
      _ok = done.warning == null;
      _text = done.reset == null
          ? 'Scene ${scene.number} is set up, but ${done.warning}'
          : 'Scene ${scene.number} is ready. The reset removed '
                '${done.reset!.total} items in $secs s.'
                '${done.warning == null ? '' : ' ${done.warning}'}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeSceneProvider);
    final signedIn = ref.watch(sessionUserIdProvider).value != null;
    return Column(
      children: [
        for (final scene in demoScenes) ...[
          GlassCard(
            key: ValueKey('scene-${scene.number}'),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(AtgRadii.tile),
                  onTap: () => setState(
                    () => _open = _open == scene.key ? null : scene.key,
                  ),
                  child: Semantics(
                    button: true,
                    label:
                        'Scene ${scene.number}: ${scene.title}. '
                        '${_open == scene.key ? 'Hide' : 'Show'} the steps.',
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          StatusChip(
                            label: '${scene.number}',
                            color: active == scene.key
                                ? AtgColors.ok
                                : AtgColors.azure,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  scene.title,
                                  style: AtgText.title(size: 16),
                                ),
                                Text(
                                  scene.pitch,
                                  style: AtgText.caption(size: 12.5),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            _open == scene.key
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            color: AtgColors.mute,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_open == scene.key) ...[
                  const SizedBox(height: 12),
                  Text('SAY', style: AtgText.label()),
                  const SizedBox(height: 4),
                  Text(scene.narration, style: AtgText.body(size: 13.5)),
                  const SizedBox(height: 12),
                  Text('TAP', style: AtgText.label()),
                  const SizedBox(height: 4),
                  for (var i = 0; i < scene.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${i + 1}. ${scene.steps[i]}',
                        style: AtgText.body(size: 13.5),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    'Sign in as: ${scene.account.label} · ${scene.area} · '
                    'time x${scene.timeWarp.round()}'
                    '${scene.holdBack ? ' · nobody accepts' : ''}'
                    '${scene.autopilot ? '' : ' · no bot'}',
                    style: AtgText.caption(size: 12),
                  ),
                ],
                const SizedBox(height: 12),
                GlassPill(
                  label: _busy == scene.key
                      ? 'Resetting…'
                      : 'Prepare scene ${scene.number}',
                  icon: Icons.play_circle_rounded,
                  onTap: _busy != null || !signedIn
                      ? null
                      : () => _prepare(scene),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (!signedIn)
          Text(
            'Sign in as an admin account to prepare a scene (it resets the '
            'demo data first).',
            style: AtgText.caption(size: 12.5),
          ),
        if (_text != null) DirectorMessage(_text!, ok: _ok),
      ],
    );
  }
}

/// The bot: who plays the mechanic, and how fast.
class DirectorBots extends ConsumerWidget {
  const DirectorBots({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auto = ref.watch(autopilotProvider);
    final speed = ref.watch(botSpeedProvider);
    final status = ref.watch(botStatusProvider);
    final demo = ref.watch(simProfileProvider) == SimProfile.demo;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bot mode', style: AtgText.title(size: 16)),
                    Text(
                      'A simulated mechanic plays the mechanic side of your '
                      'requests, start to finish. Needs the Demo profile.',
                      style: AtgText.caption(size: 12),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Bot mode',
                child: Switch(
                  key: const ValueKey('autopilot'),
                  value: auto && demo,
                  onChanged: demo
                      ? ref.read(autopilotProvider.notifier).set
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Bot speed', style: AtgText.title(size: 15)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in BotSpeed.values)
                QuickReplyChip(
                  key: ValueKey('speed-${s.name}'),
                  label: s.label,
                  selected: speed == s,
                  onTap: () => ref.read(botSpeedProvider.notifier).set(s),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.smart_toy_rounded, color: AtgColors.azure),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    status.text,
                    key: const ValueKey('bot-status'),
                    style: AtgText.body(size: 13.5),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Things the presenter triggers on purpose: an impact, nobody accepting, a text.
class DirectorTriggers extends ConsumerStatefulWidget {
  const DirectorTriggers({super.key});

  @override
  ConsumerState<DirectorTriggers> createState() => _DirectorTriggersState();
}

class _DirectorTriggersState extends ConsumerState<DirectorTriggers> {
  String? _text;
  bool _ok = true;

  Future<void> _fakeSms() async {
    final uid = ref.read(sessionUserIdProvider).value;
    if (uid == null) return;
    try {
      await ref
          .read(smsServiceProvider)
          .send(
            toUserId: uid,
            toPhone: ref.read(profileProvider).value?.phone,
            body:
                'ATG: Your mechanic Rahul is 4 minutes away. Share code 4821 '
                'when he arrives.',
            kind: SmsKind.info,
          );
      if (!mounted) return;
      setState(() {
        _ok = true;
        _text = 'A text arrived in the SMS inbox.';
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _ok = false;
        _text = 'The text could not be added.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final drive = ref.watch(driveModeProvider);
    final hold = ref.watch(holdBackProvider);
    final crash = ref.watch(crashSettingsProvider).value;
    final armed = drive && (crash?.enabled ?? false);
    final signedIn = ref.watch(sessionUserIdProvider).value != null;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Force no-accept', style: AtgText.title(size: 16)),
                    Text(
                      'The bot never takes the next request.',
                      style: AtgText.caption(size: 12),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Force no-accept',
                child: Switch(
                  key: const ValueKey('hold-back'),
                  value: hold,
                  onChanged: ref.read(holdBackProvider.notifier).set,
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Text('Crash', style: AtgText.title(size: 16)),
          const SizedBox(height: 4),
          Text(
            armed
                ? 'Drive mode is on. Hold still after the impact.'
                : 'Drive mode and crash detection must be on first '
                      '(Home, or Prepare scene 3).',
            style: AtgText.caption(size: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GlassPill(
                label: 'Simulate impact',
                icon: Icons.car_crash_rounded,
                onTap: () => ref.read(simImpactSensorProvider).impact(),
              ),
              GlassPill(
                label: 'Firm shake',
                icon: Icons.vibration_rounded,
                onTap: () => ref.read(simImpactSensorProvider).shake(),
              ),
              GlassPill(
                label: drive ? 'Drive mode: on' : 'Drive mode: off',
                icon: Icons.speed_rounded,
                onTap: () => ref.read(driveModeProvider.notifier).set(!drive),
              ),
            ],
          ),
          const Divider(height: 24),
          Text('Messages', style: AtgText.title(size: 16)),
          const SizedBox(height: 10),
          GlassPill(
            label: 'Fake SMS',
            icon: Icons.sms_rounded,
            onTap: signedIn ? _fakeSms : null,
          ),
          if (_text != null) DirectorMessage(_text!, ok: _ok),
        ],
      ),
    );
  }
}

/// Reset, set-up and the demo accounts.
class DirectorData extends ConsumerStatefulWidget {
  const DirectorData({super.key});

  @override
  ConsumerState<DirectorData> createState() => _DirectorDataState();
}

class _DirectorDataState extends ConsumerState<DirectorData> {
  bool _busy = false;
  String? _text;
  bool _ok = true;

  Future<void> _reset() async {
    setState(() {
      _busy = true;
      _text = null;
    });
    final t0 = DateTime.now();
    final result = await ref.read(demoRepositoryProvider).reset();
    if (result.failureOrNull == null) forgetResetData(ref.invalidate, ref.read);
    final secs = (DateTime.now().difference(t0).inMilliseconds / 1000)
        .toStringAsFixed(1);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _ok = result.failureOrNull == null;
      _text = result.when(
        ok: (r) =>
            'Reset in $secs s: ${r.requests} requests, ${r.emergencyEvents} '
            'emergency events, ${r.crashEvents} crash events and ${r.sms} '
            'texts removed.',
        err: (f) => f.message,
      );
    });
  }

  Future<void> _seed() async {
    setState(() {
      _busy = true;
      _text = null;
    });
    final result = await ref.read(demoRepositoryProvider).seed();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _ok = result.failureOrNull == null;
      _text = result.when(
        ok: (s) =>
            '${s.bots} demo mechanics are online. ${s.accounts} demo accounts '
            'are registered.',
        err: (f) => f.message,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(sessionUserIdProvider).value != null;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Both need an admin account. Reset clears the demo accounts’ '
            'requests, texts and crash events, restores the mechanics’ '
            'ratings and the fuel rates, and takes a second or two.',
            style: AtgText.caption(size: 12.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GlassPill(
                label: _busy ? 'Working…' : 'Reset demo data',
                icon: Icons.restart_alt_rounded,
                onTap: _busy || !signedIn ? null : _reset,
              ),
              GlassPill(
                label: 'Set up demo mechanics',
                icon: Icons.build_circle_rounded,
                onTap: _busy || !signedIn ? null : _seed,
              ),
            ],
          ),
          if (_text != null) DirectorMessage(_text!, ok: _ok),
        ],
      ),
    );
  }
}

/// Sign in as a demo account (and create it the first time).
class DirectorAccounts extends ConsumerStatefulWidget {
  const DirectorAccounts({super.key});

  @override
  ConsumerState<DirectorAccounts> createState() => _DirectorAccountsState();
}

class _DirectorAccountsState extends ConsumerState<DirectorAccounts> {
  DemoAccount? _busy;
  String? _text;
  bool _ok = true;

  Future<void> _signIn(DemoAccount account) async {
    setState(() {
      _busy = account;
      _text = null;
    });
    // Signing in replaces the current session, so no sign-out first.
    final done = await ref.read(demoAccountServiceProvider).signInAs(account);
    if (!mounted) return;
    setState(() {
      _busy = null;
      _ok = done.isOk;
      _text = done.isOk
          ? (done.created
                ? '${account.label} was created and signed in. Run '
                      'supabase/seed/demo_accounts.sql once so it is verified '
                      'and registered.'
                : 'Signed in as ${account.label}.')
          : done.message;
    });
    if (done.isOk && mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Fictional accounts for the demo. They share one password from '
            'env/dev.json. Signing in switches this phone to that account.',
            style: AtgText.caption(size: 12.5),
          ),
          const SizedBox(height: 10),
          for (final a in DemoAccount.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.label, style: AtgText.title(size: 15)),
                        Text(
                          '${a.handle}@${config.demoEmailDomain} · ${a.hint}',
                          style: AtgText.caption(size: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassPill(
                    label: _busy == a ? 'Signing in…' : 'Sign in',
                    icon: Icons.login_rounded,
                    onTap: _busy != null ? null : () => _signIn(a),
                  ),
                ],
              ),
            ),
          if (_text != null) DirectorMessage(_text!, ok: _ok),
        ],
      ),
    );
  }
}
