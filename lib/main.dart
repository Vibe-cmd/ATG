import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final config = AppConfig.fromEnvironment();
  if (config.isConfigured) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      // The dashboard's "publishable" key (sb_publishable_...), or the legacy
      // anon key. It is public by design; never use the service-role key.
      publishableKey: config.supabaseAnonKey,
    );
  }

  runApp(
    ProviderScope(
      // A failed load shows a retry card; do not silently retry in a loop.
      retry: (_, _) => null,
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: config.isConfigured ? const AtgApp() : const ConfigMissingApp(),
    ),
  );
}
