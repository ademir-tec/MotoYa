import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/audit_screen.dart';
import '../features/cases_screen.dart';
import '../features/dashboard_screen.dart';
import '../features/drivers_screen.dart';
import '../features/finance_screen.dart';
import '../features/login_screen.dart';
import '../features/pricing_screen.dart';
import '../features/reviews_screen.dart';
import '../features/second_factor_screen.dart';
import '../features/shell.dart';
import '../features/suggestions_screen.dart';
import '../features/team_screen.dart';
import '../features/topups_screen.dart';
import '../features/users_screen.dart';
import 'session.dart';

/// Routes follow the session: signed out goes to /ingresar, and a page
/// the role does not use goes back to the dashboard. The server checks
/// the role again on every action.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.listen(secondFactorProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider).value;
      final at = state.matchedLocation;
      final atLogin = at == '/ingresar';
      if (session == null) return null; // Still loading.
      if (session is! StaffSession) return atLogin ? null : '/ingresar';
      // Section 10.1: nothing of the panel before the authenticator code.
      final verified = ref.read(secondFactorProvider).value?.verified ?? false;
      if (!verified) return at == '/verificar' ? null : '/verificar';
      if (atLogin || at == '/verificar') return '/';
      final section = sections
          .where(
            (s) => s.path != '/' && state.matchedLocation.startsWith(s.path),
          )
          .firstOrNull;
      if (section != null && !section.visible(session.role)) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/ingresar', builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: '/verificar',
        builder: (_, _) => const SecondFactorScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            Shell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const PageBody(child: DashboardScreen()),
          ),
          GoRoute(
            path: '/conductores',
            builder: (_, _) => const PageBody(child: DriversScreen()),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, s) => PageBody(
                  child: DriverDetailScreen(id: s.pathParameters['id']!),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/recargas',
            builder: (_, _) => const PageBody(child: TopUpsScreen()),
          ),
          GoRoute(
            path: '/usuarios',
            builder: (_, _) => const PageBody(child: UsersScreen()),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, s) => PageBody(
                  child: UserDetailScreen(id: s.pathParameters['id']!),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/sos',
            builder: (_, _) => const PageBody(child: CasesScreen()),
            routes: [
              GoRoute(
                path: ':kind/:id',
                builder: (_, s) => PageBody(
                  child: CaseDetailScreen(
                    kind: s.pathParameters['kind']!,
                    id: s.pathParameters['id']!,
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/resenas',
            builder: (_, _) => const PageBody(child: ReviewsScreen()),
          ),
          GoRoute(
            path: '/sugerencias',
            builder: (_, _) => const PageBody(child: SuggestionsScreen()),
          ),
          GoRoute(
            path: '/finanzas',
            builder: (_, _) => const PageBody(child: FinanceScreen()),
          ),
          GoRoute(
            path: '/tarifas',
            builder: (_, _) => const PageBody(child: PricingScreen()),
          ),
          GoRoute(
            path: '/equipo',
            builder: (_, _) => const PageBody(child: TeamScreen()),
          ),
          GoRoute(
            path: '/historial',
            builder: (_, _) => const PageBody(child: AuditScreen()),
          ),
        ],
      ),
    ],
  );
});
