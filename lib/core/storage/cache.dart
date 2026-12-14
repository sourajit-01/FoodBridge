import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cache_native.dart'
    if (dart.library.js_interop) 'cache_web.dart'
    as platform;

abstract interface class Cache {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> clearPrefix(String prefix);
}

Future<Cache> openCache() => platform.openCache();

class BrowserCache implements Cache {
  BrowserCache(this.prefs);
  final SharedPreferences prefs;
  @override
  Future<String?> read(String key) async => prefs.getString('fb.cache.$key');
  @override
  Future<void> write(String key, String value) async {
    await prefs.setString('fb.cache.$key', value);
  }

  @override
  Future<void> clearPrefix(String prefix) async {
    for (final key in prefs.getKeys().where(
      (key) => key.startsWith('fb.cache.$prefix'),
    )) {
      await prefs.remove(key);
    }
  }
}

Future<Map<String, dynamic>?> readObject(Cache cache, String key) async {
  final value = await cache.read(key);
  return value == null
      ? null
      : Map<String, dynamic>.from(jsonDecode(value) as Map);
}
