import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/core/storage/cache.dart';
import 'package:foodbridge/core/storage/saved_outbox.dart';
import 'package:foodbridge/features/donations/domain/donation.dart';
import 'package:foodbridge/features/donations/domain/gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Gateway implements Gateway {
  @override
  String? userId = 'another-account';

  @override
  bool get demo => false;

  @override
  Stream<void> get changes => const Stream.empty();

  bool offline = false;
  final sent = <Json>[];

  @override
  Future<Json> write(String action, [Json args = const {}]) async {
    if (offline) throw StateError('Connection unavailable');
    sent.add(args);
    return {'ok': true};
  }

  @override
  Future<Json> read(String action, [Json args = const {}]) =>
      throw UnimplementedError();
  @override
  Future<String> upload(String bucket, Uint8List image, String extension) =>
      throw UnimplementedError();
  @override
  Future<String> imageUrl(String bucket, String path) =>
      throw UnimplementedError();
}

void main() {
  test(
    'bookmark outbox retries the latest intent and isolates accounts',
    () async {
      SharedPreferences.setMockInitialValues({});
      final cache = BrowserCache(await SharedPreferences.getInstance());
      final outbox = SavedOutbox(cache);
      final gateway = _Gateway();
      await outbox.enqueue('receiver', 'donation', true);
      await outbox.enqueue('receiver', 'donation', false);
      expect(await outbox.flush(gateway), isFalse);
      gateway.userId = 'receiver';
      gateway.offline = true;
      expect(await outbox.flush(gateway), isFalse);
      gateway.offline = false;
      expect(await SavedOutbox(cache).flush(gateway), isTrue);
      expect(gateway.sent, [
        {'id': 'donation', 'saved': false},
      ]);
      expect(await outbox.flush(gateway), isFalse);
    },
  );
}
