import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/atg_logo.dart';
import '../../../core/widgets/glass/glass.dart';

/// Shared frame for the sign-up, OTP and login screens: sky background, logo,
/// headline and a scrollable body that stays above the keyboard.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.showBack = true,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: OrbBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 36,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (showBack && context.canPop())
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: GlassPill(
                              label: 'Back',
                              icon: Icons.arrow_back_rounded,
                              onTap: context.pop,
                            ),
                          ),
                        const Spacer(),
                        const AtgLogo(size: 38),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Text(title, style: AtgText.headline(34)),
                    const SizedBox(height: 8),
                    Text(subtitle, style: AtgText.caption(size: 14.5)),
                    const SizedBox(height: 22),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A calm error card with an icon, as DESIGN.md asks (never a raw exception).
class ErrorCard extends StatelessWidget {
  const ErrorCard({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AtgColors.red.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AtgRadii.cardSm),
          border: Border.all(color: AtgColors.red.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AtgColors.red,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: AtgText.body(size: 13.5, color: AtgColors.ink),
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: onRetry,
                      child: Text(
                        'Try again',
                        style: AtgText.body(
                          size: 13.5,
                          color: AtgColors.azure,
                        ).copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
