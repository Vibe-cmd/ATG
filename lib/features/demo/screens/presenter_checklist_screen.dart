import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/crash.dart';
import '../../../core/services/backend_service.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../providers/director_providers.dart';

/// One line of the checklist.
class _Item {
  const _Item(this.id, this.title, this.hint, {this.auto, this.done = false});

  final String id;
  final String title;
  final String hint;

  /// Some items check themselves; the rest are ticked by hand.
  final bool? auto;
  final bool done;

  bool get isAuto => auto != null;
  bool get ok => isAuto ? auto! : done;
}

/// `/demo/checklist`: what to check before going on stage. Items with a lock
/// icon check themselves from the app's state; the others are ticked by hand
/// and forgotten when the app restarts.
class PresenterChecklistScreen extends ConsumerStatefulWidget {
  const PresenterChecklistScreen({super.key});

  @override
  ConsumerState<PresenterChecklistScreen> createState() =>
      _PresenterChecklistScreenState();
}

class _PresenterChecklistScreenState
    extends ConsumerState<PresenterChecklistScreen> {
  bool? _connected;
  bool _pinging = false;

  Future<void> _ping() async {
    setState(() => _pinging = true);
    final Result<PingResult> r = await ref.read(backendServiceProvider).ping();
    if (!mounted) return;
    setState(() {
      _pinging = false;
      _connected = r.failureOrNull == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ticks = ref.watch(checklistTicksProvider);
    final profile = ref.watch(profileProvider).value;
    final demo = ref.watch(simProfileProvider) == SimProfile.demo;
    final crash = ref.watch(crashSettingsProvider).value;
    final signedIn = ref.watch(sessionUserIdProvider).value != null;

    final items = <_Item>[
      _Item(
        'profile',
        'Demo profile is on',
        'Calls show a fake sheet and never dial a real number.',
        auto: demo,
      ),
      _Item(
        'signed-in',
        'Signed in as a demo account',
        signedIn
            ? (profile?.email ?? 'Signed in')
            : 'Use Demo accounts in the Demo menu.',
        auto: signedIn,
      ),
      _Item(
        'verified',
        'Phone number verified',
        'demo_accounts.sql verifies the demo accounts.',
        auto: profile?.phoneVerified ?? false,
      ),
      _Item(
        'baner',
        'Position is Baner',
        'Scene 1 starts there. Prepare a scene to set it.',
        auto: ref.watch(onBanerProvider),
      ),
      _Item(
        'contact',
        'Trusted contact is set',
        'The crash scene texts them (a fictional number).',
        auto: (profile?.emergencyContactPhone ?? '').isNotEmpty,
      ),
      _Item(
        'crash',
        'Crash detection on, Demo preset',
        'Prepare scene 3 does this.',
        auto: (crash?.enabled ?? false) && crash?.preset == CrashPreset.demo,
      ),
      _Item(
        'internet',
        'Internet reaches the project',
        _connected == null
            ? 'Tap Check connection below.'
            : (_connected! ? 'Connected.' : 'No answer: check Wi-Fi.'),
        auto: _connected ?? false,
      ),
      _Item(
        'bots',
        'Demo mechanics are set up',
        'Demo menu, Data, Set up demo mechanics (once per session).',
        done: ticks.contains('bots'),
      ),
      _Item(
        'reset',
        'Data reset just now',
        'Preparing a scene resets it. Do it right before you start.',
        done: ticks.contains('reset'),
      ),
      _Item(
        'brightness',
        'Screen brightness up, timeout 10 minutes',
        'Phone settings.',
        done: ticks.contains('brightness'),
      ),
      _Item(
        'dnd',
        'Do Not Disturb on, battery saver off',
        'No real notifications over the demo.',
        done: ticks.contains('dnd'),
      ),
      _Item(
        'second',
        'Second phone signed in as Demo Mechanic (two-device mode only)',
        'Skip this for bot mode on one phone.',
        done: ticks.contains('second'),
      ),
    ];
    final done = items.where((i) => i.ok).length;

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
                  const Spacer(),
                  StatusChip(
                    label: '$done of ${items.length}',
                    color: done == items.length ? AtgColors.ok : AtgColors.warn,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Presenter checklist', style: AtgText.headline(30)),
              const SizedBox(height: 6),
              Text(
                'Before you start. Items with a lock check themselves.',
                style: AtgText.caption(size: 14),
              ),
              const SizedBox(height: 16),
              for (final item in items) ...[
                GlassCard(
                  key: ValueKey('check-${item.id}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  onTap: item.isAuto
                      ? null
                      : () => ref
                            .read(checklistTicksProvider.notifier)
                            .toggle(item.id),
                  semanticLabel:
                      '${item.title}. ${item.ok ? 'Done' : 'Not done'}. '
                      '${item.isAuto ? 'Checks itself.' : 'Tap to tick.'}',
                  child: Row(
                    children: [
                      Icon(
                        item.ok
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: item.ok ? AtgColors.ok : AtgColors.mute,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title, style: AtgText.title(size: 15)),
                            Text(item.hint, style: AtgText.caption(size: 12)),
                          ],
                        ),
                      ),
                      if (item.isAuto)
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: AtgColors.mute,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GlassPill(
                    label: _pinging ? 'Checking…' : 'Check connection',
                    icon: Icons.cloud_done_rounded,
                    onTap: _pinging ? null : _ping,
                  ),
                  GlassPill(
                    label: 'Clear my ticks',
                    icon: Icons.clear_all_rounded,
                    onTap: ref.read(checklistTicksProvider.notifier).clear,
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
