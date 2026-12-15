import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/app_role.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../roles/widgets/role_switch_sheet.dart';

/// Landing screen for Mechanic and Admin mode until Phase 2 builds the real
/// dashboards. It proves the role switch and the role redirect work.
class RolePlaceholderScreen extends ConsumerWidget {
  const RolePlaceholderScreen({
    super.key,
    required this.role,
    required this.title,
    required this.phase,
  });

  final AppRole role;
  final String title;
  final int phase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusChip(
                      label: '${role.label} mode',
                      color: AtgColors.violet,
                    ),
                    const Spacer(),
                    AvatarBadge(
                      name: profile?.fullName ?? '',
                      onTap: () => context.push(AppRoutes.profile),
                    ),
                  ],
                ),
                const Spacer(),
                Text(title, style: AtgText.headline(36)),
                const SizedBox(height: 8),
                Text(
                  'You are signed in as ${role.label.toLowerCase()}. '
                  'This screen is built in Phase $phase.',
                  style: AtgText.caption(size: 15),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    GlassPill(
                      label: 'Switch role',
                      icon: Icons.swap_horiz_rounded,
                      onTap: () => showRoleSwitchSheet(context),
                    ),
                    GlassPill(
                      label: 'SMS inbox',
                      icon: Icons.inbox_rounded,
                      onTap: () => context.push(AppRoutes.inbox),
                    ),
                    GlassPill(
                      label: 'Log out',
                      icon: Icons.logout_rounded,
                      iconColor: AtgColors.red,
                      color: AtgColors.red,
                      onTap: () => ref.read(authRepositoryProvider).signOut(),
                    ),
                  ],
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
