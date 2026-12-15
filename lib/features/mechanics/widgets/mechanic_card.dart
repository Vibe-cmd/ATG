import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/phone_mask.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/ranking.dart';

/// The popup card of mockup B for the selected mechanic: who, where, how soon,
/// the masked phone with a Call pill, and the send-request button.
class MechanicCard extends StatelessWidget {
  const MechanicCard({
    super.key,
    required this.ranked,
    required this.etaMin,
    required this.onSend,
    required this.onCall,
    this.etaIsEstimate = false,
  });

  final RankedMechanic ranked;
  final int etaMin;
  final bool etaIsEstimate;
  final VoidCallback onSend;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final m = ranked.mechanic;
    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarBadge(
                name: m.fullName,
                imageUrl: m.photoUrl,
                online: true,
                size: 50,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AtgText.title(size: 18),
                    ),
                    Text(
                      '${m.addressLine} · '
                      '${ranked.distanceKm.toStringAsFixed(1)} km',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AtgText.caption(size: 12.5),
                    ),
                  ],
                ),
              ),
              const StatusChip(label: 'Verified', color: AtgColors.ok),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: KvTile(
                  label: 'Arrives',
                  value: '${etaIsEstimate ? '~' : ''}$etaMin min',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(
                  label: 'Rating',
                  value: m.jobsCount == 0
                      ? 'New'
                      : '★ ${m.ratingAvg.toStringAsFixed(1)}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(
                  label: 'Experience',
                  value: '${m.experienceYears} yrs',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.phone_rounded, size: 16, color: AtgColors.mute),
              const SizedBox(width: 6),
              Expanded(
                child: Text(maskPhone(m.phone), style: AtgText.body(size: 13)),
              ),
              GlassPill(
                label: 'Call',
                icon: Icons.call_rounded,
                onTap: m.phone == null ? null : onCall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          PrimaryCta(
            label: 'Send request to ${m.firstName}',
            icon: Icons.send_rounded,
            onPressed: onSend,
          ),
        ],
      ),
    );
  }
}

/// The small card beside the selected one (mockup B's "peek").
class MechanicPeek extends StatelessWidget {
  const MechanicPeek({
    super.key,
    required this.ranked,
    required this.etaMin,
    required this.onTap,
  });

  final RankedMechanic ranked;
  final int etaMin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = ranked.mechanic;
    final rating = m.jobsCount == 0
        ? 'New'
        : '★ ${m.ratingAvg.toStringAsFixed(1)}';
    return GlassCard(
      radius: AtgRadii.cardSm,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: onTap,
      semanticLabel: '${m.fullName}, $etaMin min, $rating',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AvatarBadge(name: m.fullName, imageUrl: m.photoUrl, size: 34),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AtgText.title(size: 13.5),
              ),
              Text('$etaMin min · $rating', style: AtgText.caption(size: 11)),
            ],
          ),
        ],
      ),
    );
  }
}
