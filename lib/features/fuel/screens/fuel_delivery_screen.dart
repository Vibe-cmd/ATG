import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/fuel.dart';
import '../../../core/models/place.dart' show FuelOption;
import '../../../core/models/vehicle.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/fuel_providers.dart';
import '../../../core/services/garage_providers.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;

/// `/fuel/delivery`: order 2, 5 or 10 litres of petrol or diesel to where you
/// are. The price is litres at the rate plus a delivery fee, both DEMO values
/// set by an admin; the server works out the same sum when it takes the order.
/// `?fuel=petrol|diesel` starts on a fuel (the chatbot does this).
class FuelDeliveryScreen extends ConsumerStatefulWidget {
  const FuelDeliveryScreen({super.key, this.initial});

  final FuelOption? initial;

  @override
  ConsumerState<FuelDeliveryScreen> createState() => _FuelDeliveryScreenState();
}

class _FuelDeliveryScreenState extends ConsumerState<FuelDeliveryScreen> {
  late FuelOption _fuel = deliverableFuels.contains(widget.initial)
      ? widget.initial!
      : FuelOption.petrol;
  int _litres = 5;
  String? _vehicleId;
  bool _sending = false;
  String? _error;

  Vehicle? _chosenVehicle(List<Vehicle> garage) {
    for (final v in garage) {
      if (v.id == _vehicleId) return v;
    }
    return ref.read(defaultVehicleProvider);
  }

  Future<void> _order() async {
    final location = ref.read(locationProvider);
    if (!location.isReady) {
      setState(
        () => _error =
            'We cannot see where you are yet. Turn location on and try again.',
      );
      return;
    }
    final garage = ref.read(garageProvider).value ?? const <Vehicle>[];
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .createFuel(
          NewFuelRequest(
            fuel: _fuel,
            litres: _litres,
            position: location.position,
            vehicleId: _chosenVehicle(garage)?.id,
            // The locality only: mechanics see it on the approximate card.
            addressText: location.areaText,
            triage: const {'problem': 'out_of_fuel', 'source': 'fuel_screen'},
          ),
        );
    if (!mounted) return;
    switch (result) {
      case Ok(:final value):
        context.pushReplacement(AppRoutes.request(value));
      case Err(:final failure):
        setState(() {
          _sending = false;
          _error = failure.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    // An open request takes you back to it instead of making a second one.
    final open = ref.watch(activeRequestProvider).value;
    if (open != null && !_sending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pushReplacement(AppRoutes.request(open.id));
      });
      return const Scaffold(
        body: OrbBackground(child: Center(child: CircularProgressIndicator())),
      );
    }

    final garage = ref.watch(garageProvider).value ?? const <Vehicle>[];
    final vehicle = _chosenVehicle(garage);
    final location = ref.watch(locationProvider);
    final rates = ref.watch(fuelRatesProvider);
    FuelRate? rate;
    for (final r in rates.value?.valueOrNull ?? const <FuelRate>[]) {
      if (r.fuel == _fuel) rate = r;
    }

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
              const SizedBox(height: 18),
              Text('Fuel delivery', style: AtgText.headline(32)),
              const SizedBox(height: 6),
              Text(
                'A verified mechanic who delivers fuel brings it to you. The '
                'price is fixed before you order.',
                style: AtgText.caption(size: 13.5),
              ),
              const _Label('Fuel'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in deliverableFuels)
                    QuickReplyChip(
                      label: f.label,
                      selected: f == _fuel,
                      onTap: () => setState(() => _fuel = f),
                    ),
                ],
              ),
              const _Label('How much'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in fuelLitreChoices)
                    QuickReplyChip(
                      label: '$l L',
                      selected: l == _litres,
                      onTap: () => setState(() => _litres = l),
                    ),
                ],
              ),
              if (garage.length > 1) ...[
                const _Label('Vehicle'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final v in garage)
                      QuickReplyChip(
                        label: '${v.make} ${v.model}',
                        selected: v.id == vehicle?.id,
                        onTap: () => setState(() => _vehicleId = v.id),
                      ),
                  ],
                ),
              ],
              const _Label('Where you are'),
              GlassPill(
                label: location.areaText,
                icon: Icons.place_rounded,
                color: location.isReady ? AtgColors.ink : AtgColors.red,
                iconColor: location.isReady ? AtgColors.azure : AtgColors.red,
              ),
              const SizedBox(height: 18),
              if (rates.isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                )
              else if (rate == null)
                ErrorCard(
                  message:
                      rates.value?.failureOrNull?.message ??
                      'There is no rate for that fuel yet.',
                  onRetry: () => ref.invalidate(fuelRatesProvider),
                )
              else
                _PriceCard(rate: rate, litres: _litres),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorCard(message: _error!),
              ],
              const SizedBox(height: 18),
              PrimaryCta(
                label: rate == null
                    ? 'Order fuel'
                    : 'Order $_litres L of ${_fuel.label.toLowerCase()} · '
                          '${rupeeText(rate.total(_litres))}',
                icon: Icons.local_gas_station_rounded,
                loading: _sending,
                onPressed: rate == null || _sending ? null : _order,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The breakdown the client agrees to: litres at the rate, the fee, the total.
class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.rate, required this.litres});

  final FuelRate rate;
  final int litres;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const ValueKey('fuel-price-card'),
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('PRICE', style: AtgText.label())),
              const StatusChip(label: 'Demo rates', color: AtgColors.azure),
            ],
          ),
          const SizedBox(height: 10),
          _Line(
            '$litres L × ${rupeeText(rate.pricePerLitre)} per litre',
            rupeeText(rate.fuelCost(litres)),
          ),
          const SizedBox(height: 6),
          _Line('Delivery fee', rupeeText(rate.deliveryFee)),
          const Divider(height: 22),
          _Line('Total', rupeeText(rate.total(litres)), strong: true),
          const SizedBox(height: 8),
          Text(
            'Rates are demo values for this project, not real pump prices. '
            'You pay in the app once the fuel is delivered.',
            style: AtgText.caption(size: 11.5),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong ? AtgText.title(size: 18) : AtgText.body(size: 14);
    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(text.toUpperCase(), style: AtgText.label()),
  );
}
