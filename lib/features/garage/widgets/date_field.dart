import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/expiry.dart';
import 'expiry_chip.dart';

/// A tappable date box for the glovebox dates, with an inline "expires in N
/// days" hint and a clear button.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.kind = ExpiryKind.expiry,
    this.now,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final ExpiryKind kind;
  final DateTime? now;

  Future<void> _pick(BuildContext context) async {
    final today = now ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 15),
      helpText: label,
    );
    if (picked != null) {
      onChanged(DateTime(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = expiryOf(value, now ?? DateTime.now(), kind: kind);
    return Semantics(
      button: true,
      label:
          '$label. ${value == null ? 'Not set' : formatShortDate(value!)}. '
          '${info.label}. Double tap to choose a date.',
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(AtgRadii.cardSm),
          onTap: () => _pick(context),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              suffixIcon: value == null
                  ? const Icon(Icons.calendar_month_rounded)
                  : IconButton(
                      tooltip: 'Clear $label',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => onChanged(null),
                    ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value == null ? 'Not set' : formatShortDate(value!),
                    style: AtgText.body(
                      size: 15,
                      color: value == null ? AtgColors.mute : AtgColors.ink,
                    ),
                  ),
                ),
                if (value != null)
                  Text(
                    info.label,
                    style: AtgText.caption(
                      size: 12,
                      color: expiryColor(info.level),
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
