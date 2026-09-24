import 'package:go_router/go_router.dart';

import '../features/onboarding/avatar_screen.dart';
import '../features/onboarding/choose_mode_screen.dart';
import '../features/onboarding/driver_registration_intro_screen.dart';
import '../features/onboarding/phone_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/passenger/passenger_home_screen.dart';
import '../features/ride/ride_search_screen.dart';
import '../features/ride/trip_assigned_screen.dart';

/// Development shortcut: `flutter run --dart-define=START_ROUTE=/pasajero`
/// opens the app on that screen. Without the flag the app starts at '/'.
const _startRoute = String.fromEnvironment('START_ROUTE', defaultValue: '/');

GoRouter buildRouter() => GoRouter(
  initialLocation: _startRoute,
  routes: [
    GoRoute(path: '/', builder: (_, _) => const WelcomeScreen()),
    GoRoute(path: '/modo', builder: (_, _) => const ChooseModeScreen()),
    GoRoute(path: '/celular', builder: (_, _) => const PhoneScreen()),
    GoRoute(path: '/avatar', builder: (_, _) => const AvatarScreen()),
    GoRoute(
      path: '/conductor/registro',
      builder: (_, _) => const DriverRegistrationIntroScreen(),
    ),
    GoRoute(path: '/pasajero', builder: (_, _) => const PassengerHomeScreen()),
    GoRoute(
      path: '/pasajero/buscando',
      builder: (_, _) => const RideSearchScreen(),
    ),
    GoRoute(
      path: '/pasajero/viaje',
      builder: (_, _) => const TripAssignedScreen(),
    ),
  ],
);
