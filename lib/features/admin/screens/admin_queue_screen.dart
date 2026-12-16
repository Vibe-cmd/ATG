import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/mechanic.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/verification_widgets.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../../roles/widgets/role_switch_sheet.dart';

/// `/a/queue`: mechanic applications waiting for an admin decision, with
/// filters for the other states.
class AdminQueueScreen extends ConsumerStatefulWidget {
  const AdminQueueScreen({super.key});

  @override
  ConsumerState<AdminQueueScreen> createState() => _AdminQueueScreenState();
}

class _AdminQueueScreenState extends ConsumerState<AdminQueueScreen> {
  Verification? _filter = Verification.pending;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final queue = ref.watch(adminQueueProvider);

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref.read(adminQueueProvider.notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              children: [
                Row(
                  children: [
                    const StatusChip(
                      label: 'Admin mode',
                      color: AtgColors.violet,
                    ),
                    const Spacer(),
                    AvatarBadge(
                      name: profile?.fullName ?? '',
                      onTap: () => context.push(AppRoutes.profile),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text('Verification queue', style: AtgText.headline(30)),
                const SizedBox(height: 6),
                Text(
                  'Review each mechanic’s documents, then approve or send '
                  'them back with a reason.',
                  style: AtgText.caption(size: 14),
                ),
                const SizedBox(height: 16),
                queue.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(
                      child: CircularProgressIndicator(color: AtgColors.azure),
                    ),
                  ),
                  error: (_, _) => ErrorCard(
                    message: 'Could not load the queue.',
                    onRetry: () => ref.invalidate(adminQueueProvider),
                  ),
                  data: (all) => _Content(
                    all: all,
                    filter: _filter,
                    onFilter: (f) => setState(() => _filter = f),
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    GlassPill(
                      label: 'Master data',
                      icon: Icons.tune_rounded,
                      onTap: () => context.push(AppRoutes.adminMaster),
                    ),
                    GlassPill(
                      label: 'Switch role',
                      icon: Icons.swap_horiz_rounded,
                      onTap: () => showRoleSwitchSheet(context),
                    ),
                    GlassPill(
                      label: 'Account',
                      icon: Icons.person_rounded,
                      onTap: () => context.push(AppRoutes.profile),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.all,
    required this.filter,
    required this.onFilter,
  });

  final List<MechanicProfile> all;
  final Verification? filter;
  final ValueChanged<Verification?> onFilter;

  int _count(Verification v) => all.where((m) => m.verification == v).length;

  @override
  Widget build(BuildContext context) {
    final shown = filter == null
        ? all
        : all.where((m) => m.verification == filter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in Verification.values)
              QuickReplyChip(
                label: '${v.label} · ${_count(v)}',
                selected: filter == v,
                onTap: () => onFilter(v),
              ),
            QuickReplyChip(
              label: 'All · ${all.length}',
              selected: filter == null,
              onTap: () => onFilter(null),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.inbox_rounded, color: AtgColors.azure),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    filter == Verification.pending
                        ? 'Nothing is waiting for review.'
                        : 'No mechanics here.',
                    style: AtgText.body(size: 14),
                  ),
                ),
              ],
            ),
          )
        else
          for (final m in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _MechanicRow(mechanic: m),
            ),
      ],
    );
  }
}

class _MechanicRow extends StatelessWidget {
  const _MechanicRow({required this.mechanic});

  final MechanicProfile mechanic;

  @override
  Widget build(BuildContext context) {
    final m = mechanic;
    return GlassCard(
      radius: AtgRadii.cardSm,
      onTap: () => context.push(AppRoutes.adminMechanic(m.userId)),
      semanticLabel:
          '${m.workshopName}, ${m.ownerName ?? ''}. ${m.verification.label}. '
          '${m.docsApproved} of ${m.docsSubmitted} documents approved.',
      child: Row(
        children: [
          AvatarBadge(name: m.ownerName ?? m.workshopName, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.workshopName,
                  style: AtgText.title(size: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [
                    if (m.ownerName != null && m.ownerName!.isNotEmpty)
                      m.ownerName!,
                    if (m.area != null) m.area!,
                    if (m.submittedAt != null) formatShortDate(m.submittedAt!),
                  ].join(' · '),
                  style: AtgText.caption(size: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              VerificationChip(verification: m.verification),
              const SizedBox(height: 4),
              Text(
                '${m.docsApproved}/${m.docsSubmitted} docs approved',
                style: AtgText.caption(size: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
