import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/utils/expiry.dart';
import '../../../core/widgets/glass/glass.dart';

Color expiryColor(ExpiryLevel level) => switch (level) {
  ExpiryLevel.ok => AtgColors.ok,
  ExpiryLevel.soon => AtgColors.warn,
  ExpiryLevel.expired => AtgColors.red,
  ExpiryLevel.unknown => AtgColors.mute,
};

/// A glovebox chip: "Insurance · Expires in 12 days". Green when comfortable,
/// amber within 30 days, red once past, grey when no date is saved.
class ExpiryChip extends StatelessWidget {
  const ExpiryChip({
    super.key,
    required this.name,
    required this.date,
    this.kind = ExpiryKind.expiry,
    this.now,
  });

  final String name;
  final DateTime? date;
  final ExpiryKind kind;

  /// Overridable for tests; defaults to the current time.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final info = expiryOf(date, now ?? DateTime.now(), kind: kind);
    return Semantics(
      label: '$name. ${info.label}',
      child: ExcludeSemantics(
        child: StatusChip(
          label: '$name · ${info.label}',
          color: expiryColor(info.level),
        ),
      ),
    );
  }
}
