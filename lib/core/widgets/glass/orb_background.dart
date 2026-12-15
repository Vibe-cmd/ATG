import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

/// The soft sky behind every screen: a vertical blend with two diffuse orbs.
/// Orbs are radial gradients (not blur filters), so they cost almost nothing.
class OrbBackground extends StatelessWidget {
  const OrbBackground({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: _Sky()),
        ?child,
      ],
    );
  }
}

class _Sky extends StatelessWidget {
  const _Sky();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AtgColors.bgTop, AtgColors.bgMid, AtgColors.bgBottom],
          stops: [0, 0.45, 1],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: const [
          _Orb(
            size: 300,
            color: AtgColors.orbBlue,
            alpha: 0.75,
            left: -90,
            top: 60,
          ),
          _Orb(
            size: 320,
            color: AtgColors.orbViolet,
            alpha: 0.65,
            right: -110,
            top: 300,
          ),
        ],
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({
    required this.size,
    required this.color,
    required this.alpha,
    this.left,
    this.right,
    this.top,
  });

  final double size;
  final Color color;
  final double alpha;
  final double? left;
  final double? right;
  final double? top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: alpha * 0.55),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ),
        ),
      ),
    );
  }
}
