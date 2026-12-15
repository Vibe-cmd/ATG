import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../router/app_routes.dart';
import '../theme/tokens.dart';

/// The ATG mark: a gradient tile with a spanner, and the wordmark.
/// Long-press opens the hidden demo menu (DESIGN.md "Demo Director").
class AtgLogo extends StatelessWidget {
  const AtgLogo({super.key, this.size = 40, this.showWordmark = true});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'ATG Anytime Garage',
      child: GestureDetector(
        onLongPress: () => context.push(AppRoutes.demo),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * 0.35),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AtgColors.azure, AtgColors.azureLight],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AtgColors.azure.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                Icons.build_rounded,
                color: Colors.white,
                size: size * 0.55,
              ),
            ),
            if (showWordmark) ...[
              SizedBox(width: size * 0.28),
              Text(
                'ATG',
                style: TextStyle(
                  fontFamily: atgFontFamily,
                  fontSize: size * 0.6,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -size * 0.02,
                  color: AtgColors.navy,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Headline text with the azure-to-violet gradient from the mockup.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) =>
          const LinearGradient(colors: AtgColors.headlineGradient)
              .createShader(rect),
      child: Text(text, style: style.copyWith(color: Colors.white)),
    );
  }
}
