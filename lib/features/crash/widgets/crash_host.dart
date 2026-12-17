import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../domain/crash_detector.dart';
import '../providers/crash_controller.dart';

/// Lives above the router for the whole app run. It keeps the crash controller
/// alive and opens the countdown screen the moment a crash is suspected, on
/// whatever screen the user is looking at. A run ends only when the user
/// dismisses it, so the countdown opens once per crash.
class CrashHost extends ConsumerWidget {
  const CrashHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(crashControllerProvider.select((s) => s.phase), (prev, next) {
      if (next == CrashPhase.countdown && prev != CrashPhase.countdown) {
        ref.read(routerProvider).push(AppRoutes.crashCountdown);
      }
    });
    return const SizedBox.shrink();
  }
}
