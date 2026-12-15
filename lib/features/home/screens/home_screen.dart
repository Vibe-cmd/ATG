import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/atg_logo.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../inbox/providers/inbox_providers.dart';
import '../../roles/widgets/role_switch_sheet.dart';

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Phase 1 client home: a greeting and a toolbox of what exists so far. The
/// real Home and SOS (mockup A) is built in Phase 2.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final unread = ref.watch(unreadSmsCountProvider);
    final name = profile?.firstName ?? 'there';

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greetingFor(DateTime.now()),
                          style: AtgText.caption(size: 13),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$name, you’re not alone',
                          style: AtgText.headline(26),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AvatarBadge(
                    name: profile?.fullName ?? '',
                    onTap: () => context.push(AppRoutes.profile),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              GlassCard(
                radius: AtgRadii.cardSm,
                child: Row(
                  children: [
                    const AtgLogo(size: 40, showWordmark: false),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Phase 1 foundation',
                            style: AtgText.title(size: 15),
                          ),
                          Text(
                            'SOS and the full Home arrive in Phase 2.',
                            style: AtgText.caption(size: 12),
                          ),
                        ],
                      ),
                    ),
                    const StatusChip(label: 'Signed in', dot: true),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Try what is built', style: AtgText.title(size: 18)),
              const SizedBox(height: 10),
              _Tile(
                icon: Icons.inbox_rounded,
                title: 'SMS inbox',
                subtitle: 'Simulated messages and OTP codes',
                badge: unread > 0 ? '$unread new' : null,
                onTap: () => context.push(AppRoutes.inbox),
              ),
              _Tile(
                icon: Icons.map_rounded,
                title: 'Map preview',
                subtitle: 'Tinted OpenStreetMap over Pune',
                onTap: () => context.push(AppRoutes.mapSpike),
              ),
              _Tile(
                icon: Icons.swap_horiz_rounded,
                title: 'Switch role',
                subtitle: 'Client now. Mechanic and Admin when you hold them',
                onTap: () => showRoleSwitchSheet(context),
              ),
              _Tile(
                icon: Icons.widgets_rounded,
                title: 'Component gallery',
                subtitle: 'Every Glass Haven widget in one place',
                onTap: () => context.push(AppRoutes.gallery),
              ),
              _Tile(
                icon: Icons.tune_rounded,
                title: 'Demo menu',
                subtitle: 'Simulation profile and position',
                onTap: () => context.push(AppRoutes.demo),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: AtgRadii.cardSm,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        semanticLabel: '$title. $subtitle',
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: AtgColors.shadow.withValues(alpha: 0.14),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(icon, color: AtgColors.azure, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AtgText.title(size: 16)),
                  Text(subtitle, style: AtgText.caption(size: 12)),
                ],
              ),
            ),
            if (badge != null)
              StatusChip(label: badge!, color: AtgColors.azure),
            const Icon(Icons.chevron_right_rounded, color: AtgColors.mute),
          ],
        ),
      ),
    );
  }
}
