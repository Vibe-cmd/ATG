import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'demo_repository.dart';
import 'providers.dart';

final demoRepositoryProvider = Provider<DemoRepository>(
  (ref) => SupabaseDemoRepository(ref.watch(supabaseClientProvider)),
);
