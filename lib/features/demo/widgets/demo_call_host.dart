import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/dialer_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

/// The fake call sheet. In the demo profile `DemoDialer` records a call and
/// this card appears instead of the phone dialer. Nothing is ever dialled.
class DemoCallHost extends ConsumerStatefulWidget {
  const DemoCallHost({super.key});

  @override
  ConsumerState<DemoCallHost> createState() => _DemoCallHostState();
}

class _DemoCallHostState extends ConsumerState<DemoCallHost> {
  StreamSubscription<DemoCall>? _sub;
  DemoCall? _call;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(demoDialerProvider).calls.listen((call) {
      if (mounted) setState(() => _call = call);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final call = _call;
    if (call == null) return const SizedBox.shrink();
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.28),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
            child: GlassCard(
              radius: AtgRadii.cardLg,
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AtgColors.ok,
                    ),
                    child: const Icon(
                      Icons.call_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    call.label ?? 'Calling',
                    style: AtgText.title(size: 22),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 2),
                  Text(call.number, style: AtgText.body(size: 18)),
                  const SizedBox(height: 10),
                  const StatusChip(
                    label: 'Demo call · no real number is dialled',
                    color: AtgColors.azure,
                  ),
                  const SizedBox(height: 18),
                  GlassPill(
                    label: 'End call',
                    icon: Icons.call_end_rounded,
                    iconColor: AtgColors.red,
                    color: AtgColors.red,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    onTap: () => setState(() => _call = null),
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
