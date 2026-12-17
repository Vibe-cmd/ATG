import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/crash.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/crash_alert_service.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/crash_detector.dart';
import '../providers/crash_controller.dart';

/// `/crash/countdown`: opens when a crash is suspected. A large cancel button,
/// a buzz and a beep on every second, and then the result of what was sent.
class CrashCountdownScreen extends ConsumerWidget {
  const CrashCountdownScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final crash = ref.watch(crashControllerProvider);
    final controller = ref.read(crashControllerProvider.notifier);

    // A buzz and a beep each second while counting. The platform vibration
    // and system alert sound: no extra plugin.
    ref.listen(crashControllerProvider.select((s) => s.secondsLeft), (
      prev,
      next,
    ) {
      final s = ref.read(crashControllerProvider);
      if (s.counting && prev != next) {
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
      }
    });

    void leave() {
      controller.dismiss();
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.home);
      }
    }

    // When the run is dismissed from elsewhere (drive mode switched off), the
    // screen has nothing left to show.
    final gone = crash.phase == CrashPhase.idle && !crash.responding;
    final waiting =
        crash.counting ||
        crash.phase == CrashPhase.confirming ||
        crash.phase == CrashPhase.candidate;

    return PopScope(
      canPop: crash.finished || gone,
      child: Scaffold(
        body: OrbBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
              child: gone
                  ? Center(
                      child: GlassPill(
                        label: 'Back to Home',
                        icon: Icons.home_rounded,
                        onTap: leave,
                      ),
                    )
                  : waiting
                  ? _Counting(crash: crash, onCancel: controller.cancel)
                  : _Result(crash: crash, onDone: leave),
            ),
          ),
        ),
      ),
    );
  }
}

class _Counting extends StatelessWidget {
  const _Counting({required this.crash, required this.onCancel});

  final CrashUiState crash;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (crash.testRun)
          const Align(
            alignment: Alignment.centerLeft,
            child: StatusChip(
              label: 'Test run: nothing will be sent',
              color: AtgColors.violet,
            ),
          ),
        const Spacer(),
        Text(
          'Crash detected',
          textAlign: TextAlign.center,
          style: AtgText.headline(32),
        ),
        const SizedBox(height: 8),
        Text(
          crash.testRun
              ? 'This is a test.'
              : 'Sending an SOS and alerting your contact in',
          textAlign: TextAlign.center,
          style: AtgText.body(size: 16),
        ),
        const SizedBox(height: 18),
        Semantics(
          liveRegion: true,
          label: '${crash.secondsLeft} seconds left',
          child: ExcludeSemantics(
            child: Center(
              child: Container(
                width: 190,
                height: 190,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: AtgColors.sosGradient,
                  ),
                ),
                child: Text(
                  '${crash.secondsLeft}',
                  key: const ValueKey('countdown-number'),
                  style: const TextStyle(
                    fontFamily: atgFontFamily,
                    fontSize: 84,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
        const Spacer(),
        Semantics(
          button: true,
          label: 'I am OK. Cancel the SOS',
          child: ExcludeSemantics(
            child: SizedBox(
              height: 84,
              child: FilledButton(
                key: const ValueKey('crash-cancel'),
                onPressed: onCancel,
                style: FilledButton.styleFrom(
                  backgroundColor: AtgColors.ok,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'I’m OK, cancel',
                  style: TextStyle(
                    fontFamily: atgFontFamily,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Result extends ConsumerWidget {
  const _Result({required this.crash, required this.onDone});

  final CrashUiState crash;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outcome = crash.outcome;
    final r = crash.response;
    final title = switch (outcome) {
      CrashOutcome.sosSent => 'SOS sent',
      CrashOutcome.test => 'Test finished',
      CrashOutcome.cancelled => 'Cancelled',
      null => 'Done',
    };
    final subtitle = switch (outcome) {
      CrashOutcome.sosSent => 'Help is being arranged.',
      CrashOutcome.test => 'Nothing was sent. The run was logged as a test.',
      CrashOutcome.cancelled => 'Glad you are OK. Nothing was sent.',
      null => '',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        Icon(
          outcome == CrashOutcome.sosSent
              ? Icons.sos_rounded
              : Icons.check_circle_rounded,
          size: 72,
          color: outcome == CrashOutcome.sosSent ? AtgColors.red : AtgColors.ok,
        ),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: AtgText.headline(32)),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: AtgText.body(size: 15),
        ),
        const SizedBox(height: 18),
        if (outcome == CrashOutcome.sosSent)
          GlassCard(
            child: crash.responding || r == null
                ? Text(
                    crash.responding
                        ? 'Sending…'
                        : 'You are signed out, so nothing could be sent.',
                    style: AtgText.body(size: 14),
                  )
                : _Steps(response: r),
          ),
        const Spacer(),
        if (outcome == CrashOutcome.sosSent && r?.requestId != null) ...[
          PrimaryCta(
            label: 'Open my request',
            icon: Icons.car_crash_rounded,
            onPressed: () {
              final id = r!.requestId!;
              ref.read(crashControllerProvider.notifier).dismiss();
              context.go(AppRoutes.request(id));
            },
          ),
          const SizedBox(height: 10),
        ],
        GlassPill(
          label: 'Done',
          icon: Icons.check_rounded,
          onTap: crash.responding ? null : onDone,
        ),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.response});

  final CrashResponse response;

  @override
  Widget build(BuildContext context) {
    Widget row(bool ok, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 20,
            color: ok ? AtgColors.ok : AtgColors.red,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AtgText.body(size: 14))),
        ],
      ),
    );

    final r = response;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.requestSkipped)
          row(true, 'SOS request: off in your settings')
        else
          row(
            r.requestId != null,
            r.requestId != null
                ? 'SOS request sent to nearby mechanics'
                : (r.requestFailure?.message ??
                      'The SOS request could not be sent'),
          ),
        if (r.contactMissing)
          row(false, 'No trusted contact: add one in your profile')
        else if (r.smsSent)
          row(true, 'Trusted contact alerted (see the SMS inbox)')
        else
          row(true, 'Contact alerts: off in your settings'),
        row(
          r.eventLogged && r.crashLogged,
          r.eventLogged && r.crashLogged
              ? 'Crash recorded'
              : 'The crash could not be recorded',
        ),
      ],
    );
  }
}
