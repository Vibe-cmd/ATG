import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/request_models.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../widgets/incoming_request_card.dart';

/// `/m/request/:id`: a mechanic's view of one request. Before accepting it is
/// the approximate offer card; after accepting it hands over to the job screen
/// (`/m/job/:id`).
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
      // Accepted: the working screen takes over from the offer card.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pushReplacement(AppRoutes.mechanicJob(request.id));
      });
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(child: CircularProgressIndicator(color: AtgColors.azure)),
      );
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
