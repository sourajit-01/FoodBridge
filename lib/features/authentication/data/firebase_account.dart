import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config.dart';

bool get firebaseAccountsAvailable =>
    Config.firebaseLogin && !kIsWeb && Firebase.apps.isNotEmpty;

Future<void> endFirebaseSession() async {
  if (firebaseAccountsAvailable) await FirebaseAuth.instance.signOut();
}

Future<bool> connectFirebaseAccount(String email, String password) async {
  final auth = FirebaseAuth.instance;
  final result = await auth.signInWithEmailAndPassword(
    email: email,
    password: password,
  );
  try {
    if (result.user == null || !result.user!.emailVerified) return false;
    final token = await result.user!.getIdToken(true);
    if (token == null || token.isEmpty) {
      throw const FirebaseSessionUnavailable();
    }
    final client = Supabase.instance.client;
    final response = await client.functions.invoke(
      'firebase-session',
      headers: {
        'Authorization': 'Bearer ${Config.publicBridgeJwt}',
        'x-foodbridge-firebase-token': token,
      },
    );
    final body = response.data;
    final proof = body is Map ? body['token_hash'] : null;
    if (proof is! String || proof.isEmpty) {
      throw const FirebaseSessionUnavailable();
    }
    await client.auth.verifyOTP(type: OtpType.magiclink, tokenHash: proof);
    return true;
  } finally {
    // The FoodBridge session uses Supabase; no independent Firebase session
    // is needed after exchanging the proof, or after an unsuccessful attempt.
    await auth.signOut();
  }
}

class FirebaseSessionUnavailable implements Exception {
  const FirebaseSessionUnavailable();
}
