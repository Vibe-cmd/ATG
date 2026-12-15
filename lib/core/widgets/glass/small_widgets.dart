import 'package:material_ui/material_ui.dart';

import '../../theme/atg_theme.dart';
import '../../theme/tokens.dart';

/// A one-tap chatbot reply, as in mockup A. [selected] fills it azure.
class QuickReplyChip extends StatelessWidget {
  const QuickReplyChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AtgRadii.pill));
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: selected ? AtgColors.azure : Colors.white,
            boxShadow: [
              BoxShadow(
                color: AtgColors.shadow.withValues(alpha: 0.10),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: atgFontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AtgColors.azure,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A label and a bold value on a pale tile: "Arrives 6 min", "Rating 4.9".
class KvTile extends StatelessWidget {
  const KvTile({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label: $value',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(AtgRadii.tile),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label.toUpperCase(), style: AtgText.label()),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: AtgText.title(size: 17, color: AtgColors.navy),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round gradient avatar with an initial, optional photo and online dot.
class AvatarBadge extends StatelessWidget {
  const AvatarBadge({
    super.key,
    required this.name,
    this.size = 46,
    this.imageUrl,
    this.online = false,
    this.onTap,
  });

  final String name;
  final double size;
  final String? imageUrl;
  final bool online;
  final VoidCallback? onTap;

  String get _initial {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final avatar = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AtgColors.avatarFrom, AtgColors.avatarTo],
        ),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: AtgColors.azure.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        image: imageUrl == null
            ? null
            : DecorationImage(
                image: NetworkImage(imageUrl!),
                fit: BoxFit.cover,
              ),
      ),
      child: imageUrl == null
          ? Text(
              _initial,
              style: TextStyle(
                fontFamily: atgFontFamily,
                fontWeight: FontWeight.w800,
                fontSize: size * 0.42,
                color: Colors.white,
              ),
            )
          : null,
    );

    Widget result = Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        if (online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: AtgColors.ok,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );

    if (onTap != null) {
      result = GestureDetector(onTap: onTap, child: result);
    }
    return Semantics(
      label: online ? '$name, online' : name,
      button: onTap != null,
      child: ExcludeSemantics(child: result),
    );
  }
}
