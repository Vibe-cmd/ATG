import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/request_models.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/phone_mask.dart';
import '../../../core/widgets/glass/glass.dart';

/// The mechanic who accepted: name, workshop, rating, masked phone and Call.
class AssignedMechanicCard extends ConsumerWidget {
  const AssignedMechanicCard({super.key, required this.details});

  final Counterpart details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarBadge(name: details.fullName, online: true, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(details.fullName, style: AtgText.title(size: 19)),
                    if ((details.workshopName ?? '').isNotEmpty)
                      Text(
                        details.workshopName!,
                        style: AtgText.caption(size: 13),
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
                  label: 'Rating',
                  value: (details.jobsCount ?? 0) == 0
                      ? 'New'
                      : '★ ${(details.ratingAvg ?? 0).toStringAsFixed(1)}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(
                  label: 'Jobs',
                  value: '${details.jobsCount ?? 0}',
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
                child: Text(
                  maskPhone(details.phone),
                  style: AtgText.body(size: 13),
                ),
              ),
              GlassPill(
                label: 'Call',
                icon: Icons.call_rounded,
                onTap: details.phone == null
                    ? null
                    : () => ref
                          .read(dialerServiceProvider)
                          .dial(details.phone!, label: details.fullName),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
