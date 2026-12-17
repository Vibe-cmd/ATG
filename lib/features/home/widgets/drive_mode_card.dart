import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

/// The Drive mode toggle on Home, a small tile that sits beside the vehicle
/// chip. Crash detection listens only while it is on (and only with the app
/// open). Tapping it while crash detection is off opens the settings, where
/// detection can be switched on.
class DriveModeCard extends ConsumerWidget {
  const DriveModeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drive = ref.watch(driveModeProvider);
    final enabled = ref.watch(crashSettingsProvider).value?.enabled ?? false;
    final on = drive && enabled;

    final state = !enabled ? 'Set up' : (on ? 'On' : 'Off');
    final hint = !enabled
        ? 'Crash detection is off. Opens its settings.'
        : on
        ? 'On: watching for a crash. Tap to turn off.'
        : 'Off. Tap to watch for a crash.';

    return GlassCard(
      key: const ValueKey('drive-mode'),
      radius: AtgRadii.cardSm,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: () {
        if (!enabled) {
          context.push(AppRoutes.crashSettings);
        } else {
          ref.read(driveModeProvider.notifier).set(!drive);
        }
      },
      semanticLabel: 'Drive mode. $hint',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.speed_rounded,
            size: 22,
            color: on ? AtgColors.ok : AtgColors.mute,
          ),
          const SizedBox(height: 2),
          Text('Drive', style: AtgText.title(size: 13)),
          Text(
            state,
            style: AtgText.caption(size: 11.5).copyWith(
              color: on ? AtgColors.ok : AtgColors.mute,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
