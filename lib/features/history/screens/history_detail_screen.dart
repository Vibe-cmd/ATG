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
import '../../../core/widgets/invoice_pill.dart';
import '../../../core/widgets/quote_lines.dart';
import '../../../core/widgets/review_sheet.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import 'history_screen.dart' show historyDate;

/// `/history/:id` and `/m/history/:id`: one finished job with its bill,
/// payment, rating and invoice. The client can book the same mechanic again.
class HistoryDetailScreen extends ConsumerWidget {
  const HistoryDetailScreen({
    super.key,
    required this.requestId,
    required this.asMechanic,
  });

  final String requestId;
  final bool asMechanic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: requestId, asMechanic: asMechanic);
    final entry = ref.watch(jobEntryProvider(key));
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
                        : context.go(
                            asMechanic
                                ? AppRoutes.mechanicHistory
                                : AppRoutes.history,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              entry.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                ),
                error: (_, _) => ErrorCard(
                  message: 'We could not load this job.',
                  onRetry: () => ref.invalidate(jobEntryProvider(key)),
                ),
                data: (e) => e == null
                    ? GlassCard(
                        child: Text(
                          'We cannot find that job.',
                          style: AtgText.body(size: 14),
                        ),
                      )
                    : _Detail(entry: e, asMechanic: asMechanic),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.entry, required this.asMechanic});

  final JobEntry entry;
  final bool asMechanic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entry;
    final quote = ref.watch(quoteProvider(e.requestId)).value;
    final who = e.otherName ?? (asMechanic ? 'Client' : 'No mechanic');
    final billed = quote != null && quote.isAccepted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(e.problem.label, style: AtgText.headline(30)),
        const SizedBox(height: 4),
        Text(historyDate(e.when), style: AtgText.caption(size: 14)),
        const SizedBox(height: 14),
        GlassCard(
          radius: AtgRadii.cardLg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AvatarBadge(name: who, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(who, style: AtgText.title(size: 18)),
                        if ((e.otherWorkshop ?? '').isNotEmpty)
                          Text(
                            e.otherWorkshop!,
                            style: AtgText.caption(size: 13),
                          ),
                      ],
                    ),
                  ),
                  StatusChip(
                    label: e.isCompleted
                        ? 'Completed'
                        : e.status == RequestStatus.cancelled
                        ? 'Cancelled'
                        : 'Expired',
                    color: e.isCompleted ? AtgColors.ok : AtgColors.red,
                  ),
                ],
              ),
              if ((e.vehicleLabel ?? '').isNotEmpty ||
                  (e.addressText ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if ((e.vehicleLabel ?? '').isNotEmpty)
                      Expanded(
                        child: KvTile(
                          label: 'Vehicle',
                          value: [
                            e.vehicleLabel!,
                            if ((e.regNumber ?? '').isNotEmpty) e.regNumber!,
                          ].join(' · '),
                        ),
                      ),
                    if ((e.vehicleLabel ?? '').isNotEmpty &&
                        (e.addressText ?? '').isNotEmpty)
                      const SizedBox(width: 8),
                    if ((e.addressText ?? '').isNotEmpty)
                      Expanded(
                        child: KvTile(label: 'Where', value: e.addressText!),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (billed)
          GlassCard(
            radius: AtgRadii.cardLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bill', style: AtgText.title(size: 18)),
                const SizedBox(height: 8),
                QuoteLines(items: quote.items, total: quote.total),
              ],
            ),
          )
        else if (e.isCompleted)
          GlassCard(
            child: Text(
              'No charge was recorded for this job.',
              style: AtgText.body(size: 14),
            ),
          ),
        if (e.paid) ...[
          const SizedBox(height: 14),
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.verified_rounded, color: AtgColors.ok),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Paid ${rupeeText(e.total ?? 0)} by '
                        '${e.paidMethod?.label ?? 'cash'}',
                        style: AtgText.title(size: 16),
                      ),
                      Text(
                        'Receipt ${e.receiptNo ?? ''} · ${historyDate(e.paidAt)}',
                        style: AtgText.caption(size: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (e.rating != null) ...[
          const SizedBox(height: 14),
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.star_rounded, color: AtgColors.warn),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    [
                      asMechanic
                          ? 'Rated ${e.rating} of 5'
                          : 'You rated $who ${e.rating} of 5',
                      if ((e.comment ?? '').isNotEmpty) '“${e.comment}”',
                    ].join('\n'),
                    style: AtgText.body(size: 14),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            InvoicePill(entry: e, forMechanic: asMechanic),
            if (!asMechanic && e.needsPayment)
              GlassPill(
                label: 'Pay ${rupeeText(e.total ?? 0)}',
                icon: Icons.payments_rounded,
                color: AtgColors.warn,
                iconColor: AtgColors.warn,
                onTap: () => context.push(AppRoutes.requestPay(e.requestId)),
              ),
            if (!asMechanic && e.isCompleted && e.rating == null)
              GlassPill(
                label: 'Rate $who',
                icon: Icons.star_rounded,
                iconColor: AtgColors.warn,
                onTap: () => showReviewSheet(
                  context,
                  requestId: e.requestId,
                  mechanicName: who,
                ),
              ),
          ],
        ),
        if (!asMechanic) ...[
          const SizedBox(height: 18),
          PrimaryCta(
            label: e.otherId == null ? 'Book again' : 'Book $who again',
            icon: Icons.replay_rounded,
            onPressed: () => context.push(
              Uri(
                path: AppRoutes.newRequest,
                queryParameters: {
                  'problem': e.problem.db,
                  if (e.otherId != null) ...{
                    'mechanic': e.otherId!,
                    'name': who.split(' ').first,
                  },
                },
              ).toString(),
            ),
          ),
        ],
      ],
    );
  }
}
