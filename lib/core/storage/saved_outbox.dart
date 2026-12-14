import 'dart:convert';

import '../../features/donations/domain/gateway.dart';
import 'cache.dart';

/// Only the latest explicit bookmark intent for each donation is retained.
class SavedOutbox {
  SavedOutbox(this.cache);

  final Cache cache;
  Future<void> _tail = Future.value();

  String _key(String account) => '$account:outbox:saved';

  Future<void> enqueue(String account, String donation, bool saved) =>
      _serialize(() async {
        final key = _key(account);
        final pending = await readObject(cache, key) ?? {};
        pending[donation] = saved;
        await cache.write(key, jsonEncode(pending));
      });

  Future<bool> flush(Gateway gateway) async {
    final account = gateway.userId;
    if (account == null || gateway.demo) return false;
    var changed = false;
    await _serialize(() async {
      final key = _key(account);
      final pending = await readObject(cache, key) ?? {};
      for (final entry in pending.entries.toList()) {
        if (gateway.userId != account) return;
        try {
          await gateway.write('save', {'id': entry.key, 'saved': entry.value});
        } on RuleViolation {
          // The server may have closed the listing or revoked access.
        } catch (_) {
          return;
        }
        if (gateway.userId != account) return;
        pending.remove(entry.key);
        await cache.write(key, jsonEncode(pending));
        changed = true;
      }
    });
    return changed;
  }

  Future<void> _serialize(Future<void> Function() action) {
    final work = _tail.then((_) => action());
    _tail = work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return work;
  }
}
