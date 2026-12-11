import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// `flutter run -d chrome --dart-define=EMULATORS=true` works against the
/// local emulators with sample data (functions/src/scripts/seed.ts), never
/// with real people's data (section 11.5).
const useEmulators = bool.fromEnvironment('EMULATORS');

/// Section 11: App Check lets only this panel talk to the server; a copy
/// or a bot is refused. The reCAPTCHA Enterprise site key is public and
/// comes with the build: `--dart-define=RECAPTCHA_KEY=...`.
const _recaptchaKey = String.fromEnvironment('RECAPTCHA_KEY');

FirebaseFirestore get db => FirebaseFirestore.instance;

/// Section 11.3: nothing personal stays in the browser. The session
/// lives only while the tab is open.
late final FirebaseAuth auth;

/// Santiago, next to Firestore, like every MotoYa function.
FirebaseFunctions get functions =>
    FirebaseFunctions.instanceFor(region: 'southamerica-west1');

Future<void> startBackend() async {
  final app = await Firebase.initializeApp(
    options: useEmulators
        ? DefaultFirebaseOptions.currentPlatform.copyWith(
            projectId: 'demo-motoya',
          )
        : DefaultFirebaseOptions.currentPlatform,
  );
  if (!useEmulators && _recaptchaKey.isNotEmpty) {
    await FirebaseAppCheck.instanceFor(app: app)
        .activate(providerWeb: ReCaptchaEnterpriseProvider(_recaptchaKey));
  }
  auth = FirebaseAuth.instanceFor(app: app);
  if (useEmulators) {
    // Connect before anything else: a saved session would first try to
    // renew itself against the real servers. Tests keep no session.
    await auth.useAuthEmulator('localhost', 9099);
    db.useFirestoreEmulator('localhost', 8080);
    functions.useFunctionsEmulator('localhost', 5001);
  }
  if (kIsWeb) {
    try {
      await auth
          .setPersistence(useEmulators ? Persistence.NONE : Persistence.SESSION)
          .timeout(const Duration(seconds: 3));
    } on Object catch (e) {
      debugPrint('Session persistence not set: $e');
    }
  }
  // Screenshots of the panel with sample data sign in by themselves:
  // `--dart-define=EMULATORS=true --dart-define=TEST_LOGIN=correo:clave`
  // with an account from functions/src/scripts/seed.ts. Emulators only.
  const testLogin = String.fromEnvironment('TEST_LOGIN');
  final colon = testLogin.indexOf(':');
  if (useEmulators && colon > 0) {
    await auth.signInWithEmailAndPassword(
      email: testLogin.substring(0, colon),
      password: testLogin.substring(colon + 1),
    );
  }
  // Firestore keeps no copy on the computer either.
  if (!useEmulators) db.settings = const Settings(persistenceEnabled: false);
}
