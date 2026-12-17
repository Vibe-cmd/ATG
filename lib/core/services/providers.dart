import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import 'crash_sensor_service.dart';
import 'dialer_service.dart';
import 'document_image_source.dart';
import 'location_service.dart';
import 'media_service.dart';
import 'otp_service.dart';
import 'payment_service.dart';
import 'places_service.dart';
import 'realtime_service.dart';
import 'routing_service.dart';
import 'sms_outbox_store.dart';
import 'sms_service.dart';

/// Every outside dependency is chosen here, from the active [SimProfile]
/// (DESIGN.md section 6). Features read these providers and never build a
/// service themselves, so tests and the Demo menu can swap them.

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

// Location -----------------------------------------------------------------

/// The one simulated location. The Demo menu moves it.
final simLocationServiceProvider = Provider<SimLocationService>((ref) {
  final service = SimLocationService();
  ref.onDispose(service.dispose);
  return service;
});

final liveLocationServiceProvider = Provider<LiveLocationService>((ref) {
  final service = LiveLocationService();
  ref.onDispose(service.dispose);
  return service;
});

final locationServiceProvider = Provider<LocationService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => ref.watch(simLocationServiceProvider),
    SimProfile.live => ref.watch(liveLocationServiceProvider),
  };
});

// Routing and places -------------------------------------------------------

final routingServiceProvider = Provider<RoutingService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => const StraightLineRoutingService(),
    SimProfile.live => FallbackRoutingService(
      OsrmRoutingService(),
      const StraightLineRoutingService(),
    ),
  };
});

/// Demo: the bundled list only, so it behaves the same with the network on or
/// off. Live: Overpass first, the bundled list when it is slow or unreachable.
final placesServiceProvider = Provider<PlacesService>((ref) {
  final bundled = CachedPlacesService.bundled();
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => bundled,
    SimProfile.live => FallbackPlacesService(OverpassPlacesService(), bundled),
  };
});

// SMS and OTP --------------------------------------------------------------

final smsOutboxStoreProvider = Provider<SmsOutboxStore>(
  (ref) => SupabaseSmsOutboxStore(ref.watch(supabaseClientProvider)),
);

final smsServiceProvider = Provider<SmsService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => SimulatedSmsService(ref.watch(smsOutboxStoreProvider)),
    SimProfile.live => LiveSmsService(),
  };
});

/// The OTP service keeps the pending code in memory, so it is kept alive for
/// the whole app run and rebuilt only when the profile changes.
final otpServiceProvider = Provider<OtpService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => SimulatedOtpService(ref.watch(smsServiceProvider)),
    SimProfile.live => LiveOtpService(),
  };
});

// Payment, realtime, crash sensor -----------------------------------------

final paymentServiceProvider = Provider<PaymentService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => SimulatedPaymentService(),
    SimProfile.live => LivePaymentService(),
  };
});

final realtimeServiceProvider = Provider<RealtimeService>(
  (ref) => SupabaseRealtimeService(ref.watch(supabaseClientProvider)),
);

final simImpactSensorProvider = Provider<SimulatedImpactSensor>((ref) {
  final sensor = SimulatedImpactSensor();
  ref.onDispose(sensor.dispose);
  return sensor;
});

/// Demo: the phone's own accelerometer (a firm shake counts) and the simulated
/// sensor (the Demo Director's impact button). Live: the accelerometer only.
final crashSensorServiceProvider = Provider<CrashSensorService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => MergedCrashSensor([
      ref.watch(simImpactSensorProvider),
      AccelerometerCrashSensor(),
    ]),
    SimProfile.live => AccelerometerCrashSensor(),
  };
});

// Dialer -------------------------------------------------------------------

final demoDialerProvider = Provider<DemoDialer>((ref) {
  final dialer = DemoDialer();
  ref.onDispose(dialer.dispose);
  return dialer;
});

/// Safety rule: the demo profile always gets the [DemoDialer].
final dialerServiceProvider = Provider<DialerService>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => ref.watch(demoDialerProvider),
    SimProfile.live => const UrlLauncherDialer(),
  };
});

// Verification images -------------------------------------------------------

/// Demo profile: bundled sample images (documents are dummy images). Live
/// profile: gallery and camera.
final documentImageSourceProvider = Provider<DocumentImageSource>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => const SimulatedDocumentImageSource(),
    SimProfile.live => LiveDocumentImageSource(),
  };
});

// Request photo and voice note ------------------------------------------------

/// Demo profile: a bundled sample photo and a generated voice note, so the
/// flow can be shown indoors. Live profile: the camera, gallery and microphone.
final photoPickerProvider = Provider<PhotoPicker>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => const SimulatedPhotoPicker(),
    SimProfile.live => LivePhotoPicker(),
  };
});

/// A new recorder for each use; it is disposed with its owner.
final voiceRecorderFactoryProvider = Provider<VoiceRecorder Function()>((ref) {
  return switch (ref.watch(simProfileProvider)) {
    SimProfile.demo => SimulatedVoiceRecorder.new,
    SimProfile.live => LiveVoiceRecorder.new,
  };
});

final voicePlayerFactoryProvider = Provider<VoicePlayer Function()>(
  (ref) => AudioplayersVoicePlayer.new,
);
