import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/atg_logo.dart';
import '../../../core/widgets/glass/glass.dart';
import '../widgets/auth_scaffold.dart';

/// Shown while the stored session and the profile load. If the profile cannot
/// be loaded it offers a retry and a way out.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final failed = profile.hasError && !profile.isLoading;
    final message = profile.error is ProfileLoadException
        ? (profile.error! as ProfileLoadException).failure.message
        : 'Could not load your profile.';

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AtgLogo(size: 88),
                  const SizedBox(height: 28),
                  if (!failed)
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: AtgColors.azure,
                      ),
                    )
                  else ...[
                    ErrorCard(
                      message: message,
                      onRetry: () =>
                          ref.read(profileProvider.notifier).reload(),
                    ),
                    const SizedBox(height: 16),
                    GlassPill(
                      label: 'Log out',
                      icon: Icons.logout_rounded,
                      onTap: () => ref.read(authRepositoryProvider).signOut(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (!failed)
                    Text(
                      'Getting things ready…',
                      style: AtgText.caption(size: 13),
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
