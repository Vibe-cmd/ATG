import 'package:material_ui/material_ui.dart';

import '../models/fuel.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import '../utils/invoice.dart';
import 'glass/glass.dart';

/// What was ordered on a fuel delivery and what it costs. The price is fixed
/// when the order is placed, so there is no quote to wait for.
class FuelOrderCard extends StatelessWidget {
  const FuelOrderCard({super.key, required this.order, this.note});

  final FuelOrder order;

  /// A line under the price; defaults to the fixed-price reminder.
  final String? note;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const ValueKey('fuel-order-card'),
      radius: AtgRadii.cardLg,
      semanticLabel:
          'Fuel order: ${order.label}, ${rupeeText(order.amount)}, fixed price',
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: AtgColors.sky,
            ),
            child: const Icon(
              Icons.local_gas_station_rounded,
              color: AtgColors.azure,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(order.label, style: AtgText.title(size: 17)),
                const SizedBox(height: 2),
                Text(
                  note ?? 'Fixed price. No quote needed.',
                  style: AtgText.caption(size: 12.5),
                ),
              ],
            ),
          ),
          Text(
            rupeeText(order.amount),
            style: AtgText.headline(24, color: AtgColors.azure),
          ),
        ],
      ),
    );
  }
}
