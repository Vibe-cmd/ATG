import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/data/pune_areas.dart';
import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../widgets/incoming_request_card.dart';

/// `/m/request/:id`: a mechanic's view of one request. Before accepting it is
/// the approximate offer card; after accepting it shows the unlocked details
/// (name, phone, registration and the exact pin).
class MechanicRequestScreen extends ConsumerStatefulWidget {
  const MechanicRequestScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<MechanicRequestScreen> createState() =>
      _MechanicRequestScreenState();
}

class _MechanicRequestScreenState extends ConsumerState<MechanicRequestScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .accept(widget.requestId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull?.message;
    });
  }

  Future<void> _skip() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(requestRepositoryProvider)
        .decline(widget.requestId);
    if (!mounted) return;
    if (result is Ok) {
      context.go(AppRoutes.mechanicDashboard);
    } else {
      setState(() {
        _busy = false;
        _error = result.failureOrNull?.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionUserIdProvider).value;
    final request = ref.watch(requestByIdProvider(widget.requestId)).value;
    final cards = ref.watch(incomingCardsProvider).value ?? const [];
    RequestCandidate? offer;
    for (final c in cards) {
      if (c.requestId == widget.requestId) offer = c;
    }

    final mine = request != null && request.mechanicId == me;

    Widget body;
    if (mine) {
      body = _Unlocked(request: request);
    } else if (offer != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New request', style: AtgText.headline(30)),
          const SizedBox(height: 14),
          IncomingRequestCard(
            card: offer.card,
            busy: _busy,
            onAccept: _accept,
            onSkip: _skip,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorCard(message: _error!),
          ],
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('No longer available', style: AtgText.headline(28)),
          const SizedBox(height: 8),
          Text(
            'Another mechanic took this request, or the driver cancelled it.',
            style: AtgText.caption(size: 14),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorCard(message: _error!),
          ],
        ],
      );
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
                    label: 'Dashboard',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go(AppRoutes.mechanicDashboard),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

/// The job after accept: the client's name, phone, vehicle and registration,
/// and the exact pin, all from `request_counterpart`.
class _Unlocked extends ConsumerWidget {
  const _Unlocked({required this.request});

  final ServiceRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(counterpartProvider(request.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: StatusChip(label: 'Accepted', color: AtgColors.ok, dot: true),
        ),
        const SizedBox(height: 12),
        Text('You have the job', style: AtgText.headline(30)),
        const SizedBox(height: 14),
        details.when(
          loading: () => const GlassCard(
            child: Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
          ),
          error: (_, _) => ErrorCard(
            message: 'We could not load the client’s details.',
            onRetry: () => ref.invalidate(counterpartProvider(request.id)),
          ),
          data: (c) => GlassCard(
            radius: AtgRadii.cardLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AvatarBadge(name: c.fullName, size: 52),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(c.fullName, style: AtgText.title(size: 19)),
                    ),
                    StatusChip(
                      label: request.problem.label,
                      color: AtgColors.red,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: KvTile(
                        label: 'Vehicle',
                        value: c.vehicleLabel.isEmpty ? '—' : c.vehicleLabel,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: KvTile(
                        label: 'Registration',
                        value: c.regNumber ?? '—',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _Line(
                  icon: Icons.place_rounded,
                  text: c.clientPoint == null
                      ? 'Location unavailable'
                      : '${areaLabel(c.clientPoint!)} · '
                            '${c.clientPoint!.latitude.toStringAsFixed(5)}, '
                            '${c.clientPoint!.longitude.toStringAsFixed(5)}',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _Line(
                        icon: Icons.phone_rounded,
                        text: c.phone ?? 'No number',
                      ),
                    ),
                    GlassPill(
                      label: 'Call',
                      icon: Icons.call_rounded,
                      onTap: c.phone == null
                          ? null
                          : () => ref
                                .read(dialerServiceProvider)
                                .dial(c.phone!, label: c.fullName),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Live navigation and job steps arrive in the next update.',
          textAlign: TextAlign.center,
          style: AtgText.caption(size: 12),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16, color: AtgColors.mute),
      const SizedBox(width: 6),
      Flexible(child: Text(text, style: AtgText.body(size: 13))),
    ],
  );
}
