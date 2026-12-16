import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/mechanic.dart';
import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/verification_widgets.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../../roles/widgets/role_switch_sheet.dart';
import '../widgets/document_status_list.dart';
import '../widgets/incoming_request_card.dart';

/// `/m/dashboard`: Mechanic mode home. Until the admin approves the
/// application it shows the review status (pending, needs changes, suspended).
/// Once approved it shows the online switch.
class MechanicDashboardScreen extends ConsumerStatefulWidget {
  const MechanicDashboardScreen({super.key});

  @override
  ConsumerState<MechanicDashboardScreen> createState() =>
      _MechanicDashboardScreenState();
}

class _MechanicDashboardScreenState
    extends ConsumerState<MechanicDashboardScreen> {
  bool _toggling = false;
  String? _error;

  Future<void> _toggle(bool online) async {
    setState(() {
      _toggling = true;
      _error = null;
    });
    final result = await ref.read(mechanicProvider.notifier).setOnline(online);
    if (!mounted) return;
    setState(() {
      _toggling = false;
      _error = result.failureOrNull?.message;
    });
  }

  Future<void> _refresh() async {
    await ref.read(mechanicProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final mechanic = ref.watch(mechanicProvider);
    final docs = ref.watch(myDocumentsProvider).value ?? const [];

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              children: [
                Row(
                  children: [
                    const StatusChip(
                      label: 'Mechanic mode',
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
                mechanic.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(
                      child: CircularProgressIndicator(color: AtgColors.azure),
                    ),
                  ),
                  error: (_, _) => ErrorCard(
                    message: 'Could not load your mechanic profile.',
                    onRetry: () => ref.invalidate(mechanicProvider),
                  ),
                  data: (m) => m == null
                      ? _NotRegistered(
                          onStart: () =>
                              context.push(AppRoutes.mechanicOnboarding),
                        )
                      : _Body(
                          mechanic: m,
                          docs: docs,
                          toggling: _toggling,
                          error: _error,
                          onToggle: _toggle,
                        ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    GlassPill(
                      label: 'Switch role',
                      icon: Icons.swap_horiz_rounded,
                      onTap: () => showRoleSwitchSheet(context),
                    ),
                    GlassPill(
                      label: 'Job history',
                      icon: Icons.history_rounded,
                      onTap: () => context.push(AppRoutes.mechanicHistory),
                    ),
                    GlassPill(
                      label: 'My profile',
                      icon: Icons.badge_rounded,
                      onTap: () => context.push(AppRoutes.mechanicProfile),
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

class _NotRegistered extends StatelessWidget {
  const _NotRegistered({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Finish registering', style: AtgText.headline(30)),
        const SizedBox(height: 8),
        Text(
          'Send your workshop details and documents. An admin reviews them '
          'before you can go online.',
          style: AtgText.caption(size: 14),
        ),
        const SizedBox(height: 18),
        PrimaryCta(
          label: 'Start registration',
          icon: Icons.arrow_forward_rounded,
          onPressed: onStart,
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.mechanic,
    required this.docs,
    required this.toggling,
    required this.error,
    required this.onToggle,
  });

  final MechanicProfile mechanic;
  final List<MechanicDocument> docs;
  final bool toggling;
  final String? error;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final v = mechanic.verification;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(mechanic.workshopName, style: AtgText.headline(30)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            VerificationChip(verification: v),
            if (v == Verification.approved)
              StatusChip(
                label: mechanic.isOnline ? 'You’re online' : 'You’re offline',
                color: mechanic.isOnline ? AtgColors.ok : AtgColors.mute,
                dot: mechanic.isOnline,
              ),
          ],
        ),
        const SizedBox(height: 18),
        switch (v) {
          Verification.approved => _OnlineCard(
            mechanic: mechanic,
            toggling: toggling,
            error: error,
            onToggle: onToggle,
          ),
          Verification.pending => GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      verificationIcon(v),
                      color: verificationColor(v),
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'We’re reviewing your application',
                        style: AtgText.title(size: 17),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'An admin is checking your documents. You can go online as '
                  'soon as you are approved. Pull down to refresh.',
                  style: AtgText.caption(size: 13),
                ),
                const SizedBox(height: 12),
                DocumentStatusList(documents: docs),
              ],
            ),
          ),
          Verification.rejected => GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      verificationIcon(v),
                      color: verificationColor(v),
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'We need a few changes',
                        style: AtgText.title(size: 17),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if ((mechanic.rejectReason ?? '').isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AtgColors.warn.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AtgRadii.tile),
                    ),
                    child: Text(
                      mechanic.rejectReason!,
                      style: AtgText.body(size: 14),
                    ),
                  ),
                const SizedBox(height: 12),
                DocumentStatusList(documents: docs),
                const SizedBox(height: 14),
                PrimaryCta(
                  label: 'Fix and resubmit',
                  icon: Icons.edit_rounded,
                  onPressed: () => context.push(AppRoutes.mechanicOnboarding),
                ),
              ],
            ),
          ),
          Verification.suspended => GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      verificationIcon(v),
                      color: verificationColor(v),
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Your account is suspended',
                        style: AtgText.title(size: 17),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if ((mechanic.rejectReason ?? '').isNotEmpty)
                  Text(mechanic.rejectReason!, style: AtgText.body(size: 14)),
                const SizedBox(height: 6),
                Text(
                  'You cannot go online while suspended. Please contact ATG '
                  'support.',
                  style: AtgText.caption(size: 13),
                ),
              ],
            ),
          ),
        },
      ],
    );
  }
}

