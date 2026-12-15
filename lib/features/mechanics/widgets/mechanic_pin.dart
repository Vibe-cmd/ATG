import 'package:material_ui/material_ui.dart';

import '../../../core/models/nearby_mechanic.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

/// A mechanic on the map: their avatar on a pin. The selected pin grows and
/// gets an azure ring.
class MechanicPin extends StatelessWidget {
  const MechanicPin({
    super.key,
    required this.mechanic,
    required this.selected,
    required this.onTap,
  });

  final NearbyMechanic mechanic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${mechanic.fullName}, ${mechanic.workshopName}',
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: AtgDurations.quick,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? AtgColors.azure : Colors.transparent,
            ),
            child: AvatarBadge(
              name: mechanic.fullName,
              imageUrl: mechanic.photoUrl,
              online: true,
              size: selected ? 52 : 42,
            ),
          ),
        ),
      ),
    );
  }
}
