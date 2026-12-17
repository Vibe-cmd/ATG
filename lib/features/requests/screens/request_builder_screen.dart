import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/request_models.dart';
import '../../../core/models/vehicle.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/crash_providers.dart';
import '../../../core/services/garage_providers.dart';
import '../../../core/services/document_image_source.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/media_service.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../domain/price_estimator.dart';
import '../widgets/attach_media_card.dart';

const _builderProblems = <Problem>[
  Problem.wontStart,
  Problem.flatTyre,
  Problem.deadBattery,
  Problem.engineTrouble,
  Problem.outOfFuel,
  Problem.accident,
  Problem.lockout,
  Problem.warningLight,
  Problem.other,
];

/// `/request/new`: what is wrong, which vehicle, where, and the price range.
///
/// Query parameters:
/// - `sos=1`: the SOS hold from Home. No questions: it broadcasts at once with
///   the default vehicle and the current position.
/// - `mechanic` and `name`: a booking aimed at one mechanic chosen on the map.
/// - `problem`: a problem already chosen on the map.
/// - `extra` (a map): the chatbot's triage note. It chooses the problem and is
///   shown as chips before the request is sent.
class RequestBuilderScreen extends ConsumerStatefulWidget {
  const RequestBuilderScreen({
    super.key,
    this.sos = false,
    this.mechanicId,
    this.mechanicName,
    this.problem,
    this.triage = const {},
  });

  /// The assistant's triage note (`likely_cause`, `symptoms`, `problem`), sent
  /// with the request so the mechanic sees it as chips.
  final Map<String, dynamic> triage;

  final bool sos;
  final String? mechanicId;
  final String? mechanicName;
  final Problem? problem;

  @override
  ConsumerState<RequestBuilderScreen> createState() =>
      _RequestBuilderScreenState();
}

class _RequestBuilderScreenState extends ConsumerState<RequestBuilderScreen> {
  final _description = TextEditingController();
  Problem? _problem;
  String? _vehicleId;
  bool _sending = false;
  String? _error;
  bool _autoStarted = false;
  PickedImage? _photo;
  RecordedAudio? _voice;

  bool get _targeted => widget.mechanicId != null;

