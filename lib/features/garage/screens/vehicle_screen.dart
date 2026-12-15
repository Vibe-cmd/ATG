import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/vehicle.dart';
import '../../../core/services/garage_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/expiry.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../widgets/date_field.dart';

/// `/garage/vehicle/:id`: add a vehicle (`id` is `new`) or edit one, including
/// its glovebox dates. Editing also offers "Make default" and delete.
class VehicleScreen extends ConsumerWidget {
  const VehicleScreen({super.key, required this.vehicleId});

  final String vehicleId;

  bool get isNew => vehicleId == 'new';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final garage = ref.watch(garageProvider);
    Vehicle? existing;
    if (!isNew) {
      for (final v in garage.value ?? const <Vehicle>[]) {
        if (v.id == vehicleId) existing = v;
      }
    }

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: !isNew && existing == null
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: garage.isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: AtgColors.azure,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GlassPill(
                              label: 'Back',
                              icon: Icons.arrow_back_rounded,
                              onTap: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/'),
                            ),
                            const SizedBox(height: 20),
                            const ErrorCard(
                              message:
                                  'That vehicle is no longer in your garage.',
                            ),
                          ],
                        ),
                )
              : _VehicleForm(key: ValueKey(vehicleId), existing: existing),
        ),
      ),
    );
  }
}

class _VehicleForm extends ConsumerStatefulWidget {
  const _VehicleForm({super.key, this.existing});

  final Vehicle? existing;

  @override
  ConsumerState<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<_VehicleForm> {
  final _form = GlobalKey<FormState>();
  late final Vehicle? _v = widget.existing;
  late final _make = TextEditingController(text: _v?.make ?? '');
  late final _model = TextEditingController(text: _v?.model ?? '');
  late final _year = TextEditingController(text: _v?.year?.toString() ?? '');
  late final _reg = TextEditingController(text: _v?.regNumber ?? '');
  late final _color = TextEditingController(text: _v?.color ?? '');
  late VehicleKind _kind = _v?.kind ?? VehicleKind.car;
  late FuelType _fuel = _v?.fuel ?? FuelType.petrol;
  late DateTime? _insurance = _v?.insuranceExpiry;
  late DateTime? _puc = _v?.pucExpiry;
  late DateTime? _service = _v?.serviceDueDate;
  bool _saving = false;
  String? _error;

  bool get _isNew => _v == null;

  @override
  void dispose() {
    for (final c in [_make, _model, _year, _reg, _color]) {
      c.dispose();
    }
    super.dispose();
  }

  VehicleDraft _draft() => VehicleDraft(
    kind: _kind,
    make: _make.text,
    model: _model.text,
    year: int.tryParse(_year.text.trim()),
    fuel: _fuel,
    regNumber: _reg.text,
    color: _color.text,
    insuranceExpiry: _insurance,
    pucExpiry: _puc,
    serviceDueDate: _service,
  );

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final garage = ref.read(garageProvider.notifier);
    final result = _isNew
        ? await garage.add(_draft())
        : await garage.edit(_v!.id, _draft());
    if (!mounted) return;
    result.when(
      ok: (_) => context.canPop() ? context.pop() : context.go('/garage'),
      err: (f) => setState(() {
        _saving = false;
        _error = f.message;
      }),
    );
  }

  Future<void> _makeDefault() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(garageProvider.notifier).makeDefault(_v!.id);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = result.failureOrNull?.message;
    });
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this vehicle?'),
        content: Text('${_v!.headline} will be removed from your garage.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove', style: TextStyle(color: AtgColors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(garageProvider.notifier).remove(_v!.id);
    if (!mounted) return;
    result.when(
      ok: (_) => context.canPop() ? context.pop() : context.go('/garage'),
      err: (f) => setState(() {
        _saving = false;
        _error = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    // Keep the default flag live: "Make default" disappears once it is set.
    final current = _isNew
        ? null
        : ref
              .watch(garageProvider)
              .value
              ?.where((v) => v.id == _v!.id)
              .firstOrNull;
    final isDefault = current?.isDefault ?? _v?.isDefault ?? false;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Row(
          children: [
            GlassPill(
              label: 'Back',
              icon: Icons.arrow_back_rounded,
              onTap: () => context.canPop() ? context.pop() : context.go('/'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          _isNew ? 'Add a vehicle' : 'Edit vehicle',
          style: AtgText.headline(32),
        ),
        const SizedBox(height: 6),
        Text(
          'Dates are optional. You will see how many days are left.',
          style: AtgText.caption(size: 14),
        ),
        const SizedBox(height: 18),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TYPE', style: AtgText.label()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final k in VehicleKind.values)
                          QuickReplyChip(
                            label: k.label,
                            selected: _kind == k,
                            onTap: () => setState(() => _kind = k),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _make,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Make',
                        hintText: 'Maruti Suzuki',
                      ),
                      validator: Validators.required('the make'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _model,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Model',
                        hintText: 'Swift',
                      ),
                      validator: Validators.required('the model'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _reg,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[A-Za-z0-9 \-]'),
                        ),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Registration number',
                        hintText: 'MH12 AB 4521',
                      ),
                      validator: Validators.regNumber,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _year,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Year',
                              hintText: '2019',
                            ),
                            validator: Validators.year(now),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _color,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Colour',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text('FUEL', style: AtgText.label()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in FuelType.values)
                          QuickReplyChip(
                            label: f.label,
                            selected: _fuel == f,
                            onTap: () => setState(() => _fuel = f),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text('Glovebox', style: AtgText.title(size: 18)),
              const SizedBox(height: 10),
              GlassCard(
                child: Column(
                  children: [
                    DateField(
                      label: 'Insurance expiry',
                      value: _insurance,
                      now: now,
                      onChanged: (d) => setState(() => _insurance = d),
                    ),
                    const SizedBox(height: 12),
                    DateField(
                      label: 'PUC expiry',
                      value: _puc,
                      now: now,
                      onChanged: (d) => setState(() => _puc = d),
                    ),
                    const SizedBox(height: 12),
                    DateField(
                      label: 'Next service due',
                      value: _service,
                      kind: ExpiryKind.due,
                      now: now,
                      onChanged: (d) => setState(() => _service = d),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          ErrorCard(message: _error!),
        ],
        const SizedBox(height: 18),
        PrimaryCta(
          label: _isNew ? 'Save vehicle' : 'Save changes',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _save,
        ),
        if (!_isNew) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!isDefault)
                GlassPill(
                  label: 'Make default',
                  icon: Icons.star_rounded,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 13,
                  ),
                  onTap: _saving ? null : _makeDefault,
                )
              else
                const StatusChip(label: 'Default vehicle', dot: true),
              GlassPill(
                label: 'Remove',
                icon: Icons.delete_outline_rounded,
                iconColor: AtgColors.red,
                color: AtgColors.red,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 13,
                ),
                onTap: _saving ? null : _delete,
              ),
            ],
          ),
        ],
      ],
    );
  }
}
