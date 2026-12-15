import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../router/app_routes.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import 'glass/glass.dart';

/// Placeholder for a route that a later phase builds.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, required this.phase});

  final String title;
  final int phase;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: GlassCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.construction_rounded,
                      color: AtgColors.azure,
                      size: 36,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      style: AtgText.title(size: 22),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Arrives in Phase $phase',
                      style: AtgText.caption(size: 13),
                    ),
                    const SizedBox(height: 18),
                    GlassPill(
                      label: 'Back to home',
                      icon: Icons.home_rounded,
                      onTap: () => context.go(AppRoutes.home),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
