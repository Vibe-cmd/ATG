import 'package:atg/app.dart';
import 'package:atg/core/config/app_config.dart';
import 'package:atg/core/services/crash_providers.dart';
import 'package:atg/core/services/demo_providers.dart';
import 'package:atg/core/services/demo_repository.dart';
import 'package:atg/core/services/crash_sensor_service.dart';
import 'package:atg/core/services/emergency_providers.dart';
import 'package:atg/core/services/fuel_providers.dart';
import 'package:atg/core/services/garage_providers.dart';
import 'package:atg/core/services/job_providers.dart';
import 'package:atg/core/services/mechanic_providers.dart';
import 'package:atg/core/services/places_service.dart';
import 'package:atg/core/services/providers.dart';
import 'package:atg/core/services/request_providers.dart';
import 'package:atg/core/services/realtime_service.dart';
import 'package:atg/core/services/routing_service.dart';
import 'package:atg/core/services/session_providers.dart';
import 'package:atg/features/chatbot/domain/chatbot_flows.dart';
import 'package:atg/features/chatbot/providers/chatbot_providers.dart';

import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'fake_crash.dart';
import 'fake_demo.dart';
import 'fake_jobs.dart';
import 'fake_media.dart';
import 'fake_places.dart';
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

  /// The emergency numbers and the log of emergency calls.
  late final emergencyRepo = FakeEmergencyRepository();

  /// Crash settings and the crash log, with a clock the tests move by hand:
  /// [crashNow] advances only through [advanceCrashClock].
  late final crashRepo = FakeCrashRepository();
  DateTime crashNow = DateTime.utc(2026, 12, 17, 12);

  /// The simulated sensor the Director button and the tests drive. It also
  /// replaces the phone accelerometer, which does not exist in a test.
  final impactSensor = SimulatedImpactSensor();

  /// The Director's server calls (seed, reset, bot steps).
  late DemoRepository demoRepo = FakeDemoRepository();

  /// The shared password of the demo accounts (empty: not configured).
  String demoPassword = '';

  /// Overrides a test adds on top of the defaults (they win).
  List<Override> extraOverrides = const [];

  /// The demo fuel rates; they are the rates the fake requests charge.
  late final fuelRepo = FakeFuelRepository(requestRepo);

  /// Photos and voice notes in the request-media bucket.
  late final mediaRepo = FakeRequestMediaRepository(backend, requestRepo);
  final photoPicker = FakePhotoPicker();
  final voiceRecorder = FakeVoiceRecorder();
  final voicePlayer = FakeVoicePlayer();

  /// What the broadcast channel carried, and a way to inject positions.
  final realtime = InMemoryRealtimeService();

  List<Override> get overrides => [
    appConfigProvider.overrideWithValue(
      AppConfig(
        supabaseUrl: 'https://test.supabase.co',
        supabaseAnonKey: 'test-key',
        simProfile: SimProfile.demo,
        demoPassword: demoPassword,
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
    emergencyRepositoryProvider.overrideWithValue(emergencyRepo),
    fuelRepositoryProvider.overrideWithValue(fuelRepo),
    crashRepositoryProvider.overrideWithValue(crashRepo),
    demoRepositoryProvider.overrideWithValue(demoRepo),
    simImpactSensorProvider.overrideWithValue(impactSensor),
    crashSensorServiceProvider.overrideWithValue(impactSensor),
    crashClockProvider.overrideWithValue(() => crashNow),
    requestMediaRepositoryProvider.overrideWithValue(mediaRepo),
    photoPickerProvider.overrideWithValue(photoPicker),
    voiceRecorderFactoryProvider.overrideWithValue(() => voiceRecorder),
    voicePlayerFactoryProvider.overrideWithValue(() => voicePlayer),
    placesServiceProvider.overrideWithValue(
      CachedPlacesService.fixed(samplePlaces()),
    ),
    jobRoutingServiceProvider.overrideWithValue(
      const StraightLineRoutingService(),
    ),
    // Read the file directly: the asset bundle needs real time that the
    // widget tests do not give it. A separate test checks the bundle itself.
    // On a device (integration tests) there is no such file, so the bundle,
    // which has real time there, is the fallback.
    chatbotFlowsProvider.overrideWith((ref) async {
      final file = File('assets/chatbot/flows.json');
      return ChatbotFlows.parse(
        file.existsSync()
            ? file.readAsStringSync()
            : await rootBundle.loadString('assets/chatbot/flows.json'),
      );
    }),
    ...extraOverrides,
  ];

  Future<void> pump(WidgetTester tester) async {
    profileRepoSetup?.call(profileRepo);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    addTearDown(impactSensor.dispose);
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

  /// Moves the crash clock and the widget clock forward together, in 100 ms
  /// steps, so sensor timers, the controller ticker and the detector agree.
  Future<void> advanceCrashClock(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      crashNow = crashNow.add(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Unmounts the app so timers owned by widgets are cancelled.
  static Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }
}
