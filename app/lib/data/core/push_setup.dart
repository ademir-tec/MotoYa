import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/data/core/firebase_setup.dart';

StreamSubscription<String>? _tokenRefresh;

/// With the server: this phone's Cloud Messaging token goes to the server,
/// which sends "llegó tu moto" and "¡Llegaste!" even with MotoYa closed
/// (functions/src/push.ts). Quiet on failure: the trip works without it.
Future<void> registerForPush() async {
  if (!liveServer || FirebaseAuth.instance.currentUser == null) return;
  Future<void> send(String token) => appFunctions
      .httpsCallable('registerPushToken')
      .call<Object?>({'token': token});
  try {
    final messaging = FirebaseMessaging.instance;
    final token = await messaging.getToken();
    if (token != null) await send(token);
    _tokenRefresh ??= messaging.onTokenRefresh.listen(
      (token) => send(token).catchError((Object _) {}),
    );
  } on Object catch (e) {
    debugPrint('Push notices not registered: $e');
  }
}
