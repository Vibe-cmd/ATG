import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../theme/glass_scope.dart';
import '../../theme/tokens.dart';

/// The Glass Haven surface: frosted white, hairline border, soft shadow and an
/// inner top highlight. With `reduceEffects` on, the backdrop blur is replaced
/// by a more opaque fill, which is much cheaper on slow phones.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = AtgRadii.card,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final reduce = GlassScope.reduceEffectsOf(context);
    final borderRadius = BorderRadius.circular(radius);

    Widget surface = Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        color: Colors.white.withValues(
          alpha: reduce ? AtgGlass.fillAlphaReduced : AtgGlass.fillAlpha,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: AtgGlass.borderAlpha),
          width: AtgGlass.borderWidth,
        ),
      ),
      padding: padding,
      child: child,
    );

    if (onTap != null) {
      surface = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onTap,
          child: surface,
        ),
      );
    }

    final glass = ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        // Passthrough keeps the card as wide as its parent allows, even when
        // its content is narrower (a Stack would otherwise shrink it).
        fit: StackFit.passthrough,
        children: [
          if (reduce)
            surface
          else
            BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: AtgGlass.blurSigma,
                sigmaY: AtgGlass.blurSigma,
              ),
              child: surface,
            ),
          // Inner top highlight.
          Positioned(
            top: 0,
            left: radius * 0.6,
            right: radius * 0.6,
            height: 1,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0),
                      Colors.white.withValues(alpha: 0.95),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final card = Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        // Shadow drawn outside the card only, so it does not tint the glass.
        Positioned.fill(
          child: IgnorePointer(
            child: ClipPath(
              clipper: _OutsideRRectClipper(borderRadius),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  boxShadow: [
                    BoxShadow(
                      color: AtgColors.shadow.withValues(
                        alpha: AtgGlass.shadowAlpha,
                      ),
                      blurRadius: AtgGlass.shadowBlur,
                      offset: const Offset(0, AtgGlass.shadowDy),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        glass,
      ],
    );

    if (semanticLabel == null) return card;
    return Semantics(
      container: true,
      label: semanticLabel,
      button: onTap != null,
      child: card,
    );
  }
}

class _OutsideRRectClipper extends CustomClipper<Path> {
  const _OutsideRRectClipper(this.borderRadius);

  final BorderRadius borderRadius;

  @override
  Path getClip(Size size) {
    final rrect = borderRadius.toRRect(Offset.zero & size);
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(
        Rect.fromLTRB(-120, -120, size.width + 120, size.height + 120),
      ),
      Path()..addRRect(rrect),
    );
  }

  @override
  bool shouldReclip(_OutsideRRectClipper oldClipper) =>
      oldClipper.borderRadius != borderRadius;
}
