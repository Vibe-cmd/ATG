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
  static const demoChecklist = '/demo/checklist';
  static const gallery = '/gallery';
  static const mapSpike = '/map/spike';
  static const mapLive = '/map/live';

  // Client
  static const home = '/home';
  static const garage = '/garage';
  static const nearbyMechanics = '/map/mechanics';
  static const newRequest = '/request/new';
  static const chatbot = '/chatbot';
  static const emergency = '/emergency';
  static const fuelStations = '/fuel/stations';
  static const fuelDelivery = '/fuel/delivery';
  static const crashSettings = '/settings/crash';
  static const crashCountdown = '/crash/countdown';

  /// The searching, accepted and live-job screen of one request.
  static String request(String id) => '/request/$id';

  /// The chat of one job (client side).
  static String requestChat(String id) => '/request/$id/chat';

  /// The payment screen of a finished job (client side).
  static String requestPay(String id) => '/request/$id/pay';

  static const history = '/history';

  /// A finished job in the client's history.
  static String historyEntry(String id) => '/history/$id';

  /// `id` is a vehicle id, or `new` for the add form.
  static String vehicle(String id) => '/garage/vehicle/$id';

  // Mechanic
  static const mechanicDashboard = '/m/dashboard';
  static const mechanicOnboarding = '/m/onboarding';
  static const mechanicProfile = '/m/profile';

  /// A mechanic's view of one request: the offer card, then the unlocked job.
  static String mechanicRequest(String id) => '/m/request/$id';

  /// The mechanic's working screen for an accepted job.
  static String mechanicJob(String id) => '/m/job/$id';
  static String mechanicJobChat(String id) => '/m/job/$id/chat';
  static String mechanicJobQuote(String id) => '/m/job/$id/quote';
  static const mechanicHistory = '/m/history';
  static String mechanicHistoryEntry(String id) => '/m/history/$id';

  // Admin
  static const adminQueue = '/a/queue';
  static const adminMaster = '/a/master';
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
  FutureRoute('/a/analytics', 'Analytics', 6),
  FutureRoute('/a/requests', 'All requests', 6),
];
