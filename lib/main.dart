import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config.dart';
import 'core/storage/cache.dart';
import 'core/storage/secure_session.dart';
import 'features/donations/data/demo_gateway.dart';
import 'features/donations/data/supabase_gateway.dart';
import 'features/notifications/data/push.dart';
import 'shared/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Config.load();
  final preferences = await SharedPreferences.getInstance();
  final cache = await openCache();
  final demo = DemoGateway(cache);
  await demo.open();
  if (Config.configured) {
    await Supabase.initialize(
      url: Config.url,
      publishableKey: Config.key,
      authOptions: const FlutterAuthClientOptions(
        localStorage: SecureSession(),
      ),
    );
  }
  await initializePush();
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(preferences),
        cacheProvider.overrideWithValue(cache),
        demoProvider.overrideWithValue(demo),
        if (Config.configured)
          cloudProvider.overrideWith((ref) {
            final gateway = SupabaseGateway(Supabase.instance.client);
            ref.onDispose(gateway.dispose);
            return gateway;
          }),
      ],
      child: const FoodBridgeApp(),
    ),
  );
}
