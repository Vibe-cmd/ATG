import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/job_models.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/quote_lines.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;

/// What the client sees about the price while the work is under way: nothing
/// yet, a quote to accept or decline, or the accepted price.
class QuotePanel extends ConsumerStatefulWidget {
  const QuotePanel({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<QuotePanel> createState() => _QuotePanelState();
}

class _QuotePanelState extends ConsumerState<QuotePanel> {
  bool _busy = false;
  String? _error;

  Future<void> _answer(Quote quote, {required bool accept}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(jobRepositoryProvider)
        .respondQuote(quote.id, accept: accept);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final quote = ref.watch(quoteProvider(widget.requestId)).value;

    if (quote == null) {
      return GlassCard(
        child: Row(
          children: [
            const Icon(Icons.receipt_long_rounded, color: AtgColors.azure),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Your mechanic will send a price quote here. You decide '
                'before any work is charged.',
                style: AtgText.body(size: 13),
              ),
            ),
          ],
        ),
      );
    }

    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  quote.isProposed ? 'Quote for your approval' : 'Your quote',
                  style: AtgText.title(size: 18),
                ),
              ),
              switch (quote.status) {
                QuoteStatus.proposed => const StatusChip(
                  label: 'Needs your answer',
                  color: AtgColors.warn,
                ),
                QuoteStatus.accepted => const StatusChip(
                  label: 'Accepted',
                  color: AtgColors.ok,
                  dot: true,
                ),
                QuoteStatus.rejected => const StatusChip(
                  label: 'Declined',
                  color: AtgColors.red,
                ),
              },
            ],
          ),
          const SizedBox(height: 10),
          QuoteLines(items: quote.items, total: quote.total),
          if (quote.isProposed) ...[
            const SizedBox(height: 14),
            PrimaryCta(
              label: _busy ? 'Saving…' : 'Accept quote',
              icon: Icons.check_rounded,
              loading: _busy,
              onPressed: _busy ? null : () => _answer(quote, accept: true),
            ),
            const SizedBox(height: 8),
            Center(
              child: GlassPill(
                label: 'Decline',
                icon: Icons.close_rounded,
                color: AtgColors.red,
                iconColor: AtgColors.red,
                onTap: _busy ? null : () => _answer(quote, accept: false),
              ),
            ),
          ] else if (quote.status == QuoteStatus.rejected) ...[
            const SizedBox(height: 10),
            Text(
              'You declined this price. Your mechanic can send a new one.',
              style: AtgText.caption(size: 13),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text(
              'The work goes ahead at this price. You pay when it is done.',
              style: AtgText.caption(size: 13),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            ErrorCard(message: _error!),
          ],
        ],
      ),
    );
  }
}
