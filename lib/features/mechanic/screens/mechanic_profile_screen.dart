import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/mechanic.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/verification_widgets.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../widgets/application_summary.dart';
import '../widgets/document_status_list.dart';

/// `/m/profile`: the mechanic's workshop details and how each document was
/// reviewed.
class MechanicProfileScreen extends ConsumerWidget {
  const MechanicProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mechanic = ref.watch(mechanicProvider);
    final docs = ref.watch(myDocumentsProvider).value ?? const [];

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
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go(AppRoutes.mechanicDashboard),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Mechanic profile', style: AtgText.headline(30)),
              const SizedBox(height: 16),
              mechanic.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: AtgColors.azure),
                ),
                error: (_, _) => ErrorCard(
                  message: 'Could not load your mechanic profile.',
                  onRetry: () => ref.invalidate(mechanicProvider),
                ),
                data: (m) => m == null
                    ? const ErrorCard(
                        message: 'You have not registered as a mechanic yet.',
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          VerificationChip(verification: m.verification),
                          const SizedBox(height: 14),
                          GlassCard(child: ApplicationSummary(mechanic: m)),
                          const SizedBox(height: 14),
                          Text('Documents', style: AtgText.title(size: 18)),
                          const SizedBox(height: 10),
                          GlassCard(child: DocumentStatusList(documents: docs)),
                          if (m.verification == Verification.pending ||
                              m.verification == Verification.rejected) ...[
                            const SizedBox(height: 16),
                            PrimaryCta(
                              label: m.verification == Verification.rejected
                                  ? 'Fix and resubmit'
                                  : 'Edit application',
                              icon: Icons.edit_rounded,
                              onPressed: () =>
                                  context.push(AppRoutes.mechanicOnboarding),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
