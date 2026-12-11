import 'package:motoya/config/runtime.dart'
    show liveServerEnabled, standaloneDemo;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/firebase_options.dart';

/// True once Firebase has started. Widget tests never start it, so every
/// service keeps its simulated version there.
bool firebaseReady = false;

/// `--dart-define=EMULATORS=true`: talk to the local Firebase emulators
/// (from the Android emulator, the computer is 10.0.2.2). Never in a
/// store build.
const useEmulators = bool.fromEnvironment('EMULATORS');

/// `--dart-define=LIVE=true`: trips (requests, offers, the trip) and the
/// driver registration go through Firestore, Storage and the Cloud
/// Functions. Off, simulated drivers, passengers and support answer, so
/// the app can be shown without anyone online.
const _liveFlag = bool.fromEnvironment('LIVE');

bool get liveServer => firebaseReady && _liveFlag;

/// The Cloud Functions, in the region where they run (next to Firestore).
FirebaseFunctions get appFunctions =>
    FirebaseFunctions.instanceFor(region: 'southamerica-west1');

/// What a function refused, in the server's words (they are written for
/// people), or a plain message when the problem is the connection.
String functionsMessage(FirebaseFunctionsException e) => switch (e.code) {
  'unavailable' || 'deadline-exceeded' =>
    'No hay conexión. Revisa tu internet e inténtalo de nuevo',
  'internal' => 'Algo falló. Inténtalo de nuevo',
  // Some SDKs append the HTTP status (" [400]"): not for people.
  _ =>
    e.message?.replaceFirst(RegExp(r'\s*\[\d{3}\]$'), '') ??
        'No se pudo completar',
};

Future<void> startFirebase() async {
  if (standaloneDemo) {
    firebaseReady = false;
    liveServerEnabled = false;
    return;
  }
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (useEmulators) {
      const host = '10.0.2.2';
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
      appFunctions.useFunctionsEmulator(host, 5001);
      await FirebaseStorage.instance.useStorageEmulator(host, 9199);
      await _testLogin();
    }
    firebaseReady = true;
    liveServerEnabled = _liveFlag;
  } on Exception catch (e) {
    // Without Firebase the app still runs on the simulated services.
    debugPrint('Firebase did not start: $e');
  }
}

/// `--dart-define=TEST_LOGIN_UID=...`, emulators only: signs in as that
/// test account without SMS, with a custom token the Auth emulator accepts
/// unsigned. The account must exist in the emulator with a phone number.
const _testLoginUid = String.fromEnvironment('TEST_LOGIN_UID');

Future<void> _testLogin() async {
  if (_testLoginUid.isEmpty) return;
  final auth = FirebaseAuth.instance;
  if (auth.currentUser?.uid == _testLoginUid) return;
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final token =
      '${part({'alg': 'none', 'typ': 'JWT'})}.${part({'aud': 'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit', 'iss': 'firebase-auth-emulator@example.com', 'sub': 'firebase-auth-emulator@example.com', 'uid': _testLoginUid, 'iat': now, 'exp': now + 3600})}.';
  await auth.signInWithCustomToken(token);
}
