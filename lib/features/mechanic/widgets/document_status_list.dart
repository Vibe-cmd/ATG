import 'package:material_ui/material_ui.dart';

import '../../../core/models/mechanic.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/verification_widgets.dart';

/// One line per document type: what was sent and how it was reviewed.
class DocumentStatusList extends StatelessWidget {
  const DocumentStatusList({super.key, required this.documents});

  final List<MechanicDocument> documents;

  @override
  Widget build(BuildContext context) {
    final byType = {for (final d in documents) d.docType: d};
    return Column(
      children: [
        for (final type in DocType.values)
          if (type.required || byType.containsKey(type))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    byType[type] == null
                        ? Icons.radio_button_unchecked_rounded
                        : switch (byType[type]!.reviewStatus) {
                            ReviewStatus.approved => Icons.check_circle_rounded,
                            ReviewStatus.rejected => Icons.cancel_rounded,
                            ReviewStatus.pending => Icons.schedule_rounded,
                          },
                    size: 20,
                    color: byType[type] == null
                        ? AtgColors.mute
                        : reviewColor(byType[type]!.reviewStatus),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(type.label, style: AtgText.body(size: 14)),
                        if (byType[type]?.note != null &&
                            byType[type]!.note!.isNotEmpty)
                          Text(
                            byType[type]!.note!,
                            style: AtgText.caption(
                              size: 12,
                              color: AtgColors.red,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (byType[type] == null)
                    Text('Not sent', style: AtgText.caption(size: 12))
                  else
                    StatusChip(
                      label: byType[type]!.reviewStatus.label,
                      color: reviewColor(byType[type]!.reviewStatus),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}
