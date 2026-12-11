import 'package:go_router/go_router.dart';

import '../features/account/account_service.dart';
import '../features/account/emergency_contacts_screen.dart';
import '../features/account/feedback_screen.dart';
import '../features/account/passenger_profile_screen.dart';
import '../features/account/trip_history_screen.dart';
import '../features/driver/driver_change_screen.dart';
import '../features/driver/driver_home_screen.dart';
import '../features/driver/driver_profile_screen.dart';
import '../features/driver/driver_trip_screen.dart';
import '../features/driver/registration/driver_registration_screen.dart';
import '../features/driver/registration/registration_status_screen.dart';
import '../features/driver/top_up_screen.dart';
import '../features/driver/wallet_screen.dart';
import '../features/legal/legal_screen.dart';
import '../features/onboarding/avatar_screen.dart';
import '../features/onboarding/choose_mode_screen.dart';
import '../features/onboarding/driver_registration_intro_screen.dart';
import '../features/onboarding/phone_screen.dart';
import '../features/onboarding/splash_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/passenger/passenger_home_screen.dart';
import '../features/places/saved_places_screen.dart';
import '../features/ride/ride_search_screen.dart';
import '../features/trip/trip_screen.dart';

/// Development shortcut: `flutter run --dart-define=START_ROUTE=/pasajero`
/// opens the app on that screen, whatever the saved session says.
const _startRoute = String.fromEnvironment('START_ROUTE');

/// [initialLocation] comes from the saved session (startRouteFor). With
/// [splash], the opening picture shows first while the location is found.
GoRouter buildRouter({String initialLocation = '/', bool splash = false}) =>
    GoRouter(
      initialLocation: _startRoute.isNotEmpty
          ? _startRoute
          : splash
          ? Uri(
              path: '/inicio',
              queryParameters: {'a': initialLocation},
            ).toString()
          : initialLocation,
      routes: _routes,
    );

final _routes = <RouteBase>[
  GoRoute(
    path: '/inicio',
    builder: (_, state) =>
        SplashScreen(target: state.uri.queryParameters['a'] ?? '/'),
  ),
  GoRoute(path: '/', builder: (_, _) => const WelcomeScreen()),
  GoRoute(path: '/modo', builder: (_, _) => const ChooseModeScreen()),
  GoRoute(path: '/celular', builder: (_, _) => const PhoneScreen()),
  GoRoute(path: '/avatar', builder: (_, _) => const AvatarScreen()),
  GoRoute(path: '/conductor', builder: (_, _) => const DriverHomeScreen()),
  GoRoute(
    path: '/conductor/perfil',
    builder: (_, _) => const DriverProfileScreen(),
  ),
  GoRoute(
    path: '/conductor/cambios',
    builder: (_, _) => const DriverChangeScreen(),
  ),
  GoRoute(
    path: '/conductor/viaje',
    builder: (_, _) => const DriverTripScreen(),
  ),
  GoRoute(path: '/conductor/saldo', builder: (_, _) => const WalletScreen()),
  GoRoute(path: '/conductor/recarga', builder: (_, _) => const TopUpScreen()),
  GoRoute(
    path: '/conductor/registro',
    builder: (_, _) => const DriverRegistrationIntroScreen(),
  ),
  GoRoute(
    path: '/conductor/registro/formulario',
    builder: (_, _) => const DriverRegistrationScreen(),
  ),
  GoRoute(
    path: '/conductor/registro/estado',
    builder: (_, _) => const RegistrationStatusScreen(),
  ),
  GoRoute(path: '/pasajero', builder: (_, _) => const PassengerHomeScreen()),
  GoRoute(
    path: '/pasajero/buscando',
    builder: (_, _) => const RideSearchScreen(),
  ),
  GoRoute(path: '/pasajero/viaje', builder: (_, _) => const TripScreen()),
  GoRoute(
    path: '/pasajero/viajes',
    builder: (_, _) => const TripHistoryScreen(),
  ),
  GoRoute(
    path: '/pasajero/contactos',
    builder: (_, _) => const EmergencyContactsScreen(),
  ),
  GoRoute(
    path: '/pasajero/lugares',
    builder: (_, _) => const SavedPlacesScreen(),
  ),
  GoRoute(
    path: '/perfil/editar',
    builder: (_, _) => const AvatarScreen(editing: true),
  ),
  GoRoute(path: '/sugerencias', builder: (_, _) => const FeedbackScreen()),
  GoRoute(
    path: '/legal/:doc',
    builder: (_, state) => LegalScreen(
      doc: LegalDoc.fromSlug(state.pathParameters['doc']!) ?? LegalDoc.terms,
    ),
  ),
  GoRoute(
    path: '/soporte',
    builder: (_, _) => const FeedbackScreen(kind: FeedbackKind.problem),
  ),
  GoRoute(
    path: '/pasajero/perfil',
    builder: (_, _) => const PassengerProfileScreen(),
  ),
];
