import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../router/app_routes.dart';
import '../theme/tokens.dart';

/// Asset path of the official ATG logo (`requirements/ATG-logo.png`, cropped
/// and scaled for the app).
const atgLogoAsset = 'assets/images/atg_logo.png';

/// The official ATG logo in a rounded tile, with an optional "Anytime Garage"
/// wordmark beside it. The logo is light-on-dark, so it always sits on its own
/// dark tile and works over the pale Glass Haven background.
/// Long-press opens the hidden demo menu (DESIGN.md "Demo Director").
class AtgLogo extends StatelessWidget {
  const AtgLogo({super.key, this.size = 40, this.showWordmark = false});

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
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * 0.28),
                boxShadow: [
                  BoxShadow(
                    color: AtgColors.navy.withValues(alpha: 0.28),
                    blurRadius: size * 0.4,
                    offset: Offset(0, size * 0.14),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(size * 0.28),
                child: Image.asset(
                  atgLogoAsset,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            if (showWordmark) ...[
              SizedBox(width: size * 0.28),
              Text(
                'Anytime Garage',
                style: TextStyle(
                  fontFamily: atgFontFamily,
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -size * 0.012,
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
