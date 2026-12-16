import 'package:atg/app.dart';
import 'package:atg/core/config/app_config.dart';
import 'package:atg/core/services/garage_providers.dart';
import 'package:atg/core/services/job_providers.dart';
import 'package:atg/core/services/mechanic_providers.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/services/request_providers.dart';
import 'package:atg/core/services/realtime_service.dart';
import 'package:atg/core/services/routing_service.dart';
import 'package:atg/core/services/session_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'fake_jobs.dart';
import 'fake_requests.dart';
import 'fakes.dart';

/// Builds the whole app on top of a [FakeBackend], so screens, router and
/// providers run for real while nothing touches the network.
class AppHarness {
  AppHarness({FakeBackend? backend, this.profileRepoSetup})
    : backend = backend ?? FakeBackend();

  final FakeBackend backend;
  final void Function(FakeProfileRepository repo)? profileRepoSetup;
  late final profileRepo = FakeProfileRepository(backend);

  /// The mechanics the nearby map and the request fakes know about.
  late final nearbyRepo = FakeNearbyRepository(sampleMechanics());
  late final requestRepo = FakeRequestRepository(backend, nearbyRepo.mechanics);

  /// The job rules (chat, quotes, payments) in memory.
  late final jobRepo = FakeJobRepository(backend, requestRepo);

  /// What the broadcast channel carried, and a way to inject positions.
  final realtime = InMemoryRealtimeService();

  List<Override> get overrides => [
    appConfigProvider.overrideWithValue(
      const AppConfig(
        supabaseUrl: 'https://test.supabase.co',
        supabaseAnonKey: 'test-key',
        simProfile: SimProfile.demo,
      ),
    ),
    authRepositoryProvider.overrideWithValue(FakeAuthRepository(backend)),
    profileRepositoryProvider.overrideWithValue(profileRepo),
    smsOutboxStoreProvider.overrideWithValue(FakeSmsStore(backend)),
    backendServiceProvider.overrideWithValue(FakeBackendService()),
    vehicleRepositoryProvider.overrideWithValue(FakeVehicleRepository(backend)),
    mechanicRepositoryProvider.overrideWithValue(
      FakeMechanicRepository(backend, null),
    ),
    adminRepositoryProvider.overrideWithValue(FakeAdminRepository(backend)),
    documentImageSourceProvider.overrideWithValue(FakeImageSource()),
    nearbyRepositoryProvider.overrideWithValue(nearbyRepo),
    requestRepositoryProvider.overrideWithValue(requestRepo),
    jobRepositoryProvider.overrideWithValue(jobRepo),
    realtimeServiceProvider.overrideWithValue(realtime),
    jobRoutingServiceProvider.overrideWithValue(
      const StraightLineRoutingService(),
    ),
  ];

  Future<void> pump(WidgetTester tester) async {
    profileRepoSetup?.call(profileRepo);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: overrides,
        child: const AtgApp(),
      ),
    );
    await settle(tester);
  }

  /// Waits for async work and animations without hanging on spinners.
  static Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Unmounts the app so timers owned by widgets are cancelled.
  static Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }
}
