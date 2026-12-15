import 'package:material_ui/material_ui.dart';

import '../../theme/atg_theme.dart';
import '../../theme/tokens.dart';
import 'glass_card.dart';

/// A small frosted pill: status chips, "Baner Road · live", secondary actions.
/// Every action in the app is a pill (DESIGN.md 4).
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.label,
    this.icon,
    this.color = AtgColors.ink,
    this.iconColor = AtgColors.azure,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.semanticLabel,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color iconColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: AtgRadii.pill,
      padding: padding,
      onTap: onTap,
      semanticLabel: semanticLabel ?? label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: iconColor),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: atgFontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A status chip with a tinted fill (ok green / red), as on the mockup's
/// "Live" and "Likely dead battery" chips. Not frosted, so it is cheap.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.color = AtgColors.ok,
    this.dot = false,
  });

  final String label;
  final Color color;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AtgRadii.pill),
      ),
      child: Text(
        dot ? '● $label' : label,
        style: AtgText.caption(
          size: 11.5,
          color: color,
        ).copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
