import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/providers/app_providers.dart';
import 'app/theme/app_appearance.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(preferences),
    ],
  );
  // Resolve the wallpaper palette before the first frame, so the app opens
  // already wearing it instead of flashing the fallback seed.
  await container.read(systemSeedsProvider.future);
  runApp(
    UncontrolledProviderScope(container: container, child: const GqekApp()),
  );
}
