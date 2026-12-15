import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/vehicle.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/garage_providers.dart';
import '../../../core/services/location_providers.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../garage/widgets/vehicle_card.dart' show vehicleIcon;
import '../../inbox/providers/inbox_providers.dart';
import '../domain/quick_replies.dart';
import '../widgets/home_parts.dart';

export '../domain/quick_replies.dart' show greetingFor;

/// `/home`: client Home and SOS (mockup A). Greeting and avatar, the default
/// vehicle with where you are, the SOS button, a four-tile dock and the
/// chatbot bubble with one-tap replies.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _call(BuildContext context, WidgetRef ref) {
    final profile = ref.read(profileProvider).value;
    final phone = profile?.emergencyContactPhone;
    if (phone == null || phone.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Add a trusted contact in your profile first.'),
            action: SnackBarAction(
              label: 'Open profile',
              textColor: Colors.white,
              onPressed: () => context.push(AppRoutes.profile),
            ),
          ),
        );
      return;
    }
    ref
        .read(dialerServiceProvider)
        .dial(phone, label: profile?.emergencyContactName ?? 'Trusted contact');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final vehicle = ref.watch(defaultVehicleProvider);
    final garageLoading = ref.watch(garageProvider).isLoading;
    final location = ref.watch(locationProvider);
    final unread = ref.watch(unreadSmsCountProvider);
    final name = profile?.firstName ?? 'there';

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(
                        greeting: greetingFor(DateTime.now()),
                        name: name,
                        fullName: profile?.fullName ?? '',
                        hasUnread: unread > 0,
                        onAvatar: () => context.push(AppRoutes.profile),
                      ),
                      const SizedBox(height: 16),
                      _VehicleChip(
                        vehicle: vehicle,
                        loading: garageLoading,
                        location: location,
                        onTap: () => context.push(AppRoutes.garage),
                        onLive: () => context.push(AppRoutes.mapLive),
                      ),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SosButton(
                              onTriggered: () =>
                                  context.push('${AppRoutes.newRequest}?sos=1'),
                            ),
                          ),
                        ),
                      ),
                      GlassCard(
                        radius: AtgRadii.cardLg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            DockTile(
                              icon: Icons.build_rounded,
                              label: 'Mechanic',
                              onTap: () =>
                                  context.push(AppRoutes.nearbyMechanics),
                            ),
                            DockTile(
                              icon: Icons.local_hospital_rounded,
                              label: 'Ambulance',
                              color: AtgColors.red,
                              onTap: () => context.push('/emergency'),
                            ),
                            DockTile(
                              icon: Icons.local_gas_station_rounded,
                              label: 'Fuel',
                              onTap: () => context.push('/fuel/stations'),
                            ),
                            DockTile(
                              icon: Icons.call_rounded,
                              label: 'Call',
                              onTap: () => _call(context, ref),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      ChatbotBubble(
                        onReply: (reply) =>
                            context.push('/chatbot?start=${reply.id}'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.greeting,
    required this.name,
    required this.fullName,
    required this.hasUnread,
    required this.onAvatar,
  });

  final String greeting;
  final String name;
  final String fullName;
  final bool hasUnread;
  final VoidCallback onAvatar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting, style: AtgText.caption(size: 13)),
                const SizedBox(height: 2),
                Text('$name, you’re not alone', style: AtgText.headline(26)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Stack(
            clipBehavior: Clip.none,
            children: [
              AvatarBadge(name: fullName, onTap: onAvatar),
              if (hasUnread)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Semantics(
                    label: 'New messages',
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: AtgColors.red,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VehicleChip extends StatelessWidget {
  const _VehicleChip({
    required this.vehicle,
    required this.loading,
    required this.location,
    required this.onTap,
    required this.onLive,
  });

  final Vehicle? vehicle;
  final bool loading;
  final LocationState location;
  final VoidCallback onTap;
  final VoidCallback onLive;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final title =
        v?.headline ?? (loading ? 'Loading your garage…' : 'Add your vehicle');
    final subtitle = v == null
        ? (loading ? ' ' : 'Your garage is empty · tap to add')
        : '${v.fuel.label} · ${location.areaText}';

    return GlassCard(
      radius: AtgRadii.cardSm,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: onTap,
      semanticLabel: '$title. $subtitle. Opens your garage.',
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AtgColors.azure, AtgColors.azureLight],
              ),
            ),
            child: Icon(
              v == null ? Icons.add_rounded : vehicleIcon(v.kind),
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AtgText.title(size: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subtitle,
                  style: AtgText.caption(size: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Location ${_liveLabel(location.status)}. Opens the map.',
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onLive,
                child: StatusChip(
                  label: _liveLabel(location.status),
                  dot: location.isReady,
                  color: switch (location.status) {
                    LocationStatus.ready => AtgColors.ok,
                    LocationStatus.locating => AtgColors.azure,
                    _ => AtgColors.red,
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _liveLabel(LocationStatus s) => switch (s) {
    LocationStatus.ready => 'Live',
    LocationStatus.locating => 'Locating',
    LocationStatus.serviceOff => 'Location off',
    LocationStatus.denied || LocationStatus.deniedForever => 'Allow location',
  };
}
