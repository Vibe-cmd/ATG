import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/app_role.dart';
import '../../../core/models/profile.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart';
import '../../inbox/providers/inbox_providers.dart';
import '../../roles/widgets/role_switch_sheet.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: profile.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: AtgColors.azure),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.all(20),
              child: ErrorCard(
                message: 'Could not load your profile.',
                onRetry: () => ref.read(profileProvider.notifier).reload(),
              ),
            ),
            data: (p) => p == null
                ? const SizedBox.shrink()
                : _ProfileBody(key: ValueKey(p.id), profile: p),
          ),
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  const _ProfileBody({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _ecName = TextEditingController(
    text: widget.profile.emergencyContactName ?? '',
  );
  late final _ecPhone = TextEditingController(
    text: widget.profile.emergencyContactPhone ?? '',
  );
  bool _saving = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _name.dispose();
    _ecName.dispose();
    _ecPhone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _message = null;
    });
    final ecPhone = _ecPhone.text.trim().isEmpty
        ? ''
        : Validators.normalisePhone(_ecPhone.text)!;
    final result = await ref
        .read(profileProvider.notifier)
        .updateDetails(
          fullName: _name.text.trim(),
          emergencyContactName: _ecName.text.trim(),
          emergencyContactPhone: ecPhone,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _messageIsError = result.failureOrNull != null;
      _message = result.when(ok: (_) => 'Saved.', err: (f) => f.message);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          children: [
            GlassPill(
              label: 'Back',
              icon: Icons.arrow_back_rounded,
              onTap: () => context.canPop() ? context.pop() : context.go('/'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            AvatarBadge(name: p.fullName, size: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.fullName.isEmpty ? 'Your profile' : p.fullName,
                    style: AtgText.headline(26),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.email ?? '',
                    style: AtgText.caption(size: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        GlassCard(
          child: Row(
            children: [
              const Icon(Icons.phone_iphone_rounded, color: AtgColors.azure),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MOBILE NUMBER', style: AtgText.label()),
                    Text(p.phone ?? 'Not set', style: AtgText.title(size: 16)),
                  ],
                ),
              ),
              StatusChip(
                label: p.phoneVerified ? 'Verified' : 'Not verified',
                color: p.phoneVerified ? AtgColors.ok : AtgColors.red,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          onTap: () => showRoleSwitchSheet(context),
          semanticLabel: 'Switch role. Current role ${p.activeRole.label}',
          child: Row(
            children: [
              const Icon(Icons.swap_horiz_rounded, color: AtgColors.azure),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CURRENT ROLE', style: AtgText.label()),
                    Text(p.activeRole.label, style: AtgText.title(size: 16)),
                  ],
                ),
              ),
              Text(
                'Switch',
                style: AtgText.body(color: AtgColors.azure)
                    .copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _LinkCard(
          icon: Icons.garage_rounded,
          title: 'My garage',
          subtitle: 'Vehicles, insurance, PUC and service dates',
          onTap: () => context.push(AppRoutes.garage),
        ),
        const SizedBox(height: 12),
        _LinkCard(
          icon: Icons.inbox_rounded,
          title: 'SMS inbox',
          subtitle: ref.watch(unreadSmsCountProvider) > 0
              ? '${ref.watch(unreadSmsCountProvider)} new'
              : 'Simulated messages and codes',
          onTap: () => context.push(AppRoutes.inbox),
        ),
        const SizedBox(height: 12),
        _LinkCard(
          icon: Icons.build_rounded,
          title: p.roles.contains(AppRole.mechanic)
              ? 'Mechanic registration'
              : 'Become a mechanic',
          subtitle: p.roles.contains(AppRole.mechanic)
              ? 'Switch role to see your status'
              : 'Register your workshop and get verified',
          onTap: () => p.roles.contains(AppRole.mechanic)
              ? showRoleSwitchSheet(context)
              : context.push(AppRoutes.mechanicOnboarding),
        ),
        const SizedBox(height: 12),
        _LinkCard(
          icon: Icons.car_crash_rounded,
          title: 'Crash detection',
          subtitle: 'Sensitivity, countdown, trusted contact and a test mode',
          onTap: () => context.push(AppRoutes.crashSettings),
        ),
        const SizedBox(height: 12),
        _LinkCard(
          icon: Icons.tune_rounded,
          title: 'Demo menu',
          subtitle: 'Simulation profile, position and tools',
          onTap: () => context.push(AppRoutes.demo),
        ),
        const SizedBox(height: 18),
        Text('Details', style: AtgText.title(size: 18)),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _form,
            child: Column(
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: Validators.fullName,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _ecName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Trusted contact name',
                    helperText:
                        'Alerted if a crash is detected or you send an SOS',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _ecPhone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s-]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Trusted contact mobile',
                    prefixText: '+91  ',
                  ),
                  validator: Validators.optionalPhone,
                ),
              ],
            ),
          ),
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: AtgText.body(
                color: _messageIsError ? AtgColors.red : AtgColors.ok,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        PrimaryCta(
          label: 'Save changes',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _save,
        ),
        const SizedBox(height: 22),
        Center(
          child: GlassPill(
            label: 'Log out',
            icon: Icons.logout_rounded,
            iconColor: AtgColors.red,
            color: AtgColors.red,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            onTap: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ),
      ],
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      semanticLabel: '$title. $subtitle',
      child: Row(
        children: [
          Icon(icon, color: AtgColors.azure),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AtgText.title(size: 16)),
                Text(subtitle, style: AtgText.caption(size: 12)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AtgColors.mute),
        ],
      ),
    );
  }
}
