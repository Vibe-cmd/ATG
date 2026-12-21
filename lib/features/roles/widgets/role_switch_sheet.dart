import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/app_role.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';

/// Bottom sheet that lists the roles this account holds and switches between
/// them. Mechanic appears once the account has applied as a mechanic; Admin
/// only for admin accounts. The server enforces this too (`set_active_role`).
Future<void> showRoleSwitchSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _RoleSheet(),
  );
}

IconData _iconFor(AppRole role) => switch (role) {
  AppRole.client => Icons.directions_car_rounded,
  AppRole.mechanic => Icons.build_rounded,
  AppRole.admin => Icons.admin_panel_settings_rounded,
};

class _RoleSheet extends ConsumerStatefulWidget {
  const _RoleSheet();

  @override
  ConsumerState<_RoleSheet> createState() => _RoleSheetState();
}

class _RoleSheetState extends ConsumerState<_RoleSheet> {
  AppRole? _switching;
  String? _error;

  Future<void> _choose(AppRole role) async {
    final profile = ref.read(profileProvider).value;
    if (profile == null || role == profile.activeRole || _switching != null) {
      return;
    }
    setState(() {
      _switching = role;
      _error = null;
    });
    final result = await ref.read(profileProvider.notifier).switchRole(role);
    if (!mounted) return;
    // The mechanic status is cached. On one phone the same person can approve
    // their own application as an admin and then come back, so re-read it
    // (quietly, no spinner) when entering Mechanic mode.
    if (role == AppRole.mechanic && result is Ok) {
      unawaited(ref.read(mechanicProvider.notifier).refresh());
    }
    result.when(
      // The router sends the user to that role's home.
      ok: (_) => Navigator.of(context).pop(),
      err: (f) => setState(() {
        _switching = null;
        _error = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final roles = profile?.roles ?? const [AppRole.client];
    final active = profile?.activeRole ?? AppRole.client;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: GlassCard(
          radius: AtgRadii.cardLg,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AtgColors.mute.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('Switch role', style: AtgText.title(size: 22)),
              const SizedBox(height: 2),
              Text(
                'One app, one account. Pick how you want to use it.',
                style: AtgText.caption(size: 13),
              ),
              const SizedBox(height: 14),
              for (final role in roles) ...[
                _RoleTile(
                  role: role,
                  selected: role == active,
                  busy: _switching == role,
                  onTap: () => _choose(role),
                ),
                const SizedBox(height: 8),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _error!,
                    style: AtgText.caption(color: AtgColors.red),
                  ),
                ),
              if (!roles.contains(AppRole.mechanic))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: GlassPill(
                    label: 'Register as a mechanic',
                    icon: Icons.build_rounded,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    onTap: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push(AppRoutes.mechanicOnboarding);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.role,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  final AppRole role;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${role.label}. ${role.blurb}',
      child: ExcludeSemantics(
        child: Material(
          color: selected
              ? AtgColors.azure.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(AtgRadii.cardSm),
          child: InkWell(
            borderRadius: BorderRadius.circular(AtgRadii.cardSm),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AtgRadii.cardSm),
                border: Border.all(
                  color: selected ? AtgColors.azure : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        colors: [AtgColors.azure, AtgColors.azureLight],
                      ),
                    ),
                    child: Icon(_iconFor(role), color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(role.label, style: AtgText.title(size: 16)),
                        Text(role.blurb, style: AtgText.caption(size: 12)),
                      ],
                    ),
                  ),
                  if (busy)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AtgColors.azure,
                      ),
                    )
                  else if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AtgColors.azure,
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
