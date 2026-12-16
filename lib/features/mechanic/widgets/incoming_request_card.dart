import 'package:material_ui/material_ui.dart';

import '../../../core/models/request_models.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/widgets/glass/glass.dart';

/// The incoming-request card of mockup C. It shows only the approximate data
/// of the offer: first name, vehicle make and model, distance, ETA, the price
/// range, what the client said. The registration number, phone and exact pin
/// appear only after accept (DESIGN.md section 2).
class IncomingRequestCard extends StatelessWidget {
  const IncomingRequestCard({
    super.key,
    required this.card,
    required this.onAccept,
    required this.onSkip,
    this.busy = false,
  });

  final RequestCard card;
  final VoidCallback onAccept;
  final VoidCallback onSkip;

  /// True while an accept or skip is being sent.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final vehicle = card.vehicleLabel;
    final subtitle = [
      if ((card.vehicleFuel ?? '').isNotEmpty) _capitalise(card.vehicleFuel!),
      if ((card.area ?? '').isNotEmpty) '${card.area} (approx.)',
    ].join(' · ');
    final fuel = card.fuel;
    final quote = fuel != null
        ? rupeeText(fuel.amount)
        : card.estMin == null || card.estMax == null
        ? '—'
        : '₹${card.estMin}–${card.estMax}';

    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AvatarBadge(name: card.clientName, size: 54),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.isEmpty
                          ? card.clientName
                          : '${card.clientName} · $vehicle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AtgText.title(size: 18),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AtgText.caption(size: 12.5),
                      ),
                  ],
                ),
              ),
              if (card.kind == RequestKind.sos)
                const StatusChip(label: 'SOS', color: AtgColors.red),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: KvTile(
                  label: 'Distance',
                  value: '${card.distanceKm.toStringAsFixed(1)} km',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(label: 'Arrive', value: '${card.etaMin} min'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(
                  label: fuel != null ? 'Fixed price' : 'Quote',
                  value: quote,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoChip(
                label: card.problem.label,
                color: AtgColors.red,
                icon: Icons.bolt_rounded,
              ),
              if (fuel != null)
                _InfoChip(
                  label: fuel.label,
                  color: AtgColors.azure,
                  icon: Icons.local_gas_station_rounded,
                ),
              for (final chip in card.triageChips)
                _InfoChip(label: chip, color: AtgColors.ink),
            ],
          ),
          if ((card.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(AtgRadii.tile),
              ),
              child: Text(
                '“${card.description}”',
                style: AtgText.body(size: 13),
              ),
            ),
          ],
          const SizedBox(height: 14),
          SwipeToAccept(onAccepted: onAccept, enabled: !busy),
          const SizedBox(height: 10),
          Center(
            child: GlassPill(
              label: 'Skip',
              icon: Icons.close_rounded,
              onTap: busy ? null : onSkip,
            ),
          ),
        ],
      ),
    );
  }
}

String _capitalise(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AtgRadii.pill),
        boxShadow: [
          BoxShadow(
            color: AtgColors.shadow.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: atgFontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
