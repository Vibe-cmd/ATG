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

  // Client
  static const home = '/home';

  // Mechanic
  static const mechanicDashboard = '/m/dashboard';

  // Admin
  static const adminQueue = '/a/queue';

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
  FutureRoute('/garage', 'Garage', 2),
  FutureRoute('/garage/vehicle/:id', 'Vehicle and glovebox', 2),
  FutureRoute('/map/mechanics', 'Nearby mechanics', 3),
  FutureRoute('/request/new', 'New request', 3),
  FutureRoute('/request/:id', 'Live job', 4),
  FutureRoute('/fuel/stations', 'Fuel stations', 5),
  FutureRoute('/fuel/delivery', 'Fuel delivery', 5),
  FutureRoute('/emergency', 'Emergency', 5),
  FutureRoute('/chatbot', 'Chatbot', 5),
  FutureRoute('/history', 'History', 4),
  FutureRoute('/history/:id', 'Job details', 4),
  FutureRoute('/settings/crash', 'Crash detection', 6),
  FutureRoute('/m/onboarding', 'Mechanic onboarding', 2),
  FutureRoute('/m/request/:id', 'Incoming request', 3),
  FutureRoute('/m/job/:id', 'Active job', 4),
  FutureRoute('/m/history', 'Mechanic history', 4),
  FutureRoute('/m/profile', 'Mechanic profile', 2),
  FutureRoute('/a/mechanic/:id', 'Mechanic review', 2),
  FutureRoute('/a/analytics', 'Analytics', 6),
  FutureRoute('/a/requests', 'All requests', 6),
  FutureRoute('/a/master', 'Master data', 5),
];
