import 'dart:convert';

import 'package:flutter/services.dart';

abstract final class Config {
  static const _unset = '\u0000';
  static const _customBackend =
      bool.hasEnvironment('SUPABASE_URL') ||
      bool.hasEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static Map<String, dynamic> _bundled = const {};

  static Future<void> load() async {
    if (_customBackend) return;
    final config = jsonDecode(await rootBundle.loadString('config.json'));
    if (config is Map<String, dynamic>) _bundled = config;
  }

  static String _string(String key, String defined) {
    if (defined != _unset) return defined;
    final value = _bundled[key];
    return value is String ? value : '';
  }

  static String get url => _string(
    'SUPABASE_URL',
    const String.fromEnvironment('SUPABASE_URL', defaultValue: _unset),
  );
  static String get key => _string(
    'SUPABASE_PUBLISHABLE_KEY',
    const String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
      defaultValue: _unset,
    ),
  );
  static const callback = 'org.foodbridge.foodbridge://auth-callback';
  static const maps = bool.fromEnvironment('GOOGLE_MAPS_ENABLED');
  static String get publicBridgeJwt => _string(
    'SUPABASE_BRIDGE_ANON_JWT',
    const String.fromEnvironment(
      'SUPABASE_BRIDGE_ANON_JWT',
      defaultValue: _unset,
    ),
  );
  static bool get firebaseLogin =>
      const bool.hasEnvironment('FIREBASE_EMAIL_SIGN_IN')
      ? const bool.fromEnvironment('FIREBASE_EMAIL_SIGN_IN')
      : _bundled['FIREBASE_EMAIL_SIGN_IN'] == true;
  static String get firebaseProject => _string(
    'FIREBASE_PROJECT_ID',
    const String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: _unset),
  );
  static String get firebaseSender => _string(
    'FIREBASE_SENDER_ID',
    const String.fromEnvironment('FIREBASE_SENDER_ID', defaultValue: _unset),
  );
  static String get firebaseKey => _string(
    'FIREBASE_API_KEY',
    const String.fromEnvironment('FIREBASE_API_KEY', defaultValue: _unset),
  );
  static String get androidApp => _string(
    'FIREBASE_ANDROID_APP_ID',
    const String.fromEnvironment(
      'FIREBASE_ANDROID_APP_ID',
      defaultValue: _unset,
    ),
  );
  static String get iosApp => _string(
    'FIREBASE_IOS_APP_ID',
    const String.fromEnvironment('FIREBASE_IOS_APP_ID', defaultValue: _unset),
  );
  static const publicLinks = String.fromEnvironment('PUBLIC_LINK_BASE');
  static bool get configured =>
      url.startsWith('https://') && key.isNotEmpty ||
      (url.startsWith('http://localhost:') ||
              url.startsWith('http://127.0.0.1:') ||
              url.startsWith('http://10.0.2.2:')) &&
          key.isNotEmpty;
}
