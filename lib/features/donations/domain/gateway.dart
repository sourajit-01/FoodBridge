import 'dart:typed_data';

import 'donation.dart';

abstract interface class Gateway {
  String? get userId;
  Stream<void> get changes;
  bool get demo;
  Future<Json> read(String action, [Json args = const {}]);
  Future<Json> write(String action, [Json args = const {}]);
  Future<String> upload(String bucket, Uint8List image, String extension);
  Future<String> imageUrl(String bucket, String path);
}

class RuleViolation implements Exception {
  const RuleViolation(this.message);
  final String message;
  @override
  String toString() => message;
}
