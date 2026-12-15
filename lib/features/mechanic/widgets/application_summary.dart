import 'package:material_ui/material_ui.dart';

import '../../../core/models/mechanic.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

/// The workshop details a mechanic submitted, as read-only tiles.
class ApplicationSummary extends StatelessWidget {
  const ApplicationSummary({super.key, required this.mechanic});

  final MechanicProfile mechanic;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(mechanic.workshopName, style: AtgText.title(size: 20)),
        if ((mechanic.address ?? '').isNotEmpty || mechanic.area != null)
          Text(
            [
              if ((mechanic.address ?? '').isNotEmpty) mechanic.address!,
              if (mechanic.area != null) mechanic.area!,
            ].join(', '),
            style: AtgText.caption(size: 13),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: KvTile(
                label: 'Experience',
                value: '${mechanic.experienceYears} yrs',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KvTile(
                label: 'Radius',
                value: '${mechanic.serviceRadiusKm.toStringAsFixed(0)} km',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KvTile(
                label: 'Fuel delivery',
                value: mechanic.offersFuelDelivery ? 'Yes' : 'No',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in mechanic.specialitySlugs)
              StatusChip(label: specialityLabel(s), color: AtgColors.azure),
            for (final k in mechanic.vehicleKinds)
              StatusChip(label: k.label, color: AtgColors.violet),
          ],
        ),
      ],
    );
  }
}
