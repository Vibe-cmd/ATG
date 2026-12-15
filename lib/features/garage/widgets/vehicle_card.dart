import 'package:material_ui/material_ui.dart';

import '../../../core/models/vehicle.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/expiry.dart';
import '../../../core/widgets/glass/glass.dart';
import 'expiry_chip.dart';

IconData vehicleIcon(VehicleKind kind) => switch (kind) {
  VehicleKind.bike => Icons.two_wheeler_rounded,
  VehicleKind.suv => Icons.airport_shuttle_rounded,
  VehicleKind.ev => Icons.electric_car_rounded,
  VehicleKind.car => Icons.directions_car_rounded,
};

/// A vehicle in the garage list, with its glovebox chips.
class VehicleCard extends StatelessWidget {
  const VehicleCard({
    super.key,
    required this.vehicle,
    required this.onTap,
    this.onMakeDefault,
  });

  final Vehicle vehicle;
  final VoidCallback onTap;

  /// Null for the default vehicle (nothing to do) or while busy.
  final VoidCallback? onMakeDefault;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: AtgRadii.cardSm,
      onTap: onTap,
      semanticLabel:
          '${vehicle.headline}. ${vehicle.fuel.label}. '
          '${vehicle.isDefault ? 'Default vehicle. ' : ''}Opens details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AtgColors.azure, AtgColors.azureLight],
                  ),
                ),
                child: Icon(
                  vehicleIcon(vehicle.kind),
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.headline,
                      style: AtgText.title(size: 16),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${vehicle.make} · ${vehicle.fuel.label}'
                      '${vehicle.year == null ? '' : ' · ${vehicle.year}'}',
                      style: AtgText.caption(size: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (vehicle.isDefault)
                const StatusChip(label: 'Default', dot: true)
              else if (onMakeDefault != null)
                GlassPill(
                  label: 'Make default',
                  onTap: onMakeDefault,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ExpiryChip(name: 'Insurance', date: vehicle.insuranceExpiry),
              ExpiryChip(name: 'PUC', date: vehicle.pucExpiry),
              ExpiryChip(
                name: 'Service',
                date: vehicle.serviceDueDate,
                kind: ExpiryKind.due,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
