import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/storage/cache.dart';
import '../core/storage/saved_outbox.dart';
import '../features/donations/data/demo_gateway.dart';
import '../features/donations/domain/donation.dart';
import '../features/donations/domain/gateway.dart';

final cacheProvider = Provider<Cache>((_) => throw UnimplementedError());
final savedOutboxProvider = Provider<SavedOutbox>(
  (ref) => SavedOutbox(ref.watch(cacheProvider)),
);
final demoProvider = Provider<DemoGateway>((_) => throw UnimplementedError());
final cloudProvider = Provider<Gateway?>((_) => null);
final prefsProvider = Provider<SharedPreferences>(
  (_) => throw UnimplementedError(),
);
final modeProvider = NotifierProvider<DemoMode, bool>(DemoMode.new);

class DemoMode extends Notifier<bool> {
  @override
  bool build() => false;
  void useDemo(Role role) {
    ref.read(demoProvider).select(role);
    state = true;
  }

  void leave() {
    state = false;
    ref.read(demoProvider).select(null);
  }
}

final gatewayProvider = Provider<Gateway?>(
  (ref) => ref.watch(modeProvider)
      ? ref.watch(demoProvider)
      : ref.watch(cloudProvider),
);
final incomingProvider = StreamProvider.autoDispose<int>((ref) async* {
  final gateway = ref.watch(gatewayProvider);
  if (gateway == null) return;
  var version = 0;
  yield version;
  yield* gateway.changes.map((_) => ++version);
});
final onlineProvider = StreamProvider.autoDispose<bool>((ref) async* {
  final source = Connectivity();
  bool online(List<ConnectivityResult> values) =>
      values.any((v) => v != ConnectivityResult.none);
  yield online(await source.checkConnectivity());
  yield* source.onConnectivityChanged.map(online);
});

final meProvider = FutureProvider.autoDispose<Member?>((ref) async {
  final g = ref.watch(gatewayProvider);
  ref.watch(incomingProvider);
  if (g?.userId == null) return null;
  final gateway = g!;
  if (gateway.demo) return Member(await gateway.read('me'));
  final cache = ref.watch(cacheProvider);
  final key = '${gateway.userId}:offline-profile';
  try {
    final member = Member(
      await gateway.read('me').timeout(const Duration(seconds: 12)),
    );
    await cache.write(
      key,
      jsonEncode({
        'id': member.id,
        'name': member.name,
        'area': member.area,
        'role': member.role?.name,
      }),
    );
    return member;
  } on RuleViolation {
    await cache.clearPrefix(key);
    rethrow;
  } catch (_) {
    final saved = await readObject(cache, key);
    if (saved == null) rethrow;
    return Member(saved);
  }
});
typedef Query = ({String action, String args});
Query query(String action, [Json args = const {}]) =>
    (action: action, args: jsonEncode(args));

final queryProvider = FutureProvider.autoDispose.family<Json, Query>((
  ref,
  request,
) async {
  final g = ref.watch(gatewayProvider);
  final cache = ref.watch(cacheProvider);
  ref.watch(incomingProvider);
  if (g?.userId == null) return {};
  final args = jsonDecode(request.args) as Json;
  final key = '${g!.userId}:read:${request.action}:${request.args}';
  final cacheable =
      !g.demo &&
      [
        'detail',
        'discover',
        'mine',
        'saved',
        'impact',
        'partners',
      ].contains(request.action);
  try {
    final data = await g
        .read(request.action, args)
        .timeout(const Duration(seconds: 12));
    if (cacheable) {
      final rows = (data['items'] as List?)?.cast<Json>();
      final sanitized = rows == null
          ? request.action == 'detail'
                ? (Map<String, dynamic>.of(data)..removeWhere(
                    (key, _) => const {
                      'lat',
                      'lng',
                      'address',
                      'contact',
                      'instructions',
                      'conversations',
                      'dropoff',
                      'tracking',
                      'request',
                      'sharing',
                    }.contains(key),
                  ))
                : data
          : {
              ...data,
              'items': rows
                  .map(
                    (r) => {
                      ...r,
                      'address': null,
                      'contact': null,
                      'instructions': null,
                      'lat': null,
                      'lng': null,
                    },
                  )
                  .toList(),
            };
      await cache.write(key, jsonEncode(sanitized));
    }
    return data;
  } catch (e) {
    if (!cacheable || e is RuleViolation) rethrow;
    final saved = await readObject(cache, key);
    if (saved == null) rethrow;
    final rows = (saved['items'] as List?)?.cast<Json>();
    return {
      ...saved,
      'offline': true,
      if (request.action == 'discover' && rows != null)
        'items': rows
            .where((r) => Donation(r).deadline.isAfter(DateTime.now()))
            .toList(),
    };
  }
});

final themeProvider = NotifierProvider<AppTheme, ThemeMode>(AppTheme.new);

class AppTheme extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.values.byName(
    ref.read(prefsProvider).getString('theme') ?? 'system',
  );
  void change(ThemeMode mode) {
    state = mode;
    unawaited(ref.read(prefsProvider).setString('theme', mode.name));
  }
}

final localeProvider = NotifierProvider<AppLocale, Locale>(AppLocale.new);

class AppLocale extends Notifier<Locale> {
  @override
  Locale build() => Locale(ref.read(prefsProvider).getString('locale') ?? 'en');
  void change(String code) {
    state = Locale(code);
    unawaited(ref.read(prefsProvider).setString('locale', code));
  }
}

List<Json> rows(Json? data) =>
    (data?['items'] as List?)?.cast<Json>() ?? const [];
