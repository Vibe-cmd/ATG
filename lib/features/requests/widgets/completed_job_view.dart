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

/// The client's screen once the mechanic has finished: the bill, a way to pay,
/// the receipt and invoice, and a rating.
class CompletedJobView extends ConsumerWidget {
  const CompletedJobView({super.key, required this.request});

  final ServiceRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: request.id, asMechanic: false);
    final entry = ref.watch(jobEntryProvider(key));
    final quote = ref.watch(quoteProvider(request.id)).value;
    final rating = ref.watch(reviewRatingProvider(request.id)).value;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GlassPill(
              label: 'Home',
              icon: Icons.home_rounded,
              onTap: () => context.go('/'),
            ),
            const Spacer(),
            const StatusChip(
              label: 'Completed',
              color: AtgColors.ok,
              dot: true,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text('Job complete', style: AtgText.headline(30)),
        const SizedBox(height: 14),
        entry.when(
          loading: () => const GlassCard(
            child: Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
          ),
          error: (_, _) => ErrorCard(
            message: 'We could not load the bill.',
            onRetry: () => ref.invalidate(jobEntryProvider(key)),
          ),
          data: (e) =>
              _Body(request: request, entry: e, quote: quote, rating: rating),
        ),
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.request,
    required this.entry,
    required this.quote,
    required this.rating,
  });

  final ServiceRequest request;
  final JobEntry? entry;
  final Quote? quote;
  final int? rating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entry;
    final name = e?.otherName ?? 'your mechanic';
    final hasBill = quote != null && quote!.isAccepted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasBill)
          GlassCard(
            radius: AtgRadii.cardLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your bill', style: AtgText.title(size: 18)),
                const SizedBox(height: 4),
                Text(
                  '${request.problem.label} · $name',
                  style: AtgText.caption(size: 13),
                ),
                const SizedBox(height: 10),
                QuoteLines(items: quote!.items, total: quote!.total),
              ],
            ),
          )
        else
          GlassCard(
            child: Text(
              'No charge was recorded for this job.',
              style: AtgText.body(size: 14),
            ),
          ),
        const SizedBox(height: 14),
        if (e != null && e.paid) ...[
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
                        'Receipt ${e.receiptNo ?? ''}',
                        style: AtgText.caption(size: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: InvoicePill(entry: e, forMechanic: false),
          ),
        ] else if (hasBill)
          PrimaryCta(
            label: 'Pay ${rupeeText(quote!.total)}',
            icon: Icons.payments_rounded,
            onPressed: () => context.push(AppRoutes.requestPay(request.id)),
          ),
        const SizedBox(height: 18),
        if (rating != null)
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.star_rounded, color: AtgColors.warn),
                const SizedBox(width: 10),
                Text(
                  'You rated $name $rating of 5',
                  style: AtgText.body(size: 14),
                ),
              ],
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: GlassPill(
              label: 'Rate $name',
              icon: Icons.star_rounded,
              iconColor: AtgColors.warn,
              onTap: () => showReviewSheet(
                context,
                requestId: request.id,
                mechanicName: name,
              ),
            ),
          ),
        const SizedBox(height: 22),
        PrimaryCta(
          label: 'Back to home',
          icon: Icons.home_rounded,
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }
}
