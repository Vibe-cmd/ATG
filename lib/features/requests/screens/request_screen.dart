import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/request_models.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/phone_mask.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../domain/escalation.dart';
import '../widgets/radar.dart';

/// Highway helpline offered when nobody answers (DESIGN.md section 2).
const _helplineNumber = '1033';

/// `/request/:id`: the client's view of one request. Searching (radar and
/// countdown), accepted (the mechanic), or finished.
class RequestScreen extends ConsumerWidget {
  const RequestScreen({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = ref.watch(requestByIdProvider(requestId));
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: request.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.all(20),
              child: ErrorCard(
                message: 'We could not load your request.',
                onRetry: () => ref.invalidate(requestByIdProvider(requestId)),
              ),
            ),
            data: (r) => r == null
                ? const _Gone()
                : switch (r.status) {
                    RequestStatus.searching => _Searching(request: r),
                    RequestStatus.cancelled ||
                    RequestStatus.expired => _Ended(request: r),
                    _ => _Accepted(request: r),
                  },
          ),
        ),
      ),
    );
  }
}

class _Gone extends StatelessWidget {
  const _Gone();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('We cannot find that request', style: AtgText.title(size: 20)),
        const SizedBox(height: 14),
        GlassPill(
          label: 'Home',
          icon: Icons.home_rounded,
          onTap: () => context.go('/'),
        ),
      ],
    ),
  );
}

class _Ended extends StatelessWidget {
  const _Ended({required this.request});

  final ServiceRequest request;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          request.status == RequestStatus.cancelled
              ? 'Request cancelled'
              : 'Request expired',
          style: AtgText.headline(30),
        ),
        const SizedBox(height: 8),
        Text(
          'You can send a new request whenever you need help.',
          style: AtgText.caption(size: 14),
        ),
        const SizedBox(height: 20),
        PrimaryCta(
          label: 'Back to home',
          icon: Icons.home_rounded,
          onPressed: () => context.go('/'),
        ),
      ],
    ),
  );
}

// Searching -------------------------------------------------------------------

class _Searching extends ConsumerStatefulWidget {
  const _Searching({required this.request});

  final ServiceRequest request;

  @override
  ConsumerState<_Searching> createState() => _SearchingState();
}

class _SearchingState extends ConsumerState<_Searching> {
  Timer? _tick;
  Duration _elapsed = Duration.zero;
  late int _sinceLevel;
  bool _escalating = false;
  bool _cancelling = false;
  String? _error;
  int? _lastNew;

