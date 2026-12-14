import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import '../core/theme/foodbridge_theme.dart';
import '../features/notifications/data/push.dart';
import '../shared/providers.dart';
import 'router.dart';

class FoodBridgeApp extends ConsumerStatefulWidget {
  const FoodBridgeApp({super.key});
  @override
  ConsumerState<FoodBridgeApp> createState() => _FoodBridgeAppState();
}

class _FoodBridgeAppState extends ConsumerState<FoodBridgeApp> {
  StreamSubscription<AuthState>? auth;
  StreamSubscription<String>? tokens;
  @override
  void initState() {
    super.initState();
    if (Config.configured) {
      auth = Supabase.instance.client.auth.onAuthStateChange.listen((change) {
        if (change.event == AuthChangeEvent.passwordRecovery && mounted) {
          ref.read(routerProvider).go('/recovery');
        }
      }, onError: (Object _) {});
    }
    if (pushAvailable) {
      // ignore: deprecated_member_use
      tokens = FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
        final g = ref.read(cloudProvider);
        if (g?.userId == null) return;
        try {
          await g!.write('register_device', {'token': token});
        } catch (_) {}
      }, onError: (Object _) {});
    }
  }

  @override
  void dispose() {
    auth?.cancel();
    tokens?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Config.configured) {
      ref.listen(onlineProvider, (_, status) async {
        if (status.value != true) return;
        final gateway = ref.read(cloudProvider);
        if (gateway != null &&
            await ref.read(savedOutboxProvider).flush(gateway) &&
            mounted) {
          ref.invalidate(queryProvider);
        }
      });
    }
    return MaterialApp.router(
      title: 'FoodBridge',
      debugShowCheckedModeBanner: false,
      theme: foodbridgeTheme(Brightness.light),
      darkTheme: foodbridgeTheme(Brightness.dark),
      themeMode: ref.watch(themeProvider),
      locale: ref.watch(localeProvider),
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('bn')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      routerConfig: ref.watch(routerProvider),
    );
  }
}
