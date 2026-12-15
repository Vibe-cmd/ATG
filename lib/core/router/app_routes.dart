import '../models/app_role.dart';

/// Every route in the app (DESIGN.md section 4). Routes for later phases are
/// registered now as "coming soon" screens so the role redirect and deep
/// links already know them.
abstract final class AppRoutes {
  // Auth and startup
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const signup = '/signup';
  static const otp = '/otp';
  static const login = '/login';

  // Shared
  static const inbox = '/inbox';
  static const profile = '/profile';
  static const demo = '/demo';
  static const gallery = '/gallery';
  static const mapSpike = '/map/spike';
  static const mapLive = '/map/live';

  // Client
  static const home = '/home';
  static const garage = '/garage';
  static const nearbyMechanics = '/map/mechanics';
  static const newRequest = '/request/new';

  /// The searching, accepted and live-job screen of one request.
  static String request(String id) => '/request/$id';

  /// `id` is a vehicle id, or `new` for the add form.
  static String vehicle(String id) => '/garage/vehicle/$id';

  // Mechanic
  static const mechanicDashboard = '/m/dashboard';
  static const mechanicOnboarding = '/m/onboarding';
  static const mechanicProfile = '/m/profile';

  /// A mechanic's view of one request: the offer card, then the unlocked job.
  static String mechanicRequest(String id) => '/m/request/$id';

  // Admin
  static const adminQueue = '/a/queue';
  static String adminMechanic(String id) => '/a/mechanic/$id';

  /// The landing route for each active role.
  static String homeFor(AppRole role) => switch (role) {
    AppRole.client => home,
    AppRole.mechanic => mechanicDashboard,
    AppRole.admin => adminQueue,
  };
}

class FutureRoute {
  const FutureRoute(this.path, this.title, this.phase);

  final String path;
  final String title;
  final int phase;
}

/// Routes whose screens arrive in later phases.
const futureRoutes = <FutureRoute>[
  FutureRoute('/fuel/stations', 'Fuel stations', 5),
  FutureRoute('/fuel/delivery', 'Fuel delivery', 5),
  FutureRoute('/emergency', 'Emergency', 5),
  FutureRoute('/chatbot', 'Chatbot', 5),
  FutureRoute('/history', 'History', 4),
  FutureRoute('/history/:id', 'Job details', 4),
  FutureRoute('/settings/crash', 'Crash detection', 6),
  FutureRoute('/m/job/:id', 'Active job', 4),
  FutureRoute('/m/history', 'Mechanic history', 4),
  FutureRoute('/a/analytics', 'Analytics', 6),
  FutureRoute('/a/requests', 'All requests', 6),
  FutureRoute('/a/master', 'Master data', 5),
];
