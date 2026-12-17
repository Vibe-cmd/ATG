import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/theme/atg_theme.dart';
import 'core/theme/glass_scope.dart';
import 'core/theme/tokens.dart';
import 'core/widgets/glass/glass.dart';
import 'features/crash/widgets/crash_host.dart';
import 'features/demo/widgets/bot_host.dart';
import 'features/demo/widgets/demo_call_host.dart';
import 'features/inbox/widgets/sms_toast_host.dart';

class AtgApp extends ConsumerWidget {
  const AtgApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final reduce = ref.watch(reduceEffectsProvider);
    return MaterialApp.router(
      title: 'ATG',
      debugShowCheckedModeBanner: false,
      theme: buildAtgTheme(),
      routerConfig: router,
      builder: (context, child) => GlassScope(
        reduceEffects: reduce,
        child: Stack(
          children: [
            ?child,
            const SmsToastHost(),
            const DemoCallHost(),
            const CrashHost(),
            const BotHost(),
          ],
        ),
      ),
    );
  }
}

/// Shown instead of the app when `env/dev.json` was not passed to the build.
class ConfigMissingApp extends StatelessWidget {
  const ConfigMissingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAtgTheme(),
      home: Scaffold(
        body: OrbBackground(
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: GlassCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.settings_suggest_rounded,
                        color: AtgColors.azure,
                        size: 34,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Supabase is not configured',
                        style: AtgText.title(size: 22),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Copy env/dev.example.json to env/dev.json, fill in your '
                        'project URL and anon key, then run:',
                        style: AtgText.body(),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(AtgRadii.tile),
                        ),
                        child: const SelectableText(
                          'flutter run --dart-define-from-file=env/dev.json',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
