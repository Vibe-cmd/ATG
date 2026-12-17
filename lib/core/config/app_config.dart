import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which family of service implementations the app uses.
///
/// `demo` uses simulated services everywhere (including the dialer, which
/// must never dial a real number). `live` uses real services where they exist.
enum SimProfile {
  demo,
  live;

  static SimProfile parse(String raw) =>
      raw.trim().toLowerCase() == 'live' ? SimProfile.live : SimProfile.demo;

  String get label => this == SimProfile.demo ? 'Demo' : 'Live';
}

/// Build-time configuration, read from `--dart-define-from-file=env/dev.json`.
///
/// Only the Supabase anon key is used in the app. The service-role key must
/// never be placed here.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.simProfile,
    this.tileUrl = defaultTileUrl,
    this.demoPassword = '',
    this.demoEmailDomain = defaultDemoEmailDomain,
  });

  /// Demo accounts are `demo_client@<this domain>` and so on. `example.com` is
  /// reserved for documentation, so it can never be a real person's address.
  static const defaultDemoEmailDomain = 'example.com';

  static const defaultTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  final String supabaseUrl;
  final String supabaseAnonKey;
  final SimProfile simProfile;

  /// Map tile URL template. A config value so a paler style can be swapped in.
  final String tileUrl;

  /// The one password shared by the demo accounts. Set only in the ignored
  /// `env/dev.json`; empty means the Director cannot sign in as a demo account.
  final String demoPassword;
  final String demoEmailDomain;

  factory AppConfig.fromEnvironment() => AppConfig(
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    simProfile: SimProfile.parse(
      const String.fromEnvironment('SIM_PROFILE', defaultValue: 'demo'),
    ),
    tileUrl: const String.fromEnvironment(
      'TILE_URL',
      defaultValue: defaultTileUrl,
    ),
    demoPassword: const String.fromEnvironment('DEMO_PASSWORD'),
    demoEmailDomain: const String.fromEnvironment(
      'DEMO_EMAIL_DOMAIN',
      defaultValue: defaultDemoEmailDomain,
    ),
  );

  /// True when real Supabase values were supplied (not empty, not the
  /// placeholders from `env/dev.example.json`).
  bool get isConfigured =>
      supabaseUrl.startsWith('https://') &&
      !supabaseUrl.contains('YOUR-PROJECT') &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseAnonKey.contains('YOUR-ANON-KEY');
}

/// Overridden in `main.dart` (and in tests) with the real config.
final appConfigProvider = Provider<AppConfig>(
  (ref) => const AppConfig(
    supabaseUrl: '',
    supabaseAnonKey: '',
    simProfile: SimProfile.demo,
  ),
);

/// The active simulation profile. Starts from [AppConfig.simProfile] and can be
/// switched at runtime from the demo menu.
class SimProfileController extends Notifier<SimProfile> {
  @override
  SimProfile build() => ref.watch(appConfigProvider).simProfile;

  void set(SimProfile profile) => state = profile;
}

final simProfileProvider = NotifierProvider<SimProfileController, SimProfile>(
  SimProfileController.new,
);
