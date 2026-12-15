import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';

/// The blue dot that marks where you are on the map.
class YouAreHere extends StatelessWidget {
  const YouAreHere({super.key, this.label = 'Your position'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Center(
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AtgColors.azure.withValues(alpha: 0.18),
          ),
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AtgColors.azure,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: AtgColors.azure.withValues(alpha: 0.5),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
