import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/data/pune_areas.dart';
import '../../../core/models/app_role.dart';
import '../../../core/models/mechanic.dart';
import '../../../core/models/vehicle.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/document_image_source.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/verification_widgets.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;

/// `/m/onboarding`: the mechanic registration wizard. Four steps: workshop,
/// skills and radius, documents, selfie and review. Also used to fix and
/// resubmit after a rejection.
class MechanicOnboardingScreen extends ConsumerWidget {
  const MechanicOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mechanic = ref.watch(mechanicProvider);
    final docs = ref.watch(myDocumentsProvider);

    Widget body;
    if (mechanic.isLoading || docs.isLoading) {
      body = const Center(
        child: CircularProgressIndicator(color: AtgColors.azure),
      );
    } else if (mechanic.hasError || docs.hasError) {
      body = ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: GlassPill(
              label: 'Back',
              icon: Icons.arrow_back_rounded,
              onTap: () => context.canPop() ? context.pop() : context.go('/'),
            ),
          ),
          const SizedBox(height: 20),
          ErrorCard(
            message: 'Could not load your application.',
            onRetry: () {
              ref.invalidate(mechanicProvider);
              ref.invalidate(myDocumentsProvider);
            },
          ),
        ],
      );
    } else {
      final m = mechanic.value;
      final locked =
          m != null &&
          (m.verification == Verification.approved ||
              m.verification == Verification.suspended);
      body = locked
          ? _Locked(mechanic: m)
          : _Wizard(
              key: ValueKey(m?.userId ?? 'new'),
              existing: m,
              existingDocs: docs.value ?? const [],
            );
    }

    return Scaffold(
      body: OrbBackground(child: SafeArea(child: body)),
    );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.mechanic});

  final MechanicProfile mechanic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassPill(
            label: 'Back',
            icon: Icons.arrow_back_rounded,
            onTap: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          const SizedBox(height: 20),
          Text('Already registered', style: AtgText.headline(30)),
          const SizedBox(height: 8),
          Text(
            mechanic.verification == Verification.approved
                ? 'You are a verified mechanic. Your details are locked.'
                : 'Your account is suspended, so the application cannot be '
                      'changed.',
            style: AtgText.caption(size: 14),
          ),
        ],
      ),
    );
  }
}

class _Wizard extends ConsumerStatefulWidget {
  const _Wizard({
    super.key,
    required this.existing,
    required this.existingDocs,
  });

  final MechanicProfile? existing;
  final List<MechanicDocument> existingDocs;

  @override
  ConsumerState<_Wizard> createState() => _WizardState();
}

class _WizardState extends ConsumerState<_Wizard> {
  static const _steps = ['Workshop', 'Skills', 'Documents', 'Selfie'];

  final _detailsForm = GlobalKey<FormState>();
  late final MechanicProfile? _m = widget.existing;
  late final _name = TextEditingController(text: _m?.workshopName ?? '');
  late final _address = TextEditingController(text: _m?.address ?? '');
  late final _experience = TextEditingController(
    text: _m == null ? '' : '${_m.experienceYears}',
  );
  late String _area =
      _m?.area ?? nearestPuneArea(ref.read(locationProvider).position).name;
  late final Set<VehicleKind> _kinds = {
    ...(_m?.vehicleKinds.isNotEmpty ?? false
        ? _m!.vehicleKinds
        : const [VehicleKind.car, VehicleKind.bike]),
  };
  late final Set<String> _specs = {...?_m?.specialitySlugs};
  late double _radius = _m?.serviceRadiusKm ?? 5;
  late bool _fuel = _m?.offersFuelDelivery ?? false;
  final Map<DocType, PickedImage> _images = {};