class _OnlineCard extends ConsumerWidget {
  const _OnlineCard({
    required this.mechanic,
    required this.toggling,
    required this.error,
    required this.onToggle,
  });

  final MechanicProfile mechanic;
  final bool toggling;
  final String? error;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mechanic.isOnline ? 'You’re online' : 'Go online',
                      style: AtgText.title(size: 18),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mechanic.isOnline
                          ? 'Nearby drivers can send you requests.'
                          : 'Switch on to receive nearby requests.',
                      style: AtgText.caption(size: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (toggling)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AtgColors.azure,
                  ),
                )
              else
                Semantics(
                  label: 'Online',
                  toggled: mechanic.isOnline,
                  child: Switch(value: mechanic.isOnline, onChanged: onToggle),
                ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          ErrorCard(message: error!),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: KvTile(
                label: 'Rating',
                value: mechanic.jobsCount == 0
                    ? 'New'
                    : '★ ${mechanic.ratingAvg.toStringAsFixed(1)}',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KvTile(label: 'Jobs', value: '${mechanic.jobsCount}'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KvTile(
                label: 'Today',
                value: rupeeText(ref.watch(earningsTodayProvider).value ?? 0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _Incoming(online: mechanic.isOnline),
      ],
    );
  }
}

/// The active job (if any) and the requests waiting for an answer.
class _Incoming extends ConsumerStatefulWidget {
  const _Incoming({required this.online});

  final bool online;

  @override
  ConsumerState<_Incoming> createState() => _IncomingState();
}

class _IncomingState extends ConsumerState<_Incoming> {
  String? _busyId;
  String? _error;

  Future<void> _accept(RequestCandidate offer) async {
    setState(() {
      _busyId = offer.requestId;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .accept(offer.requestId);
    if (!mounted) return;
    setState(() {
      _busyId = null;
      _error = result.failureOrNull?.message;
    });
    if (result is Ok) {
      context.push(AppRoutes.mechanicRequest(offer.requestId));
    }
  }

  Future<void> _skip(RequestCandidate offer) async {
    setState(() {
      _busyId = offer.requestId;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .decline(offer.requestId);
    if (!mounted) return;
    setState(() {
      _busyId = null;
      _error = result.failureOrNull?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(activeJobProvider).value;
    final cards = widget.online
        ? (ref.watch(incomingCardsProvider).value ?? const <RequestCandidate>[])
        : const <RequestCandidate>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (job != null) ...[
          GlassCard(
            onTap: () => context.push(AppRoutes.mechanicJob(job.id)),
            semanticLabel: 'Open your active job',
            child: Row(
              children: [
                const Icon(Icons.build_circle_rounded, color: AtgColors.ok),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'You have an active job: ${job.problem.label}',
                    style: AtgText.title(size: 15),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AtgColors.mute),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (_error != null) ...[
          ErrorCard(message: _error!),
          const SizedBox(height: 14),
        ],
        if (cards.isEmpty)
          GlassCard(
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_active_rounded,
                  color: AtgColors.azure,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.online
                        ? 'New requests appear here. Swipe to accept the one '
                              'you want.'
                        : 'Go online to receive nearby requests.',
                    style: AtgText.body(size: 13),
                  ),
                ),
              ],
            ),
          )
        else
          for (final offer in cards) ...[
            IncomingRequestCard(
              card: offer.card,
              busy: _busyId == offer.requestId,
              onAccept: () => _accept(offer),
              onSkip: () => _skip(offer),
            ),
            const SizedBox(height: 14),
          ],
      ],
    );
  }
}
