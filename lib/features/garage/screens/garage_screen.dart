import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/garage_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../widgets/vehicle_card.dart';

/// `/garage`: every saved vehicle with its glovebox chips.
class GarageScreen extends ConsumerStatefulWidget {
  const GarageScreen({super.key});

  @override
  ConsumerState<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends ConsumerState<GarageScreen> {
  String? _busyId;
  String? _error;

  Future<void> _makeDefault(String id) async {
    setState(() {
      _busyId = id;
      _error = null;
    });
    final result = await ref.read(garageProvider.notifier).makeDefault(id);
    if (!mounted) return;
    setState(() {
      _busyId = null;
      _error = result.failureOrNull?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final garage = ref.watch(garageProvider);
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Row(
                children: [
                  GlassPill(
                    label: 'Back',
                    icon: Icons.arrow_back_rounded,
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Your garage', style: AtgText.headline(32)),
              const SizedBox(height: 6),
              Text(
                'Keep your vehicles and their insurance, PUC and service dates '
                'in one place.',
                style: AtgText.caption(size: 14),
              ),
              const SizedBox(height: 18),
              if (_error != null) ...[
                ErrorCard(message: _error!),
                const SizedBox(height: 12),
              ],
              garage.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                ),
                error: (_, _) => ErrorCard(
                  message: 'Could not load your garage.',
                  onRetry: () => ref.invalidate(garageProvider),
                ),
                data: (vehicles) => vehicles.isEmpty
                    ? const _EmptyGarage()
                    : Column(
                        children: [
                          for (final v in vehicles)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: VehicleCard(
                                vehicle: v,
                                onTap: () =>
                                    context.push(AppRoutes.vehicle(v.id)),
                                onMakeDefault: _busyId == null && !v.isDefault
                                    ? () => _makeDefault(v.id)
                                    : null,
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              PrimaryCta(
                label: 'Add a vehicle',
                icon: Icons.add_rounded,
                onPressed: () => context.push(AppRoutes.vehicle('new')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyGarage extends StatelessWidget {
  const _EmptyGarage();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        children: [
          const Icon(Icons.garage_rounded, size: 40, color: AtgColors.azure),
          const SizedBox(height: 10),
          Text('No vehicles yet', style: AtgText.title(size: 18)),
          const SizedBox(height: 4),
          Text(
            'Add your vehicle so Home and your requests know what you drive.',
            textAlign: TextAlign.center,
            style: AtgText.caption(size: 13),
          ),
        ],
      ),
    );
  }
}
