import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/models/profile.dart';
import 'package:atg/core/router/app_routes.dart';
import 'package:atg/core/router/route_guard.dart';
import 'package:flutter_test/flutter_test.dart';

Profile profile({
  bool verified = true,
  List<AppRole> roles = const [AppRole.client],
  AppRole active = AppRole.client,
}) => Profile(
  id: 'u1',
  fullName: 'Test',
  roles: roles,
  activeRole: active,
  phoneVerified: verified,
);

RouteGate signedIn(Profile p) =>
    RouteGate(signedIn: true, profileLoading: false, profile: p);

void main() {
  group('signed out', () {
    const gate = RouteGate.signedOut();
    test('may see welcome, sign-up and login', () {
      for (final path in [
        AppRoutes.welcome,
        AppRoutes.signup,
        AppRoutes.login,
      ]) {
        expect(resolveRedirect(path, gate), isNull, reason: path);
      }
    });
    test('is sent to welcome from everything else', () {
      for (final path in [
        AppRoutes.home,
        AppRoutes.otp,
        AppRoutes.inbox,
        AppRoutes.profile,
        AppRoutes.splash,
        '/m/dashboard',
        '/a/queue',
        '/request/42',
      ]) {
        expect(resolveRedirect(path, gate), AppRoutes.welcome, reason: path);
      }
    });
    test('can always reach the demo menu and gallery', () {
      expect(resolveRedirect(AppRoutes.demo, gate), isNull);
      expect(resolveRedirect(AppRoutes.gallery, gate), isNull);
    });
  });

  group('while loading', () {
    test('restoring the session holds on the splash screen', () {
      const gate = RouteGate(
        sessionLoading: true,
        signedIn: false,
        profileLoading: false,
        profile: null,
      );
      expect(resolveRedirect(AppRoutes.welcome, gate), AppRoutes.splash);
      expect(resolveRedirect(AppRoutes.splash, gate), isNull);
    });
    test('loading the profile holds on the splash screen', () {
      const gate = RouteGate(
        signedIn: true,
        profileLoading: true,
        profile: null,
      );
      expect(resolveRedirect(AppRoutes.home, gate), AppRoutes.splash);
      expect(resolveRedirect(AppRoutes.splash, gate), isNull);
    });
    test('a signed-in user with no profile row stays on the splash screen', () {
      const gate = RouteGate(
        signedIn: true,
        profileLoading: false,
        profile: null,
      );
      expect(resolveRedirect(AppRoutes.home, gate), AppRoutes.splash);
    });
    test('the demo menu is reachable while loading', () {
      const gate = RouteGate(
        signedIn: true,
        profileLoading: true,
        profile: null,
      );
      expect(resolveRedirect(AppRoutes.demo, gate), isNull);
    });
  });

  group('phone not verified', () {
    final gate = signedIn(profile(verified: false));
    test('is held on the OTP screen', () {
      expect(resolveRedirect(AppRoutes.otp, gate), isNull);
      expect(resolveRedirect(AppRoutes.home, gate), AppRoutes.otp);
      expect(resolveRedirect(AppRoutes.welcome, gate), AppRoutes.otp);
      expect(resolveRedirect('/m/dashboard', gate), AppRoutes.otp);
    });
    test('can still open the demo menu', () {
      expect(resolveRedirect(AppRoutes.demo, gate), isNull);
    });
    test('can open the inbox, where the OTP code is shown', () {
      expect(resolveRedirect(AppRoutes.inbox, gate), isNull);
    });
    test('cannot open the profile or other shared screens yet', () {
      expect(resolveRedirect(AppRoutes.profile, gate), AppRoutes.otp);
    });
    test('can open the map spike, which only needs simulated location', () {
      expect(resolveRedirect(AppRoutes.mapSpike, gate), isNull);
    });
  });

  group('verified client', () {
    final gate = signedIn(profile());
    test('leaves the auth screens for home', () {
      for (final path in [
        '/',
        AppRoutes.splash,
        AppRoutes.welcome,
        AppRoutes.signup,
        AppRoutes.login,
        AppRoutes.otp,
      ]) {
        expect(resolveRedirect(path, gate), AppRoutes.home, reason: path);
      }
    });
    test('stays on client and shared routes', () {
      for (final path in [
        AppRoutes.home,
        '/garage',
        '/request/new',
        '/history',
        AppRoutes.inbox,
        AppRoutes.profile,
        AppRoutes.mapSpike,
      ]) {
        expect(resolveRedirect(path, gate), isNull, reason: path);
      }
    });
    test('cannot enter mechanic or admin areas', () {
      expect(resolveRedirect('/m/dashboard', gate), AppRoutes.home);
      expect(resolveRedirect('/m/job/7', gate), AppRoutes.home);
      expect(resolveRedirect('/a/queue', gate), AppRoutes.home);
      expect(resolveRedirect('/a/analytics', gate), AppRoutes.home);
    });
  });

  group('verified admin account', () {
    final both = [AppRole.client, AppRole.admin];
    test('in client mode behaves like a client', () {
      final gate = signedIn(profile(roles: both));
      expect(resolveRedirect(AppRoutes.home, gate), isNull);
      expect(resolveRedirect('/a/queue', gate), AppRoutes.home);
    });
    test(
      'in admin mode is moved to the admin area and out of client routes',
      () {
        final gate = signedIn(profile(roles: both, active: AppRole.admin));
        expect(resolveRedirect(AppRoutes.welcome, gate), AppRoutes.adminQueue);
        expect(resolveRedirect('/a/queue', gate), isNull);
        expect(resolveRedirect(AppRoutes.home, gate), AppRoutes.adminQueue);
        expect(resolveRedirect('/garage', gate), AppRoutes.adminQueue);
        expect(resolveRedirect(AppRoutes.inbox, gate), isNull);
      },
    );
  });

  group('verified mechanic account', () {
    test('in mechanic mode lands on the mechanic dashboard', () {
      final gate = signedIn(
        profile(
          roles: [AppRole.client, AppRole.mechanic],
          active: AppRole.mechanic,
        ),
      );
      expect(
        resolveRedirect(AppRoutes.login, gate),
        AppRoutes.mechanicDashboard,
      );
      expect(resolveRedirect('/m/history', gate), isNull);
      expect(resolveRedirect('/a/queue', gate), AppRoutes.mechanicDashboard);
    });
  });

  group('mechanic registration route', () {
    test('every verified role may open it, wherever they are', () {
      final client = signedIn(profile());
      expect(resolveRedirect(AppRoutes.mechanicOnboarding, client), isNull);
      final mechanic = signedIn(
        profile(
          roles: [AppRole.client, AppRole.mechanic],
          active: AppRole.mechanic,
        ),
      );
      expect(resolveRedirect(AppRoutes.mechanicOnboarding, mechanic), isNull);
    });
    test('a signed-out user is still sent to welcome', () {
      expect(
        resolveRedirect(
          AppRoutes.mechanicOnboarding,
          const RouteGate.signedOut(),
        ),
        AppRoutes.welcome,
      );
    });
    test('garage and map belong to the client area', () {
      expect(routeAreaOf(AppRoutes.garage), RouteArea.client);
      expect(routeAreaOf('/garage/vehicle/abc'), RouteArea.client);
      expect(routeAreaOf(AppRoutes.mapLive), RouteArea.client);
      expect(routeAreaOf('/a/mechanic/abc'), RouteArea.admin);
      expect(routeAreaOf(AppRoutes.mechanicProfile), RouteArea.mechanic);
    });
    test('an admin in admin mode cannot wander into the garage', () {
      final gate = signedIn(
        profile(roles: [AppRole.client, AppRole.admin], active: AppRole.admin),
      );
      expect(
        resolveRedirect('/garage/vehicle/abc', gate),
        AppRoutes.adminQueue,
      );
      expect(resolveRedirect('/a/mechanic/abc', gate), isNull);
    });
  });

  group('routeAreaOf', () {
    test('classifies paths', () {
      expect(routeAreaOf('/m/dashboard'), RouteArea.mechanic);
      expect(routeAreaOf('/a/queue'), RouteArea.admin);
      expect(routeAreaOf('/inbox'), RouteArea.shared);
      expect(routeAreaOf('/profile'), RouteArea.shared);
      expect(routeAreaOf('/home'), RouteArea.client);
      expect(routeAreaOf('/map/mechanics'), RouteArea.client);
    });
  });

  test('query strings do not confuse the redirect', () {
    expect(
      resolveRedirect('/welcome?x=1', const RouteGate.signedOut()),
      isNull,
    );
  });
}
