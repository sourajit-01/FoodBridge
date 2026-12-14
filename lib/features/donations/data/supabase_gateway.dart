import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/donation.dart';
import '../domain/gateway.dart';

class SupabaseGateway implements Gateway {
  SupabaseGateway(this.client) {
    _auth = client.auth.onAuthStateChange.listen((state) {
      if (state.session?.user.id != _subscribedUser) {
        _subscribe();
      }
      _updates.add(null);
    });
    _subscribe();
  }
  final SupabaseClient client;
  final _updates = StreamController<void>.broadcast();
  late final StreamSubscription<AuthState> _auth;
  RealtimeChannel? _channel;
  String? _subscribedUser;
  @override
  bool get demo => false;
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  Stream<void> get changes => _updates.stream;

  void _subscribe() {
    final old = _channel;
    if (old != null) unawaited(client.removeChannel(old));
    _subscribedUser = userId;
    if (userId == null) return;
    _channel = client
        .channel('fb-$userId-${const Uuid().v4()}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'app_events',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => _updates.add(null),
        )
        .subscribe();
  }

  @override
  Future<Json> read(String action, [Json args = const {}]) =>
      _rpc('fb_read', action, args);
  @override
  Future<Json> write(String action, [Json args = const {}]) =>
      _rpc('fb_write', action, args);
  Future<Json> _rpc(String procedure, String action, Json args) async {
    try {
      final result = await client.rpc(
        procedure,
        params: {'p_action': action, 'p_args': args},
      );
      return Map<String, dynamic>.from(result as Map);
    } on PostgrestException catch (error) {
      if (error.code == 'P0001') throw RuleViolation(error.message);
      if (error.code == '42501') {
        throw const RuleViolation('Sign in again to continue.');
      }
      rethrow;
    }
  }

  @override
  Future<String> upload(
    String bucket,
    Uint8List image,
    String extension,
  ) async {
    if (userId == null ||
        image.lengthInBytes > 5 * 1024 * 1024 ||
        !['jpg', 'png', 'jpeg', 'webp'].contains(extension)) {
      throw const RuleViolation('Choose a JPG, PNG or WebP image under 5 MB.');
    }
    final path = '$userId/${const Uuid().v4()}.$extension';
    await client.storage
        .from(bucket)
        .uploadBinary(
          path,
          image,
          fileOptions: FileOptions(
            contentType: extension == 'jpg' ? 'image/jpeg' : 'image/$extension',
          ),
        );
    return path;
  }

  @override
  Future<String> imageUrl(String bucket, String path) =>
      client.storage.from(bucket).createSignedUrl(path, 180);

  Future<void> dispose() async {
    await _auth.cancel();
    final channel = _channel;
    if (channel != null) await client.removeChannel(channel);
    await _updates.close();
  }
}
