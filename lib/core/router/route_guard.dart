import '../models/app_role.dart';
import '../models/profile.dart';
import 'app_routes.dart';

/// What the redirect needs to know about the session.
class RouteGate {
  const RouteGate({
    required this.signedIn,
    required this.profileLoading,
    required this.profile,
    this.sessionLoading = false,
  });

  const RouteGate.signedOut()
    : signedIn = false,
      sessionLoading = false,
      profileLoading = false,
      profile = null;

  /// The stored session is still being restored at app start.
  final bool sessionLoading;
  final bool signedIn;
  final bool profileLoading;
  final Profile? profile;
}

/// Which part of the app a path belongs to.
enum RouteArea { shared, client, mechanic, admin }

const _entryPaths = {
  '/',
  AppRoutes.splash,
  AppRoutes.welcome,
  AppRoutes.signup,
  AppRoutes.login,
  AppRoutes.otp,
};

const _publicPaths = {AppRoutes.welcome, AppRoutes.signup, AppRoutes.login};

/// Reachable in every state, for development and the presenter.
const _alwaysPaths = {
  AppRoutes.demo,
  AppRoutes.demoChecklist,
  AppRoutes.gallery,
  AppRoutes.mapSpike,
};

const _sharedPaths = {
  AppRoutes.inbox,
  AppRoutes.profile,
  // Crash detection acts on whichever role is active, so its two screens are
  // shared.
  AppRoutes.crashSettings,
  AppRoutes.crashCountdown,
  // Any verified user may start (or fix) a mechanic registration, whichever
  // role is active; the server adds the role when it is submitted.
  AppRoutes.mechanicOnboarding,
  ..._entryPaths,
  ..._alwaysPaths,
};

RouteArea routeAreaOf(String path) {
  if (_sharedPaths.contains(path)) return RouteArea.shared;
  if (path.startsWith('/m/')) return RouteArea.mechanic;
  if (path.startsWith('/a/')) return RouteArea.admin;
  return RouteArea.client;
}

RouteArea _areaOfRole(AppRole role) => switch (role) {
  AppRole.client => RouteArea.client,
  AppRole.mechanic => RouteArea.mechanic,
  AppRole.admin => RouteArea.admin,
};

/// The single redirect rule (pure, so it is unit tested). Returns the path to
/// go to, or null to stay where we are.
///
/// 0. Session still restoring: the splash screen.
/// 1. Signed out: only welcome, sign-up and login (plus dev routes).
/// 2. Signed in, profile not ready: the splash screen.
/// 3. Phone not verified: the OTP screen (and the inbox that shows the code).
/// 4. Verified: leave the auth screens for the active role's home, and keep
///    each role inside its own area.
String? resolveRedirect(String location, RouteGate gate) {
  final path = Uri.parse(location).path;

  if (_alwaysPaths.contains(path)) return null;

  if (gate.sessionLoading) {
    return path == AppRoutes.splash ? null : AppRoutes.splash;
  }

  if (!gate.signedIn) {
    return _publicPaths.contains(path) ? null : AppRoutes.welcome;
  }

  final profile = gate.profile;
  if (gate.profileLoading || profile == null) {
    return path == AppRoutes.splash ? null : AppRoutes.splash;
  }

  if (!profile.phoneVerified) {
    // The inbox must stay reachable: that is where the OTP code is shown.
    final allowed = path == AppRoutes.otp || path == AppRoutes.inbox;
    return allowed ? null : AppRoutes.otp;
  }

  final home = AppRoutes.homeFor(profile.activeRole);
  if (_entryPaths.contains(path)) return home;

  final area = routeAreaOf(path);
  if (area != RouteArea.shared && area != _areaOfRole(profile.activeRole)) {
    return home;
  }
  return null;
}
