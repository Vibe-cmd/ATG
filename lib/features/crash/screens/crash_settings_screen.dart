import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/crash.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/crash_detector.dart';
import '../providers/crash_controller.dart';
import '../widgets/gforce_chart.dart';

/// `/settings/crash`: turn crash detection on, pick a preset or tune the
/// numbers, watch the live accelerometer, and try it in test mode, which sends
/// nothing.
class CrashSettingsScreen extends ConsumerStatefulWidget {
  const CrashSettingsScreen({super.key});

  @override
  ConsumerState<CrashSettingsScreen> createState() =>
      _CrashSettingsScreenState();
}

class _CrashSettingsScreenState extends ConsumerState<CrashSettingsScreen> {
  CrashSettings? _draft;
  bool _saving = false;
  String? _message;
  bool _messageIsError = false;

  // Held so dispose does not need `ref`.
  late final CrashMonitor _monitor;
  late final CrashTestMode _testMode;

  @override
  void initState() {
    super.initState();
    _monitor = ref.read(crashMonitorProvider.notifier);
    _testMode = ref.read(crashTestModeProvider.notifier);
    // Read the sensor for the graph while this screen is open.
    Future.microtask(() => _monitor.set(true));
  }

  @override
  void dispose() {
    // Riverpod forbids changing a provider while the tree is being torn
    // down, so the change is deferred.
    Future.microtask(() {
      _monitor.set(false);
      _testMode.set(false);
    });
    super.dispose();
  }

  CrashSettings _current(CrashSettings saved) => _draft ?? saved;

  void _edit(CrashSettings saved, CrashSettings Function(CrashSettings) f) {
    var next = f(_current(saved));
    // Moving a number away from its preset makes it "Custom".
    if (next.preset != CrashPreset.custom && !next.matchesPreset(next.preset)) {
      next = next.copyWith(preset: CrashPreset.custom);
    }
    setState(() {
      _draft = next;
      _message = null;
    });
  }

