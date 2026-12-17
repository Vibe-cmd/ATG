import 'package:material_ui/material_ui.dart';

import '../../../core/models/emergency.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

IconData emergencyIcon(EmergencyKind kind) => switch (kind) {
  EmergencyKind.general => Icons.sos_rounded,
  EmergencyKind.ambulance => Icons.local_hospital_rounded,
  EmergencyKind.police => Icons.local_police_rounded,
  EmergencyKind.fire => Icons.local_fire_department_rounded,
  EmergencyKind.highwayHelpline => Icons.add_road_rounded,
  EmergencyKind.crash => Icons.car_crash_rounded,
};

/// A tile that calls one emergency number. Ambulance and the single emergency
/// number are red, the rest azure (DESIGN.md palette: red is for SOS).
class EmergencyTile extends StatelessWidget {
  const EmergencyTile({
    super.key,
    required this.number,
    required this.onCall,
    this.big = false,
  });

  final EmergencyNumber number;
  final VoidCallback onCall;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final urgent =
        number.kind == EmergencyKind.ambulance ||
        number.kind == EmergencyKind.general;
    final color = urgent ? AtgColors.red : AtgColors.azure;
    return GlassCard(
      radius: AtgRadii.card,
      padding: EdgeInsets.all(big ? 20 : 16),
      onTap: onCall,
      semanticLabel: 'Call ${number.label}, ${number.number}',
      child: big
          ? Row(
              children: [
                _Badge(kind: number.kind, color: color, size: 56),
                const SizedBox(width: 16),
                Expanded(child: _Text(number: number, big: true)),
                Icon(Icons.call_rounded, color: color),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Badge(kind: number.kind, color: color, size: 44),
                const SizedBox(height: 12),
                _Text(number: number, big: false),
              ],
            ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.kind, required this.color, required this.size});

  final EmergencyKind kind;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.34),
      color: color.withValues(alpha: 0.14),
    ),
    child: Icon(emergencyIcon(kind), color: color, size: size * 0.52),
  );
}

class _Text extends StatelessWidget {
  const _Text({required this.number, required this.big});

  final EmergencyNumber number;
  final bool big;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(number.number, style: AtgText.headline(big ? 34 : 26)),
      const SizedBox(height: 2),
      Text(
        number.label,
        style: AtgText.caption(size: 12.5),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );
}