  @override
  void initState() {
    super.initState();
    _sinceLevel = widget.request.escalationLevel;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void didUpdateWidget(_Searching old) {
    super.didUpdateWidget(old);
    if (widget.request.escalationLevel != _sinceLevel) {
      _sinceLevel = widget.request.escalationLevel;
      _elapsed = Duration.zero;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Duration get _remaining => escalationRemaining(
    elapsed: _elapsed,
    interval: ref.read(escalationIntervalProvider),
  );

  Future<void> _onTick() async {
    if (!mounted) return;
    final level = widget.request.escalationLevel;
    if (level >= 2) return;
    _elapsed += const Duration(seconds: 1);
    if (_remaining == Duration.zero && !_escalating) {
      _escalating = true;
      final result = await ref
          .read(requestRepositoryProvider)
          .escalate(widget.request.id);
      _escalating = false;
      if (!mounted) return;
      switch (result) {
        case Ok(:final value):
          _elapsed = Duration.zero;
          _sinceLevel = value.level;
          _lastNew = value.newCandidates;
          setState(() => _error = null);
        case Err(:final failure):
          // Try again after another interval; the radar keeps going.
          _elapsed = Duration.zero;
          setState(() => _error = failure.message);
      }
    } else {
      setState(() {});
    }
  }

  Future<void> _cancel() async {
    setState(() {
      _cancelling = true;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .cancel(widget.request.id, reason: 'Cancelled by the client');
    if (!mounted) return;
    setState(() {
      _cancelling = false;
      _error = result.failureOrNull?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final level = r.escalationLevel;
    final offered = ref.watch(offeredCountProvider((id: r.id, level: level)));
    final count = offered.value ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StatusChip(
              label: r.kind == RequestKind.sos ? 'SOS' : 'Request',
              color: AtgColors.red,
            ),
            StatusChip(label: r.problem.label, color: AtgColors.azure),
          ],
        ),
        const SizedBox(height: 18),
        Center(child: Radar(size: MediaQuery.sizeOf(context).width * 0.6)),
        const SizedBox(height: 18),
        Text(
          searchHeadline(level),
          textAlign: TextAlign.center,
          style: AtgText.headline(28),
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(
            level >= 2
                ? 'Nobody within ${r.searchRadiusKm.round()} km has answered. '
                      'Your request is still open.'
                : count == 0
                ? 'Searching within ${r.searchRadiusKm.round()} km…'
                : 'Sent to $count verified ${count == 1 ? 'mechanic' : 'mechanics'} '
                      'within ${r.searchRadiusKm.round()} km.',
            textAlign: TextAlign.center,
            style: AtgText.caption(size: 14),
          ),
        ),
        if (_lastNew != null && level == 1) ...[
          const SizedBox(height: 4),
          Text(
            _lastNew == 0
                ? 'No new mechanics in the wider area yet.'
                : '$_lastNew more ${_lastNew == 1 ? 'mechanic' : 'mechanics'} '
                      'asked.',
            textAlign: TextAlign.center,
            style: AtgText.caption(size: 12.5),
          ),
        ],
        if (level < 2) ...[
          const SizedBox(height: 14),
          Center(
            child: GlassPill(
              label: 'Widening the search in ${formatCountdown(_remaining)}',
              icon: Icons.timer_rounded,
            ),
          ),
        ],
        if (level >= 2) ...[
          const SizedBox(height: 18),
          _HelplineCard(requestId: r.id),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          ErrorCard(message: _error!),
        ],
        const SizedBox(height: 22),
        Center(
          child: GlassPill(
            label: _cancelling ? 'Cancelling…' : 'Cancel request',
            icon: Icons.close_rounded,
            color: AtgColors.red,
            iconColor: AtgColors.red,
            onTap: _cancelling ? null : _cancel,
          ),
        ),
      ],
    );
  }
}

class _HelplineCard extends ConsumerWidget {
  const _HelplineCard({required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> call(String number, String label) async {
      try {
        await ref.read(dialerServiceProvider).dial(number, label: label);
      } on Object {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the phone dialer.')),
        );
      }
    }

    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Need help sooner?', style: AtgText.title(size: 18)),
          const SizedBox(height: 4),
          Text(
            'You can keep waiting here, or ask for a tow or call the highway '
            'helpline.',
            style: AtgText.caption(size: 13),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GlassPill(
                label: 'Call highway helpline $_helplineNumber',
                icon: Icons.call_rounded,
                onTap: () => call(_helplineNumber, 'Highway helpline'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Accepted ---------------------------------------------------------------------

class _Accepted extends ConsumerWidget {
  const _Accepted({required this.request});

  final ServiceRequest request;

  static const _steps = [
    TimelineStep('Request sent'),
    TimelineStep('Mechanic accepted'),
    TimelineStep('On the way'),
    TimelineStep('Arrived'),
    TimelineStep('Work in progress'),
    TimelineStep('Done'),
  ];

  int get _index => switch (request.status) {
    RequestStatus.accepted => 2,
    RequestStatus.enRoute => 3,
    RequestStatus.arrived => 4,
    RequestStatus.inService => 5,
    _ => 6,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(counterpartProvider(request.id));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            const StatusChip(label: 'Accepted', color: AtgColors.ok, dot: true),
            StatusChip(label: request.problem.label, color: AtgColors.azure),
          ],
        ),
        const SizedBox(height: 18),
        Text('A mechanic is on it', style: AtgText.headline(30)),
        const SizedBox(height: 14),
        details.when(
          loading: () => const GlassCard(
            child: Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
          ),
          error: (_, _) => ErrorCard(
            message: 'We could not load the mechanic’s details.',
            onRetry: () => ref.invalidate(counterpartProvider(request.id)),
          ),
          data: (c) => _MechanicCard(details: c),
        ),
        const SizedBox(height: 14),
        GlassCard(
          child: StatusTimeline(steps: _steps, currentIndex: _index),
        ),
        const SizedBox(height: 12),
        Text(
          'Live tracking and the start code arrive in the next update.',
          textAlign: TextAlign.center,
          style: AtgText.caption(size: 12),
        ),
      ],
    );
  }
}

class _MechanicCard extends ConsumerWidget {
  const _MechanicCard({required this.details});

  final Counterpart details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassCard(
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarBadge(name: details.fullName, online: true, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(details.fullName, style: AtgText.title(size: 19)),
                    if ((details.workshopName ?? '').isNotEmpty)
                      Text(
                        details.workshopName!,
                        style: AtgText.caption(size: 13),
                      ),
                  ],
                ),
              ),
              const StatusChip(label: 'Verified', color: AtgColors.ok),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: KvTile(
                  label: 'Rating',
                  value: (details.jobsCount ?? 0) == 0
                      ? 'New'
                      : '★ ${(details.ratingAvg ?? 0).toStringAsFixed(1)}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KvTile(
                  label: 'Jobs',
                  value: '${details.jobsCount ?? 0}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.phone_rounded, size: 16, color: AtgColors.mute),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  maskPhone(details.phone),
                  style: AtgText.body(size: 13),
                ),
              ),
              GlassPill(
                label: 'Call',
                icon: Icons.call_rounded,
                onTap: details.phone == null
                    ? null
                    : () => ref
                          .read(dialerServiceProvider)
                          .dial(details.phone!, label: details.fullName),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
