import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/admin/screens/admin_master_screen.dart';
import '../../features/admin/screens/admin_mechanic_screen.dart';
import '../../features/admin/screens/admin_queue_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/otp_screen.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/auth/screens/welcome_screen.dart';
import '../../features/billing/screens/payment_screen.dart';
import '../../features/chat/screens/chat_screen.dart';
import '../../features/chatbot/screens/chatbot_screen.dart';
import '../../features/crash/screens/crash_countdown_screen.dart';
import '../../features/crash/screens/crash_settings_screen.dart';
import '../../features/demo/screens/demo_menu_screen.dart';
import '../../features/demo/screens/presenter_checklist_screen.dart';
import '../../features/emergency/screens/emergency_screen.dart';
import '../../features/gallery/screens/gallery_screen.dart';
import '../../features/fuel/screens/fuel_delivery_screen.dart';
import '../../features/fuel/screens/fuel_stations_screen.dart';
import '../../features/garage/screens/garage_screen.dart';
import '../../features/garage/screens/vehicle_screen.dart';
import '../../features/history/screens/history_detail_screen.dart';
import '../../features/history/screens/history_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/inbox/screens/inbox_screen.dart';
import '../../features/map/screens/live_map_screen.dart';
import '../../features/map/screens/map_spike_screen.dart';
import '../../features/mechanics/screens/nearby_mechanics_screen.dart';
import '../../features/mechanic/screens/mechanic_dashboard_screen.dart';
import '../../features/mechanic/screens/mechanic_job_screen.dart';
import '../../features/mechanic/screens/mechanic_profile_screen.dart';
import '../../features/mechanic/screens/mechanic_request_screen.dart';
import '../../features/mechanic/screens/onboarding_screen.dart';
import '../../features/mechanic/screens/quote_builder_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/requests/screens/request_builder_screen.dart';
import '../../features/requests/screens/request_screen.dart';
import '../models/place.dart';
import '../models/request_models.dart';
import '../services/session_providers.dart';
import '../widgets/coming_soon_screen.dart';
import 'app_routes.dart';
import 'route_guard.dart';

/// Re-runs the router redirect whenever the session or profile changes.
class _SessionRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionRefresh();
  ref.listen(sessionUserIdProvider, (_, _) => refresh.ping());
  ref.listen(profileProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  RouteGate gate() {
    final session = ref.read(sessionUserIdProvider);
    final profile = ref.read(profileProvider);
    final signedIn = session.value != null;
    return RouteGate(
      sessionLoading: session.isLoading,
      signedIn: signedIn,
      profileLoading: signedIn && profile.isLoading,
      profile: profile.value,
    );
  }

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => resolveRedirect(state.uri.toString(), gate()),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => AppRoutes.splash),
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(path: AppRoutes.signup, builder: (_, _) => const SignupScreen()),
      GoRoute(path: AppRoutes.otp, builder: (_, _) => const OtpScreen()),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: AppRoutes.home, builder: (_, _) => const HomeScreen()),
      GoRoute(path: AppRoutes.inbox, builder: (_, _) => const InboxScreen()),
      GoRoute(
        path: AppRoutes.profile,
        builder: (_, _) => const ProfileScreen(),
      ),
      GoRoute(path: AppRoutes.demo, builder: (_, _) => const DemoMenuScreen()),
      GoRoute(
        path: AppRoutes.demoChecklist,
        builder: (_, _) => const PresenterChecklistScreen(),
      ),
      GoRoute(
        path: AppRoutes.gallery,
        builder: (_, _) => const GalleryScreen(),
      ),
      GoRoute(
        path: AppRoutes.mapSpike,
        builder: (_, _) => const MapSpikeScreen(),
      ),
      GoRoute(
        path: AppRoutes.mapLive,
        builder: (_, _) => const LiveMapScreen(),
      ),
      GoRoute(path: AppRoutes.garage, builder: (_, _) => const GarageScreen()),
      GoRoute(
        path: '/garage/vehicle/:id',
        builder: (_, state) =>
            VehicleScreen(vehicleId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.nearbyMechanics,
        builder: (_, state) => NearbyMechanicsScreen(
          problem: Problem.tryParse(state.uri.queryParameters['problem']),
        ),
      ),
      GoRoute(
        path: AppRoutes.newRequest,
        builder: (_, state) {
          final q = state.uri.queryParameters;
          final extra = state.extra;
          return RequestBuilderScreen(
            sos: q['sos'] == '1',
            mechanicId: q['mechanic'],
            mechanicName: q['name'],
            problem: Problem.tryParse(q['problem']),
            // The chatbot hands its triage note over as `extra`.
            triage: extra is Map<String, dynamic> ? extra : const {},
          );
        },
      ),
      GoRoute(
        path: AppRoutes.fuelDelivery,
        builder: (_, state) => FuelDeliveryScreen(
          initial: FuelOption.tryParse(state.uri.queryParameters['fuel']),
        ),
      ),
      GoRoute(
        path: AppRoutes.fuelStations,
        builder: (_, state) => FuelStationsScreen(
          initial: FuelOption.tryParse(state.uri.queryParameters['fuel']),
        ),
      ),
      GoRoute(
        path: AppRoutes.emergency,
        builder: (_, _) => const EmergencyScreen(),
      ),
      GoRoute(
        path: AppRoutes.crashSettings,
        builder: (_, _) => const CrashSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.crashCountdown,
        builder: (_, _) => const CrashCountdownScreen(),
      ),
      GoRoute(
        path: AppRoutes.chatbot,
        builder: (_, state) =>
            ChatbotScreen(start: state.uri.queryParameters['start']),
      ),
      GoRoute(
        path: '/request/:id',
        builder: (_, state) =>
            RequestScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/request/:id/chat',
        builder: (_, state) =>
            ChatScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/request/:id/pay',
        builder: (_, state) =>
            PaymentScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.history,
        builder: (_, _) => const HistoryScreen(asMechanic: false),
      ),
      GoRoute(
        path: '/history/:id',
        builder: (_, state) => HistoryDetailScreen(
          requestId: state.pathParameters['id']!,
          asMechanic: false,
        ),
      ),
      GoRoute(
        path: '/m/job/:id',
        builder: (_, state) =>
            MechanicJobScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/m/job/:id/chat',
        builder: (_, state) =>
            ChatScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/m/job/:id/quote',
        builder: (_, state) =>
            QuoteBuilderScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.mechanicHistory,
        builder: (_, _) => const HistoryScreen(asMechanic: true),
      ),
      GoRoute(
        path: '/m/history/:id',
        builder: (_, state) => HistoryDetailScreen(
          requestId: state.pathParameters['id']!,
          asMechanic: true,
        ),
      ),
      GoRoute(
        path: '/m/request/:id',
        builder: (_, state) =>
            MechanicRequestScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.mechanicDashboard,
        builder: (_, _) => const MechanicDashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.mechanicOnboarding,
        builder: (_, _) => const MechanicOnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.mechanicProfile,
        builder: (_, _) => const MechanicProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminQueue,
        builder: (_, _) => const AdminQueueScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminMaster,
        builder: (_, _) => const AdminMasterScreen(),
      ),
      GoRoute(
        path: '/a/mechanic/:id',
        builder: (_, state) =>
            AdminMechanicScreen(mechanicId: state.pathParameters['id']!),
      ),
      for (final r in futureRoutes)
        GoRoute(
          path: r.path,
          builder: (_, _) => ComingSoonScreen(title: r.title, phase: r.phase),
        ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
