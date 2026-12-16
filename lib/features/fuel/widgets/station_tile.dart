import 'package:material_ui/material_ui.dart';

import '../../../core/models/place.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/live_job_text.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/places_map.dart' show iconOfPlace;

/// One row of the stations list: name, distance, what it sells, and a route.
class StationTile extends StatelessWidget {
  const StationTile({
    super.key,
    required this.hit,
    required this.selected,
    required this.onSelect,
  });

  final PlaceHit hit;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final p = hit.place;
    final fuels = [
      for (final f in FuelOption.values)
        if (p.sells(f)) f.label,
    ];
    return GlassCard(
      radius: AtgRadii.cardSm,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onSelect,
      semanticLabel:
          '${p.name}, ${distanceLabel(hit.distanceKm)} away. Shows the route.',
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: (selected ? AtgColors.azure : AtgColors.sky),
            ),
            child: Icon(
              iconOfPlace(p.kind),
              color: selected ? Colors.white : AtgColors.azure,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  style: AtgText.title(size: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    distanceLabel(hit.distanceKm),
                    if (p.brand != null) p.brand!,
                    if (fuels.isNotEmpty) fuels.join(' · '),
                  ].join(' · '),
                  style: AtgText.caption(size: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            selected ? Icons.check_circle_rounded : Icons.directions_rounded,
            color: selected ? AtgColors.ok : AtgColors.azure,
            size: 22,
          ),
        ],
      ),
    );
  }
}