  int _step = 0;
  bool _showSkillError = false;
  bool _showDocError = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _experience.dispose();
    super.dispose();
  }

  MechanicDocument? _existingDoc(DocType t) {
    for (final d in widget.existingDocs) {
      if (d.docType == t) return d;
    }
    return null;
  }

  /// A required document is covered by a new pick, or by one already sent
  /// that was not rejected.
  bool _covered(DocType t) {
    if (_images.containsKey(t)) return true;
    final d = _existingDoc(t);
    return d != null && d.reviewStatus != ReviewStatus.rejected;
  }

  bool get _documentsOk =>
      _covered(DocType.govtId) && _covered(DocType.tradeCert);

  void _next() {
    FocusScope.of(context).unfocus();
    switch (_step) {
      case 0:
        if (!(_detailsForm.currentState?.validate() ?? false)) return;
        if (_kinds.isEmpty) {
          setState(() => _error = 'Choose at least one vehicle type.');
          return;
        }
      case 1:
        if (_specs.isEmpty) {
          setState(() => _showSkillError = true);
          return;
        }
      case 2:
        if (!_documentsOk) {
          setState(() => _showDocError = true);
          return;
        }
    }
    setState(() {
      _error = null;
      _step++;
    });
  }

  Future<void> _pick(DocType type) async {
    final source = ref.read(documentImageSourceProvider);
    var origin = source.origins.first;
    if (source.origins.length > 1) {
      final chosen = await showModalBottomSheet<ImageOrigin>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (context) => _OriginSheet(origins: source.origins, type: type),
      );
      if (chosen == null) return;
      origin = chosen;
    }
    try {
      final image = await source.pick(origin, selfie: type == DocType.selfie);
      if (image == null || !mounted) return;
      setState(() {
        _images[type] = image;
        _error = null;
        _showDocError = false;
      });
    } on Object {
      if (!mounted) return;
      setState(
        () => _error = 'We could not open that image. Please try another.',
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_covered(DocType.selfie)) {
      setState(() => _error = 'Please add a selfie so we can match your ID.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final application = MechanicApplication(
      workshopName: _name.text,
      address: _address.text,
      area: _area,
      experienceYears: int.parse(_experience.text.trim()),
      specialitySlugs: [
        for (final s in specialities)
          if (_specs.contains(s.slug)) s.slug,
      ],
      vehicleKinds: [
        for (final k in VehicleKind.values)
          if (_kinds.contains(k)) k,
      ],
      serviceRadiusKm: _radius,
      offersFuelDelivery: _fuel,
    );
    final result = await ref
        .read(mechanicProvider.notifier)
        .submit(application, _images);
    if (!mounted) return;
    if (result.failureOrNull != null) {
      setState(() {
        _submitting = false;
        _error = result.failureOrNull!.message;
      });
      return;
    }
    // The account now holds the mechanic role: enter Mechanic mode.
    if (ref.read(profileProvider).value?.activeRole != AppRole.mechanic) {
      await ref.read(profileProvider.notifier).switchRole(AppRole.mechanic);
    }
    if (!mounted) return;
    context.go(AppRoutes.mechanicDashboard);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Row(
          children: [
            GlassPill(
              label: _step == 0 ? 'Cancel' : 'Back',
              icon: Icons.arrow_back_rounded,
              onTap: _submitting
                  ? null
                  : () {
                      if (_step == 0) {
                        context.canPop() ? context.pop() : context.go('/');
                      } else {
                        setState(() {
                          _error = null;
                          _step--;
                        });
                      }
                    },
            ),
            const Spacer(),
            Text(
              'Step ${_step + 1} of ${_steps.length}',
              style: AtgText.caption(size: 13),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _StepBar(current: _step, total: _steps.length),
        const SizedBox(height: 20),
        Text(
          widget.existing == null
              ? 'Become a mechanic'
              : 'Update your application',
          style: AtgText.headline(30),
        ),
        const SizedBox(height: 6),
        Text(_stepHint, style: AtgText.caption(size: 14)),
        if (widget.existing?.verification == Verification.rejected &&
            widget.existing?.rejectReason != null) ...[
          const SizedBox(height: 14),
          ErrorCard(message: 'Last time: ${widget.existing!.rejectReason}'),
        ],
        const SizedBox(height: 18),
        switch (_step) {
          0 => _detailsStep(),
          1 => _skillsStep(),
          2 => _documentsStep(),
          _ => _selfieStep(),
        },
        if (_error != null) ...[
          const SizedBox(height: 14),
          ErrorCard(message: _error!),
        ],
        const SizedBox(height: 18),
        if (_step < _steps.length - 1)
          PrimaryCta(
            label: 'Next',
            icon: Icons.arrow_forward_rounded,
            onPressed: _next,
          )
        else
          PrimaryCta(
            label: widget.existing == null
                ? 'Send for review'
                : 'Resubmit for review',
            icon: Icons.send_rounded,
            loading: _submitting,
            onPressed: _submit,
          ),
      ],
    );
  }

  String get _stepHint => switch (_step) {
    0 => 'Tell customers who they are calling.',
    1 => 'What you fix, and how far you will travel.',
    2 => 'Clear photos help us verify you faster.',
    _ => 'A quick selfie, then check everything and send.',
  };

  // Step 1 -----------------------------------------------------------------
  Widget _detailsStep() {
    return GlassCard(
      child: Form(
        key: _detailsForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Workshop name',
                hintText: 'Shivaji Nagar Garage',
              ),
              validator: Validators.required('your workshop name', min: 2),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Address (optional)',
                hintText: 'Street or landmark',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _area,
              decoration: const InputDecoration(labelText: 'Area'),
              items: [
                for (final a in puneAreas)
                  DropdownMenuItem(value: a.name, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _area = v ?? _area),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _experience,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              decoration: const InputDecoration(
                labelText: 'Years of experience',
              ),
              validator: Validators.experienceYears,
            ),
            const SizedBox(height: 16),
            Text('VEHICLES YOU WORK ON', style: AtgText.label()),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in VehicleKind.values)
                  QuickReplyChip(
                    label: k.label,
                    selected: _kinds.contains(k),
                    onTap: () => setState(() {
                      _kinds.contains(k) ? _kinds.remove(k) : _kinds.add(k);
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Step 2 -----------------------------------------------------------------
  Widget _skillsStep() {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WHAT YOU FIX', style: AtgText.label()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in specialities)
                QuickReplyChip(
                  label: s.label,
                  selected: _specs.contains(s.slug),
                  onTap: () => setState(() {
                    _showSkillError = false;
                    _specs.contains(s.slug)
                        ? _specs.remove(s.slug)
                        : _specs.add(s.slug);
                  }),
                ),
            ],
          ),
          if (_showSkillError)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Choose at least one.',
                style: AtgText.caption(color: AtgColors.red),
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Text('SERVICE RADIUS', style: AtgText.label())),
              Text(
                '${_radius.toStringAsFixed(0)} km',
                style: AtgText.title(size: 16),
              ),
            ],
          ),
          Slider(
            value: _radius,
            min: 1,
            max: 25,
            divisions: 24,
            label: '${_radius.toStringAsFixed(0)} km',
            semanticFormatterCallback: (v) =>
                '${v.toStringAsFixed(0)} kilometres',
            onChanged: (v) => setState(() => _radius = v),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fuel delivery', style: AtgText.title(size: 15)),
                    Text(
                      'I can bring petrol or diesel to stranded drivers.',
                      style: AtgText.caption(size: 12),
                    ),
                  ],
                ),
              ),
              Switch(value: _fuel, onChanged: (v) => setState(() => _fuel = v)),
            ],
          ),
        ],
      ),
    );
  }

  // Step 3 -----------------------------------------------------------------
  Widget _documentsStep() {
    return Column(
      children: [
        _DocSlot(
          type: DocType.govtId,
          picked: _images[DocType.govtId],
          existing: _existingDoc(DocType.govtId),
          showMissing: _showDocError && !_covered(DocType.govtId),
          onPick: () => _pick(DocType.govtId),
        ),
        const SizedBox(height: 12),
        _DocSlot(
          type: DocType.tradeCert,
          picked: _images[DocType.tradeCert],
          existing: _existingDoc(DocType.tradeCert),
          showMissing: _showDocError && !_covered(DocType.tradeCert),
          onPick: () => _pick(DocType.tradeCert),
        ),
        const SizedBox(height: 12),
        _DocSlot(
          type: DocType.workshopLicence,
          picked: _images[DocType.workshopLicence],
          existing: _existingDoc(DocType.workshopLicence),
          showMissing: false,
          onPick: () => _pick(DocType.workshopLicence),
        ),
      ],
    );
  }

  // Step 4 -----------------------------------------------------------------
  Widget _selfieStep() {
    return Column(
      children: [
        _DocSlot(
          type: DocType.selfie,
          picked: _images[DocType.selfie],
          existing: _existingDoc(DocType.selfie),
          showMissing: false,
          onPick: () => _pick(DocType.selfie),
        ),
        const SizedBox(height: 14),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Check your details', style: AtgText.title(size: 16)),
              const SizedBox(height: 10),
              InfoLine(icon: Icons.build_rounded, text: _name.text.trim()),
              const SizedBox(height: 6),
              InfoLine(
                icon: Icons.place_rounded,
                text: '$_area · ${_radius.toStringAsFixed(0)} km radius',
              ),
              const SizedBox(height: 6),
              InfoLine(
                icon: Icons.handyman_rounded,
                text: [
                  for (final s in specialities)
                    if (_specs.contains(s.slug)) s.label,
                ].join(', '),
              ),
              const SizedBox(height: 6),
              InfoLine(
                icon: Icons.description_rounded,
                text:
                    '${_images.length} new '
                    '${_images.length == 1 ? 'document' : 'documents'} to send',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepBar extends StatelessWidget {
  const _StepBar({required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Step ${current + 1} of $total',
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < total; i++) ...[
              Expanded(
                child: AnimatedContainer(
                  duration: AtgDurations.quick,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: i <= current
                        ? AtgColors.azure
                        : AtgColors.azure.withValues(alpha: 0.18),
                  ),
                ),
              ),
              if (i < total - 1) const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );
  }
}

/// One document: a preview, its review state and an add or replace button.
class _DocSlot extends StatelessWidget {
  const _DocSlot({
    required this.type,
    required this.picked,
    required this.existing,
    required this.showMissing,
    required this.onPick,
  });

  final DocType type;
  final PickedImage? picked;
  final MechanicDocument? existing;
  final bool showMissing;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final rejected = existing?.reviewStatus == ReviewStatus.rejected;
    final hasAny = picked != null || existing != null;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  type.required ? type.label : '${type.label} (optional)',
                  style: AtgText.title(size: 16),
                ),
              ),
              if (picked != null)
                const StatusChip(label: 'Ready to send', color: AtgColors.azure)
              else if (existing != null)
                StatusChip(
                  label: existing!.reviewStatus.label,
                  color: reviewColor(existing!.reviewStatus),
                ),
            ],
          ),
          if (rejected && existing!.note != null && picked == null) ...[
            const SizedBox(height: 6),
            Text(
              existing!.note!,
              style: AtgText.caption(size: 12.5, color: AtgColors.red),
            ),
          ],
          if (picked != null) ...[
            const SizedBox(height: 10),
            DocumentPreview(url: null, bytes: picked!.bytes, height: 130),
          ],
          if (showMissing) ...[
            const SizedBox(height: 8),
            Text(
              'This is required.',
              style: AtgText.caption(color: AtgColors.red),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: GlassPill(
              label: hasAny ? 'Replace' : 'Add ${type.label.toLowerCase()}',
              icon: hasAny ? Icons.refresh_rounded : Icons.add_a_photo_rounded,
              onTap: onPick,
            ),
          ),
        ],
      ),
    );
  }
}

class _OriginSheet extends StatelessWidget {
  const _OriginSheet({required this.origins, required this.type});

  final List<ImageOrigin> origins;
  final DocType type;

  static String _label(ImageOrigin o) => switch (o) {
    ImageOrigin.gallery => 'Choose from gallery',
    ImageOrigin.camera => 'Take a photo',
    ImageOrigin.sample => 'Use a sample image',
  };

  static IconData _icon(ImageOrigin o) => switch (o) {
    ImageOrigin.gallery => Icons.photo_library_rounded,
    ImageOrigin.camera => Icons.photo_camera_rounded,
    ImageOrigin.sample => Icons.image_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: GlassCard(
          radius: AtgRadii.cardLg,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(type.label, style: AtgText.title(size: 20)),
              const SizedBox(height: 12),
              for (final o in origins)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassPill(
                    label: _label(o),
                    icon: _icon(o),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    onTap: () => Navigator.of(context).pop(o),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
