import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'cache.dart';

Future<Cache> openCache() async {
  final directory = await getApplicationSupportDirectory();
  return DriftCache(
    NativeDatabase.createInBackground(
      File(path.join(directory.path, 'foodbridge.sqlite')),
    ),
  );
}

class DriftCache extends GeneratedDatabase implements Cache {
  DriftCache(super.executor);
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) => customStatement(
      'CREATE TABLE local_cache (key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    ),
  );

  @override
  Future<String?> read(String key) async {
    final row = await customSelect(
      'SELECT payload FROM local_cache WHERE key = ?',
      variables: [Variable(key)],
    ).getSingleOrNull();
    return row?.read<String>('payload');
  }

  @override
  Future<void> write(String key, String value) => customStatement(
    'INSERT INTO local_cache VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET payload = excluded.payload',
    [key, value],
  );

  @override
  Future<void> clearPrefix(String prefix) => customStatement(
    'DELETE FROM local_cache WHERE substr(key, 1, ?) = ?',
    [prefix.length, prefix],
  );
}
