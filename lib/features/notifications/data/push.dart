import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config.dart';
import '../../donations/domain/gateway.dart';

Future<void> initializePush() async {
  if (kIsWeb ||
      Config.firebaseProject.isEmpty ||
      !(Platform.isAndroid || Platform.isIOS)) {
    return;
  }
  final app = Platform.isAndroid ? Config.androidApp : Config.iosApp;
  if (app.isEmpty ||
      Config.firebaseKey.isEmpty ||
      Config.firebaseSender.isEmpty) {
    return;
  }
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: Config.firebaseKey,
      appId: app,
      messagingSenderId: Config.firebaseSender,
      projectId: Config.firebaseProject,
      iosBundleId: Platform.isIOS ? 'org.foodbridge.foodbridge' : null,
    ),
  );
}

bool get pushAvailable => !kIsWeb && Firebase.apps.isNotEmpty;
Future<bool> enablePush(Gateway gateway) async {
  if (!pushAvailable) return false;
  final permission = await FirebaseMessaging.instance.requestPermission();
  if (permission.authorizationStatus == AuthorizationStatus.denied) {
    return false;
  }
  // ignore: deprecated_member_use
  final token = await FirebaseMessaging.instance.getToken();
  if (token == null) return false;
  await gateway.write('register_device', {'token': token});
  return true;
}

Future<void> detachPush(Gateway gateway) async {
  if (!pushAvailable) return;
  final settings = await FirebaseMessaging.instance.getNotificationSettings();
  if (settings.authorizationStatus == AuthorizationStatus.denied ||
      settings.authorizationStatus == AuthorizationStatus.notDetermined) {
    return;
  }
  // ignore: deprecated_member_use
  final token = await FirebaseMessaging.instance.getToken();
  if (token != null) await gateway.write('remove_device', {'token': token});
  // ignore: deprecated_member_use
  await FirebaseMessaging.instance.deleteToken();
}
