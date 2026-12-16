import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/job_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

/// The four-digit start code the client reads out when the mechanic arrives
/// (DESIGN.md section 4, step 6). Only the client can read it from the
/// database; the mechanic types it in to start the job.
class StartCodeCard extends ConsumerWidget {
  const StartCodeCard({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(startCodeProvider(requestId));
    final digits = code.value;
    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your start code', style: AtgText.title(size: 18)),
          const SizedBox(height: 4),
          Text(
            'Your mechanic has arrived. Tell them this code so they can start '
            'work. Share it only with them, in person.',
            style: AtgText.caption(size: 13),
          ),
          const SizedBox(height: 14),
          if (code.isLoading)
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AtgColors.azure,
                ),
              ),
            )
          else if (digits == null || digits.length != 4)
            Text(
              'We could not load your code.',
              style: AtgText.body(size: 14, color: AtgColors.red),
            )
          else
            Semantics(
              label: 'Start code ${digits.split('').join(' ')}',
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, d) in digits.split('').indexed)
                    Container(
                      key: ValueKey('start-code-digit-$i'),
                      width: 58,
                      height: 68,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(AtgRadii.tile),
                        border: Border.all(
                          color: AtgColors.azure.withValues(alpha: 0.4),
                          width: 1.5,
                        ),
                      ),
                      child: Text(d, style: AtgText.headline(36)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
