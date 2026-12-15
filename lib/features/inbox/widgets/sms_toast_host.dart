import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/sms_message.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../providers/inbox_providers.dart';

/// Shows a glass toast at the top of the screen when a new simulated SMS
/// arrives, so the OTP is visible during the demo. Tapping opens the inbox.
class SmsToastHost extends ConsumerStatefulWidget {
  const SmsToastHost({super.key});

  @override
  ConsumerState<SmsToastHost> createState() => _SmsToastHostState();
}

class _SmsToastHostState extends ConsumerState<SmsToastHost> {
  static const _freshWindow = Duration(seconds: 20);
  static const _visibleFor = Duration(seconds: 6);

  final _seen = <String>{};
  bool _baselined = false;
  SmsMessage? _showing;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _onMessages(List<SmsMessage> messages) {
    final now = DateTime.now();
    SmsMessage? fresh;
    for (final m in messages) {
      if (_seen.add(m.id) && !m.read) {
        // On the first snapshot only a very recent message counts as new
        // (the OTP may have been written just before the stream connected).
        final isNew = _baselined || now.difference(m.createdAt) < _freshWindow;
        if (isNew && (fresh == null || m.createdAt.isAfter(fresh.createdAt))) {
          fresh = m;
        }
      }
    }
    _baselined = true;
    if (fresh != null) _show(fresh);
  }

  void _show(SmsMessage message) {
    _hide?.cancel();
    setState(() => _showing = message);
    _hide = Timer(_visibleFor, _dismiss);
  }

  void _dismiss() {
    if (mounted) setState(() => _showing = null);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(smsInboxProvider, (_, next) {
      final value = next.value;
      if (value != null) _onMessages(value);
    });
    // The very first value may already be available when we are built.
    final current = ref.read(smsInboxProvider).value;
    if (!_baselined && current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_baselined) _onMessages(current);
      });
    }

    final top = MediaQuery.paddingOf(context).top + 8;
    final message = _showing;
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (child, animation) => SlideTransition(
          position: Tween(begin: const Offset(0, -1.2), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: message == null
            ? const SizedBox.shrink(key: ValueKey('none'))
            : Material(
                key: ValueKey(message.id),
                type: MaterialType.transparency,
                child: GlassCard(
                  semanticLabel: 'New SMS: ${message.body}',
                  radius: AtgRadii.cardSm,
                  padding: const EdgeInsets.all(14),
                  onTap: () {
                    _dismiss();
                    ref.read(routerProvider).go(AppRoutes.inbox);
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: const LinearGradient(
                            colors: AtgColors.botGradient,
                          ),
                        ),
                        child: const Icon(
                          Icons.sms_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('SMS · ATG', style: AtgText.title(size: 14)),
                            const SizedBox(height: 2),
                            Text(
                              message.body,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: AtgText.body(size: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
