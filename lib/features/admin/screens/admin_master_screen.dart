import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/emergency.dart';
import '../../../core/models/fuel.dart';
import '../../../core/services/emergency_providers.dart';
import '../../../core/services/fuel_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;

/// `/a/master`: the fuel rates (demo values) and the emergency numbers. A
/// change is saved through an audited admin function and applies to the next
/// fuel order or the next time the Emergency screen opens.
class AdminMasterScreen extends ConsumerWidget {
  const AdminMasterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(fuelRatesProvider);
    final numbers = ref.watch(emergencyNumbersProvider);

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
                  const Spacer(),
                  const StatusChip(
                    label: 'Admin mode',
                    color: AtgColors.violet,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Master data', style: AtgText.headline(30)),
              const SizedBox(height: 6),
              Text(
                'Every change is logged. Orders already placed keep the price '
                'they were shown.',
                style: AtgText.caption(size: 14),
              ),
              const SizedBox(height: 18),
              Text('FUEL RATES (DEMO VALUES)', style: AtgText.label()),
              const SizedBox(height: 8),
              switch (rates) {
                AsyncData(:final value) => switch (value) {
                  Ok(:final value) => Column(
                    children: [
                      for (final r in value)
                        _RateRow(key: ValueKey(r.fuel), rate: r),
                    ],
                  ),
                  Err(:final failure) => ErrorCard(
                    message: failure.message,
                    onRetry: () => ref.invalidate(fuelRatesProvider),
                  ),
                },
                AsyncError() => ErrorCard(
                  message: 'We could not load the fuel rates.',
                  onRetry: () => ref.invalidate(fuelRatesProvider),
                ),
                _ => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                ),
              },
              const SizedBox(height: 22),
              Text('EMERGENCY NUMBERS', style: AtgText.label()),
              const SizedBox(height: 4),
              Text(
                'Check these for Maharashtra before the demo. In the demo '
                'profile no number is ever dialled.',
                style: AtgText.caption(size: 12.5),
              ),
              const SizedBox(height: 8),
              switch (numbers) {
                AsyncData(:final value) => Column(
                  children: [
                    for (final n in value)
                      _NumberRow(key: ValueKey(n.kind), entry: n),
                  ],
                ),
                AsyncError() => ErrorCard(
                  message: 'We could not load the emergency numbers.',
                  onRetry: () => ref.invalidate(emergencyNumbersProvider),
                ),
                _ => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                ),
              },
            ],
          ),
        ),
      ),
    );
  }
}

/// A line of text that says what happened to the last save.
class _SaveNote extends StatelessWidget {
  const _SaveNote({required this.saved, required this.error});

  final bool saved;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Text(
        error!,
        style: AtgText.body(size: 12.5, color: AtgColors.red),
      );
    }
    if (saved) {
      return Semantics(
        liveRegion: true,
        child: Text(
          'Saved.',
          style: AtgText.body(size: 12.5, color: AtgColors.ok),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _RateRow extends ConsumerStatefulWidget {
  const _RateRow({super.key, required this.rate});

  final FuelRate rate;

  @override
  ConsumerState<_RateRow> createState() => _RateRowState();
}

class _RateRowState extends ConsumerState<_RateRow> {
  late final _price = TextEditingController(
    text: widget.rate.pricePerLitre.toStringAsFixed(2),
  );
  late final _fee = TextEditingController(
    text: widget.rate.deliveryFee.toStringAsFixed(2),
  );
  bool _busy = false;
  bool _saved = false;
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    _fee.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final price = double.tryParse(_price.text.trim());
    final fee = double.tryParse(_fee.text.trim());
    if (price == null || price <= 0 || price > 500) {
      setState(() {
        _saved = false;
        _error = 'The price per litre is more than 0 and at most 500.';
      });
      return;
    }
    if (fee == null || fee < 0 || fee > 1000) {
      setState(() {
        _saved = false;
        _error = 'The delivery fee is 0 to 1000.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    final result = await ref
        .read(fuelRepositoryProvider)
        .setRate(widget.rate.fuel, pricePerLitre: price, deliveryFee: fee);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = result is Ok;
      _error = result.failureOrNull?.message;
    });
    if (result is Ok) ref.invalidate(fuelRatesProvider);
  }

  @override
  Widget build(BuildContext context) {
    const decimal = TextInputType.numberWithOptions(decimal: true);
    final formatters = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: AtgRadii.cardLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.rate.fuel.label, style: AtgText.title(size: 18)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _price,
                    keyboardType: decimal,
                    inputFormatters: formatters,
                    decoration: const InputDecoration(
                      labelText: 'Price per litre (₹)',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _fee,
                    keyboardType: decimal,
                    inputFormatters: formatters,
                    decoration: const InputDecoration(
                      labelText: 'Delivery fee (₹)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                GlassPill(
                  label: _busy ? 'Saving…' : 'Save',
                  icon: Icons.check_rounded,
                  onTap: _busy ? null : _save,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SaveNote(saved: _saved, error: _error),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberRow extends ConsumerStatefulWidget {
  const _NumberRow({super.key, required this.entry});

  final EmergencyNumber entry;

  @override
  ConsumerState<_NumberRow> createState() => _NumberRowState();
}

class _NumberRowState extends ConsumerState<_NumberRow> {
  late final _label = TextEditingController(text: widget.entry.label);
  late final _number = TextEditingController(text: widget.entry.number);
  bool _busy = false;
  bool _saved = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final label = _label.text.trim();
    final number = _number.text.trim();
    if (label.isEmpty || label.length > 60) {
      setState(() {
        _saved = false;
        _error = 'The name is 1 to 60 characters.';
      });
      return;
    }
    if (!RegExp(r'^[0-9]{3,5}$').hasMatch(number)) {
      setState(() {
        _saved = false;
        _error = 'A number is 3 to 5 digits.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    final result = await ref
        .read(emergencyRepositoryProvider)
        .setNumber(widget.entry.kind, label: label, number: number);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = result is Ok;
      _error = result.failureOrNull?.message;
    });
    if (result is Ok) ref.invalidate(emergencyNumbersProvider);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: AtgRadii.cardLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.entry.kind.label, style: AtgText.title(size: 17)),
            const SizedBox(height: 10),
            TextField(
              controller: _label,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Name on the tile'),
            ),
            TextField(
              controller: _number,
              keyboardType: TextInputType.number,
              maxLength: 5,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Number'),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                GlassPill(
                  label: _busy ? 'Saving…' : 'Save',
                  icon: Icons.check_rounded,
                  onTap: _busy ? null : _save,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SaveNote(saved: _saved, error: _error),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
