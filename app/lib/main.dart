import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/runtime.dart' show appDisplayName;
import 'core/firebase_setup.dart';
import 'core/local_store.dart';
import 'core/router.dart';
import 'core/theme/app_theme.dart';
import 'core/trip_notices.dart';
import 'features/onboarding/onboarding_controller.dart';
import 'features/onboarding/session_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await startFirebase();
  // Render the map in a TextureView. The default SurfaceView mode covered the
  // Flutter widgets below the map on Android.
  MapLibreMap.useHybridComposition = true;
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Signed in before: straight to asking for a ride, no SMS again.
  final session = firebaseReady ? await restoreSession() : null;
  final prefs = await SharedPreferences.getInstance();
  final notices = await _tripNotices();
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(PrefsStore(prefs)),
      tripNoticesProvider.overrideWithValue(notices),
    ],
  );
  if (session != null) {
    container.read(onboardingProvider.notifier).restore(session);
  }
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: MotoYaApp(initialLocation: startRouteFor(session), splash: true),
    ),
  );
}

/// Notices while the app is in the background; none if they fail to start.
Future<TripNotices> _tripNotices() async {
  try {
    return await LocalTripNotices.create();
  } on Object catch (e) {
    debugPrint('Trip notices did not start: $e');
    return const NoTripNotices();
  }
}

class MotoYaApp extends StatefulWidget {
  const MotoYaApp({super.key, this.initialLocation = '/', this.splash = false});

  /// The first screen: the welcome, or home when a session was saved.
  final String initialLocation;

  /// The opening picture first; tests go straight to [initialLocation].
  final bool splash;

  @override
  State<MotoYaApp> createState() => _MotoYaAppState();
}

class _MotoYaAppState extends State<MotoYaApp> {
  late final _router = buildRouter(
    initialLocation: widget.initialLocation,
    splash: widget.splash,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: appDisplayName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      locale: const Locale('es', 'PE'),
      // Calendars, text menus and system texts in Spanish.
      supportedLocales: const [Locale('es', 'PE'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
    );
  }
}
