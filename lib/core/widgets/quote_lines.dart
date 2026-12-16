import 'package:material_ui/material_ui.dart';

import '../models/job_models.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import '../utils/invoice.dart';

/// The lines of a quote and its total, as a small table. Used by the quote the
/// client answers, the mechanic's sent quote and the history detail.
class QuoteLines extends StatelessWidget {
  const QuoteLines({super.key, required this.items, this.total});

  final List<QuoteItem> items;

  /// Defaults to the sum of the lines.
  final double? total;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    i.qty > 1 ? '${i.label}  ×${i.qty}' : i.label,
                    style: AtgText.body(size: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Text(rupeeText(i.lineTotal), style: AtgText.body(size: 14)),
              ],
            ),
          ),
        const Divider(height: 18),
        Row(
          children: [
            Expanded(child: Text('Total', style: AtgText.title(size: 17))),
            Text(
              rupeeText(total ?? quoteTotal(items)),
              key: const ValueKey('quote-total'),
              style: AtgText.title(size: 20, color: AtgColors.azure),
            ),
          ],
        ),
      ],
    );
  }
}
