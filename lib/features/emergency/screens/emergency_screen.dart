import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/emergency.dart';
import '../../../core/services/emergency_providers.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/utils/log.dart';
import '../../../core/widgets/glass/glass.dart';
import '../widgets/emergency_tile.dart';
import '../widgets/nearest_hospital_card.dart';

/// `/emergency`: tiles that call 112, 108, 100, 101 and 1033, and the nearest
/// hospital. Every call goes through `DialerService` (in the demo profile that
/// is the fake call sheet, so nothing is ever dialled) and is logged.
class EmergencyScreen extends ConsumerWidget {
  const EmergencyScreen({super.key});

  Future<void> _call(
    BuildContext context,
    WidgetRef ref,
    EmergencyNumber number,
  ) async {
    final location = ref.read(locationProvider);
    // Logging must never delay or block the call.
    unawaited(
      ref
          .read(emergencyRepositoryProvider)
          .logEvent(
            number.kind,
            position: location.isReady ? location.position : null,
          )
          .then((result) {
            final failure = result.failureOrNull;
            if (failure != null) log('emergency', 'event not saved');
          }),
    );
    try {
      await ref
          .read(dialerServiceProvider)
          .dial(number.number, label: number.label);
    } on Object catch (e) {
      log('emergency', 'dial failed: ${e.runtimeType}');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'We could not open the phone. Dial ${number.number}.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final numbers =
        ref.watch(emergencyNumbersProvider).value ?? defaultEmergencyNumbers;
    final location = ref.watch(locationProvider);
    EmergencyNumber? byKind(EmergencyKind k) {
      for (final n in numbers) {
        if (n.kind == k) return n;
      }
      return null;
    }

    final ambulance = byKind(EmergencyKind.ambulance);
    final others = [
      for (final k in const [
        EmergencyKind.general,
        EmergencyKind.police,
        EmergencyKind.fire,
        EmergencyKind.highwayHelpline,
      ])
        ?byKind(k),
    ];

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
              Text('Emergency', style: AtgText.headline(32)),
              const SizedBox(height: 6),
              Text(
                'Tap a number to call. If someone is hurt, call 108 or 112 '
                'first.',
                style: AtgText.caption(size: 13.5),
              ),
              const SizedBox(height: 18),
              if (ambulance != null)
                EmergencyTile(
                  number: ambulance,
                  big: true,
                  onCall: () => _call(context, ref, ambulance),
                ),
              const SizedBox(height: 12),
              // Two tiles a row, as tall as the taller one.
              for (var i = 0; i < others.length; i += 2) ...[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: EmergencyTile(
                          number: others[i],
                          onCall: () => _call(context, ref, others[i]),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: i + 1 < others.length
                            ? EmergencyTile(
                                number: others[i + 1],
                                onCall: () =>
                                    _call(context, ref, others[i + 1]),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 18),
              NearestHospitalCard(here: location.position),
              const SizedBox(height: 14),
              Text(
                'Each call is saved to your emergency log. This is general '
                'help and does not replace professional care.',
                style: AtgText.caption(size: 11.5),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