  Future<void> _save(CrashSettings saved) async {
    final draft = _current(saved);
    setState(() {
      _saving = true;
      _message = null;
    });
    final error = await ref.read(crashSettingsProvider.notifier).save(draft);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _messageIsError = error != null;
      _message = error ?? 'Saved. Crash detection now uses these numbers.';
      if (error == null) _draft = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(crashSettingsProvider);
    final saved = async.value ?? CrashSettings.defaults;
    final s = _current(saved);
    final dirty = _draft != null && _draft != saved;
    final crash = ref.watch(crashControllerProvider);
    final test = ref.watch(crashTestModeProvider);
    final drive = ref.watch(driveModeProvider);
    final demo = ref.watch(simProfileProvider) == SimProfile.demo;
    final profile = ref.watch(profileProvider).value;
    final contactPhone = profile?.emergencyContactPhone ?? '';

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
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Crash detection', style: AtgText.headline(30)),
              const SizedBox(height: 6),
              Text(
                'If a hard impact is followed by stillness, ATG counts down '
                'and then sends an SOS. It works only while the app is open '
                'and Drive mode is on.',
                style: AtgText.caption(size: 14),
              ),
              if (async.hasError) ...[
                const SizedBox(height: 12),
                GlassCard(
                  child: Text(
                    'We could not load your saved settings. You can still '
                    'change and save them.',
                    style: AtgText.body(size: 13, color: AtgColors.red),
                  ),
                ),
              ],
              const _Section('Switches'),
              GlassCard(
                child: Column(
                  children: [
                    _SwitchRow(
                      title: 'Crash detection',
                      subtitle: s.enabled
                          ? 'On. It acts only in Drive mode.'
                          : 'Off',
                      value: s.enabled,
                      onChanged: (v) =>
                          _edit(saved, (c) => c.copyWith(enabled: v)),
                    ),
                    const Divider(height: 20),
                    _SwitchRow(
                      title: 'Drive mode',
                      subtitle: drive
                          ? 'On: watching for impacts'
                          : 'Off: not watching',
                      value: drive,
                      onChanged: ref.read(driveModeProvider.notifier).set,
                    ),
                  ],
                ),
              ),
              const _Section('Sensitivity'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in CrashPreset.values)
                          QuickReplyChip(
                            key: ValueKey('preset-${p.name}'),
                            label: p.label,
                            selected: s.preset == p,
                            onTap: () => _edit(saved, (c) => c.withPreset(p)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(s.preset.hint, style: AtgText.caption(size: 12.5)),
                  ],
                ),
              ),
              const _Section('Numbers'),
              GlassCard(
                child: Column(
                  children: [
                    _SliderRow(
                      sliderKey: const ValueKey('threshold'),
                      title: 'Impact threshold',
                      value: s.thresholdG,
                      min: CrashLimits.thresholdMin,
                      max: CrashLimits.thresholdMax,
                      divisions: 17,
                      format: (v) => '${v.toStringAsFixed(1)} g',
                      onChanged: (v) =>
                          _edit(saved, (c) => c.copyWith(thresholdG: v)),
                    ),
                    _SliderRow(
                      sliderKey: const ValueKey('stillness'),
                      title: 'Stillness needed',
                      value: s.stillnessSeconds.toDouble(),
                      min: CrashLimits.stillnessMin.toDouble(),
                      max: CrashLimits.stillnessMax.toDouble(),
                      divisions:
                          CrashLimits.stillnessMax - CrashLimits.stillnessMin,
                      format: (v) => '${v.round()} s',
                      onChanged: (v) => _edit(
                        saved,
                        (c) => c.copyWith(stillnessSeconds: v.round()),
                      ),
                    ),
                    _SliderRow(
                      sliderKey: const ValueKey('countdown'),
                      title: 'Countdown to cancel',
                      value: s.countdownSeconds.toDouble(),
                      min: CrashLimits.countdownMin.toDouble(),
                      max: CrashLimits.countdownMax.toDouble(),
                      divisions:
                          CrashLimits.countdownMax - CrashLimits.countdownMin,
                      format: (v) => '${v.round()} s',
                      onChanged: (v) => _edit(
                        saved,
                        (c) => c.copyWith(countdownSeconds: v.round()),
                      ),
                    ),
                    const Divider(height: 20),
                    _SwitchRow(
                      title: 'Only when driving',
                      subtitle: s.requireDriving
                          ? 'Ignores impacts below the minimum speed'
                          : 'Reacts at any speed',
                      value: s.requireDriving,
                      onChanged: (v) =>
                          _edit(saved, (c) => c.copyWith(requireDriving: v)),
                    ),
                    if (s.requireDriving)
                      _SliderRow(
                        sliderKey: const ValueKey('min-speed'),
                        title: 'Minimum speed',
                        value: s.minSpeedKmh.toDouble(),
                        min: CrashLimits.minSpeedMin.toDouble(),
                        max: CrashLimits.minSpeedMax.toDouble(),
                        divisions: 24,
                        format: (v) => '${v.round()} km/h',
                        onChanged: (v) => _edit(
                          saved,
                          (c) => c.copyWith(minSpeedKmh: v.round()),
                        ),
                      ),
                  ],
                ),
              ),
              const _Section('When it triggers'),
              GlassCard(
                child: Column(
                  children: [
                    _SwitchRow(
                      title: 'Alert my trusted contact',
                      subtitle: contactPhone.isEmpty
                          ? 'No contact yet. Add one in your profile.'
                          : 'SMS with a location link to $contactPhone. '
                                'Also sent when you send an SOS yourself.',
                      value: s.alertContact,
                      onChanged: (v) =>
                          _edit(saved, (c) => c.copyWith(alertContact: v)),
                    ),
                    const Divider(height: 20),
                    _SwitchRow(
                      title: 'Open an SOS automatically',
                      subtitle: 'Sends an accident request to nearby mechanics',
                      value: s.autoOpenSos,
                      onChanged: (v) =>
                          _edit(saved, (c) => c.copyWith(autoOpenSos: v)),
                    ),
                  ],
                ),
              ),
              if (s.problems.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  s.problems.first,
                  style: AtgText.body(size: 13, color: AtgColors.red),
                ),
              ],
              const SizedBox(height: 16),
              PrimaryCta(
                label: dirty ? 'Save settings' : 'Saved',
                icon: dirty ? Icons.save_rounded : Icons.check_rounded,
                loading: _saving,
                onPressed: dirty && s.problems.isEmpty
                    ? () => _save(saved)
                    : null,
              ),
              if (_message != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _message!,
                    style: AtgText.body(
                      size: 13,
                      color: _messageIsError ? AtgColors.red : AtgColors.ok,
                    ),
                  ),
                ),
              ],
              const _Section('Live accelerometer'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GForceChart(thresholdG: saved.thresholdG),
                    const SizedBox(height: 8),
                    Text(
                      crash.sensorError
                          ? 'This phone has no usable accelerometer.'
                          : 'Resting reads about 1 g. The red line is the '
                                'saved impact threshold '
                                '(${saved.thresholdG.toStringAsFixed(1)} g).',
                      style: AtgText.caption(size: 12.5),
                    ),
                    const Divider(height: 22),
                    _SwitchRow(
                      title: 'Test mode',
                      subtitle:
                          'Runs the real detector on the saved numbers and '
                          'sends nothing. The driving gate is skipped.',
                      value: test,
                      onChanged: ref.read(crashTestModeProvider.notifier).set,
                    ),
                    if (test) ...[
                      const SizedBox(height: 10),
                      _TestStatus(state: crash),
                    ],
                    if (demo) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          GlassPill(
                            label: 'Simulate impact',
                            icon: Icons.car_crash_rounded,
                            onTap: () =>
                                ref.read(simImpactSensorProvider).impact(),
                          ),
                          GlassPill(
                            label: 'Simulate firm shake',
                            icon: Icons.vibration_rounded,
                            onTap: () =>
                                ref.read(simImpactSensorProvider).shake(),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const _Section('What this can and cannot do'),
              GlassCard(
                child: Text(
                  'This is a heuristic for a prototype, not a safety device. '
                  'It cannot know a crash happened: it sees a hard hit, then '
                  'a phone that lies still while moving like a car. It reads '
                  'the sensor only while ATG is open and Drive mode is on, '
                  'and it can miss a crash or react to a drop. The numbers '
                  'are tunable, not certified. In an emergency call 112.',
                  style: AtgText.caption(size: 13),
                ),
              ),
              const SizedBox(height: 12),
              GlassPill(
                label: 'Open the SMS inbox',
                icon: Icons.inbox_rounded,
                onTap: () => context.push(AppRoutes.inbox),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TestStatus extends StatelessWidget {
  const _TestStatus({required this.state});

  final CrashUiState state;

  @override
  Widget build(BuildContext context) {
    final text = switch (state.phase) {
      CrashPhase.idle =>
        state.ignored == IgnoreReason.noStillness
            ? 'Ignored: the phone kept moving after the hit, like a drop.'
            : 'Waiting. Shake the phone firmly, then hold it still.',
      CrashPhase.candidate =>
        'Impact seen (${state.peakG.toStringAsFixed(1)} g). Now hold still.',
      CrashPhase.confirming => 'Still. Keep holding…',
      CrashPhase.countdown =>
        'Countdown: ${state.secondsLeft} s. Nothing will be sent.',
      CrashPhase.sosSent => 'Test finished. Nothing was sent.',
      CrashPhase.cancelled => 'Cancelled.',
    };
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        key: const ValueKey('test-status'),
        style: AtgText.body(size: 13.5, color: AtgColors.azure),
      ),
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

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AtgText.title(size: 16)),
              const SizedBox(height: 2),
              Text(subtitle, style: AtgText.caption(size: 12.5)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          label: title,
          child: Switch(value: value, onChanged: onChanged),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.sliderKey,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.format,
    required this.onChanged,
  });

  final Key sliderKey;
  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double) format;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: AtgText.title(size: 15))),
            Text(
              format(value),
              style: AtgText.body(color: AtgColors.azure)
                  .copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        Slider(
          key: sliderKey,
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: format(value),
          semanticFormatterCallback: format,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
