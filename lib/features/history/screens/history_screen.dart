import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/job_models.dart';
import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;

/// "12 Dec, 6:42 pm".
String historyDate(DateTime? d) {
  if (d == null) return '';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.day} ${months[d.month - 1]}, $h:${d.minute.toString().padLeft(2, '0')} '
      '${d.hour < 12 ? 'am' : 'pm'}';
}

/// `/history` and `/m/history`: the finished jobs of one side, newest first.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, required this.asMechanic});

  final bool asMechanic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider(asMechanic));
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref.refresh(historyProvider(asMechanic).future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                Row(
                  children: [
                    GlassPill(
                      label: 'Back',
                      icon: Icons.arrow_back_rounded,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go(
                              asMechanic ? AppRoutes.mechanicDashboard : '/',
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  asMechanic ? 'Your jobs' : 'Your history',
                  style: AtgText.headline(32),
                ),
                const SizedBox(height: 14),
                history.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(
                      child: CircularProgressIndicator(color: AtgColors.azure),
                    ),
                  ),
                  error: (_, _) => ErrorCard(
                    message: 'We could not load your history.',
                    onRetry: () => ref.invalidate(historyProvider(asMechanic)),
                  ),
                  data: (list) => list.isEmpty
                      ? GlassCard(
                          child: Text(
                            asMechanic
                                ? 'Jobs you finish appear here, with their '
                                      'invoices.'
                                : 'Your finished requests appear here, with '
                                      'their invoices and a way to book the '
                                      'same mechanic again.',
                            style: AtgText.body(size: 14),
                          ),
                        )
                      : Column(
                          children: [
                            for (final e in list) ...[
                              _Card(
                                entry: e,
                                asMechanic: asMechanic,
                                onTap: () => context.push(
                                  asMechanic
                                      ? AppRoutes.mechanicHistoryEntry(
                                          e.requestId,
                                        )
                                      : AppRoutes.historyEntry(e.requestId),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.entry,
    required this.asMechanic,
    required this.onTap,
  });

  final JobEntry entry;
  final bool asMechanic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final who = e.otherName ?? (asMechanic ? 'Client' : 'No mechanic');
    final (statusLabel, statusColor) = switch (e.status) {
      RequestStatus.completed => ('Completed', AtgColors.ok),
      RequestStatus.cancelled => ('Cancelled', AtgColors.red),
      _ => ('Expired', AtgColors.mute),
    };
    final money = e.total == null
        ? (e.isCompleted ? 'No charge' : '')
        : e.paid
        ? 'Paid ${rupeeText(e.total!)}'
        : '${rupeeText(e.total!)} · unpaid';

    return GlassCard(
      radius: AtgRadii.cardLg,
      onTap: onTap,
      semanticLabel:
          '${e.problem.label}, $who, $statusLabel${money.isEmpty ? '' : ', $money'}',
      child: Row(
        children: [
          AvatarBadge(name: who, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.problem.label, style: AtgText.title(size: 17)),
                Text(
                  [
                    who,
                    historyDate(e.when),
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: AtgText.caption(size: 12.5),
                ),
                if (money.isNotEmpty || e.rating != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      money,
                      if (!asMechanic && e.rating != null) '★ ${e.rating}',
                      if (asMechanic && e.rating != null) 'Rated ★ ${e.rating}',
                    ].where((s) => s.isNotEmpty).join('  ·  '),
                    style: AtgText.body(
                      size: 13,
                      color: e.needsPayment ? AtgColors.warn : AtgColors.ink,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(label: statusLabel, color: statusColor),
        ],
      ),
    );
  }
}
