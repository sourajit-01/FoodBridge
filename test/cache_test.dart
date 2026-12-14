import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/core/storage/cache_native.dart';

void main() {
  test(
    'Drift applies idempotent writes and clears only the active account prefix',
    () async {
      final cache = DriftCache(NativeDatabase.memory());
      addTearDown(cache.close);
      await cache.write('one:draft', 'local change');
      await cache.write('two:draft', 'other change');
      await cache.write('one:draft', 'latest change');
      expect(await cache.read('one:draft'), 'latest change');
      await cache.clearPrefix('one:');
      expect(await cache.read('one:draft'), isNull);
      expect(await cache.read('two:draft'), 'other change');
    },
  );
}