  @override
  void initState() {
    super.initState();
    _problem = widget.problem ?? Problem.tryParse(widget.triage['problem']);
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Vehicle? _chosenVehicle(List<Vehicle> garage) {
    for (final v in garage) {
      if (v.id == _vehicleId) return v;
    }
    return ref.read(defaultVehicleProvider);
  }

  Future<void> _submit({required bool sos}) async {
    final location = ref.read(locationProvider);
    final garage = ref.read(garageProvider).value ?? const <Vehicle>[];
    final vehicle = _chosenVehicle(garage);
    final problem = sos ? (_problem ?? Problem.other) : _problem;
    if (problem == null) {
      setState(() => _error = 'Pick what is wrong first.');
      return;
    }
    if (!location.isReady) {
      setState(
        () => _error =
            'We cannot see where you are yet. Turn location on and try again.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final price = estimatePrice(problem, vehicleKind: vehicle?.kind);
    final result = await ref
        .read(requestRepositoryProvider)
        .create(
          NewRequest(
            kind: _targeted ? RequestKind.booking : RequestKind.sos,
            problem: problem,
            position: location.position,
            vehicleId: vehicle?.id,
            description: sos ? null : _description.text,
            // The locality only: mechanics see it on the approximate card.
            addressText: location.areaText,
            triage: widget.triage,
            estMin: price.min,
            estMax: price.max,
            targetMechanicId: widget.mechanicId,
          ),
        );
    if (!mounted) return;
    switch (result) {
      case Ok(:final value):
        // A normal SOS also tells the trusted contact, when asked to.
        if (sos) unawaited(_alertContact(problem));
        await _attachMedia(value);
        if (!mounted) return;
        context.pushReplacement(AppRoutes.request(value));
      case Err(:final failure):
        setState(() {
          _sending = false;
          _error = failure.message;
        });
    }
  }

  /// Texts the trusted contact (a row in the simulated inbox) after an SOS.
  /// Never blocks or fails the request.
  Future<void> _alertContact(Problem problem) async {
    // Everything is read before the first await: the screen is replaced by the
    // request page right after, and a disposed `ref` cannot be read.
    final settingsLoaded = ref.read(crashSettingsProvider.future);
    final ctx = ref.read(alertContextProvider);
    final service = ref.read(crashAlertServiceProvider);
    if (ctx == null) return;
    final settings = await settingsLoaded;
    await service.onManualSos(settings, ctx, problem: problem.label);
  }

  /// Uploads the photo and voice note for the request just made. The request
  /// stands either way; a failure is said out loud rather than swallowed.
  Future<void> _attachMedia(String requestId) async {
    if (_photo == null && _voice == null) return;
    final userId = ref.read(sessionUserIdProvider).value;
    if (userId == null) return;
    final result = await ref
        .read(requestMediaRepositoryProvider)
        .upload(
          userId: userId,
          requestId: requestId,
          photo: _photo,
          voice: _voice,
        );
    if (!mounted) return;
    if (result case Err(:final failure)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Your request was sent, but the photo or voice note was not: '
            '${failure.message}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // An open request takes you back to it instead of making a second one.
    final active = ref.watch(activeRequestProvider);
    final open = active.value;
    if (open != null && !_sending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pushReplacement(AppRoutes.request(open.id));
      });
      return const _Loading(label: 'Opening your request…');
    }

    if (widget.sos) {
      // Wait until we know there is no open request, then send once.
      if (!_autoStarted && !active.isLoading) {
        _autoStarted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _submit(sos: true);
        });
      }
      return _Loading(
        label: 'Sending your SOS…',
        error: _error,
        onRetry: _sending ? null : () => _submit(sos: true),
      );
    }

    final garage = ref.watch(garageProvider).value ?? const <Vehicle>[];
    final vehicle = _chosenVehicle(garage);
    final location = ref.watch(locationProvider);
    final price = _problem == null
        ? null
        : estimatePrice(_problem!, vehicleKind: vehicle?.kind);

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
              Text(
                _targeted
                    ? 'Request ${widget.mechanicName ?? 'the mechanic'}'
                    : 'Find a mechanic',
                style: AtgText.headline(30),
              ),
              const SizedBox(height: 6),
              Text(
                _targeted
                    ? 'Only ${widget.mechanicName ?? 'this mechanic'} sees this '
                          'request. Your exact location and number stay hidden '
                          'until they accept.'
                    : 'Nearby verified mechanics see this. Your exact location '
                          'and number stay hidden until one accepts.',
                style: AtgText.caption(size: 13.5),
              ),
              if (triageChipsFrom(widget.triage).isNotEmpty) ...[
                const _Label('From the assistant'),
                Wrap(
                  key: const ValueKey('builder-triage-chips'),
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final chip in triageChipsFrom(widget.triage))
                      StatusChip(label: chip, color: AtgColors.azure),
                  ],
                ),
              ],
              const _Label('What is wrong?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in _builderProblems)
                    QuickReplyChip(
                      label: p.label,
                      selected: _problem == p,
                      onTap: () => setState(() => _problem = p),
                    ),
                ],
              ),
              const _Label('Tell them more (optional)'),
              TextField(
                controller: _description,
                maxLength: 300,
                maxLines: 3,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'For example: clicking sound, no lights',
                ),
              ),
              const SizedBox(height: 14),
              AttachMediaCard(
                photo: _photo,
                voice: _voice,
                enabled: !_sending,
                onPhoto: (p) => setState(() => _photo = p),
                onVoice: (v) => setState(() => _voice = v),
              ),
              const _Label('Vehicle'),
              if (garage.isEmpty)
                GlassCard(
                  child: Text(
                    'No vehicle saved yet. You can still send the request; '
                    'add one in your garage for next time.',
                    style: AtgText.caption(size: 13),
                  ),
                )
              else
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
              const _Label('Where you are'),
              GlassPill(
                label: location.areaText,
                icon: Icons.place_rounded,
                color: location.isReady ? AtgColors.ink : AtgColors.red,
                iconColor: location.isReady ? AtgColors.azure : AtgColors.red,
              ),
              const SizedBox(height: 18),
              if (price != null)
                GlassCard(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.payments_rounded,
                        color: AtgColors.azure,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ESTIMATE', style: AtgText.label()),
                            Text(price.label, style: AtgText.title(size: 22)),
                          ],
                        ),
                      ),
                      Flexible(
                        child: Text(
                          'A guide only. The mechanic confirms the price.',
                          style: AtgText.caption(size: 11.5),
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
                label: _targeted
                    ? 'Send request to ${widget.mechanicName ?? 'the mechanic'}'
                    : 'Find a mechanic',
                icon: Icons.send_rounded,
                loading: _sending,
                onPressed: _problem == null || _sending
                    ? null
                    : () => _submit(sos: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(text.toUpperCase(), style: AtgText.label()),
  );
}

class _Loading extends StatelessWidget {
  const _Loading({required this.label, this.error, this.onRetry});

  final String label;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: error == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: AtgColors.azure),
                        const SizedBox(height: 16),
                        Text(label, style: AtgText.title(size: 18)),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ErrorCard(message: error!, onRetry: onRetry),
                        const SizedBox(height: 14),
                        GlassPill(
                          label: 'Back',
                          icon: Icons.arrow_back_rounded,
                          onTap: () => context.canPop()
                              ? context.pop()
                              : context.go('/'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
