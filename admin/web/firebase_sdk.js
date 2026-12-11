// Loads the Firebase JS SDK before Flutter starts, from a file on our own
// domain. Otherwise firebase_core_web injects inline scripts, which the
// Content-Security-Policy in firebase.json blocks on purpose.
//
// The version must match supportedFirebaseJsSdkVersion in firebase_core_web;
// test/firebase_sdk_test.dart fails when an upgrade changes it.
(async () => {
  const version = '12.19.0';
  const base = `https://www.gstatic.com/firebasejs/${version}/`;
  try {
    // Every bundle imports firebase-app.js: load it first (flutterfire#18436).
    window.firebase_core = await import(`${base}firebase-app.js`);
    const [auth, firestore, functions, appCheck] = await Promise.all([
      import(`${base}firebase-auth.js`),
      import(`${base}firebase-firestore-pipelines.js`),
      import(`${base}firebase-functions.js`),
      import(`${base}firebase-app-check.js`),
    ]);
    window.firebase_auth = auth;
    window.firebase_firestore = firestore;
    window.firebase_functions = functions;
    window.firebase_app_check = appCheck;
  } catch (error) {
    console.error('Firebase SDK', error);
  } finally {
    const bootstrap = document.createElement('script');
    bootstrap.src = 'flutter_bootstrap.js';
    bootstrap.async = true;
    document.body.appendChild(bootstrap);
  }
})();
