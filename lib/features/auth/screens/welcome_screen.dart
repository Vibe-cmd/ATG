import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/atg_logo.dart';
import '../../../core/widgets/glass/glass.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AtgLogo(size: 42),
                const Spacer(),
                Text('Stuck on the road?', style: AtgText.headline(44)),
                GradientText(
                  'Help is minutes away.',
                  style: AtgText.headline(44),
                ),
                const SizedBox(height: 16),
                Text(
                  'Verified mechanics, live tracking and one-tap SOS. '
                  'Calm help for the moment you need it most.',
                  style: AtgText.caption(size: 16)
                      .copyWith(fontWeight: FontWeight.w500, height: 1.5),
                ),
                const SizedBox(height: 22),
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    GlassPill(
                      label: 'Verified mechanics',
                      icon: Icons.verified_user_rounded,
                    ),
                    GlassPill(
                      label: 'Live tracking',
                      icon: Icons.near_me_rounded,
                    ),
                    GlassPill(
                      label: 'One-tap SOS',
                      icon: Icons.sos_rounded,
                      iconColor: AtgColors.red,
                    ),
                  ],
                ),
                const Spacer(flex: 2),
                PrimaryCta(
                  label: 'Create account',
                  icon: Icons.arrow_forward_rounded,
                  onPressed: () => context.push(AppRoutes.signup),
                ),
                const SizedBox(height: 14),
                Center(
                  child: GlassPill(
                    label: 'I already have an account',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    onTap: () => context.push(AppRoutes.login),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
