import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/onboarding/avatar_screen.dart';
import 'package:motoya/features/onboarding/onboarding_controller.dart';
import 'package:motoya/features/onboarding/username_service.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('validateUsername (RN-75)', () {
    test('accepts letters, numbers, "_" and "."', () {
      expect(validateUsername('Mateo_Ayacucho'), isNull);
      expect(validateUsername('ana.q92'), isNull);
    });
    test('must be written together', () {
      expect(validateUsername('juan perez'), contains('todo junto'));
    });
    test('starts with a letter', () {
      expect(validateUsername('_juan'), isNotNull);
      expect(validateUsername('9juan'), isNotNull);
    });
    test('no accents, symbols or phone numbers', () {
      expect(validateUsername('josé'), isNotNull);
      expect(validateUsername('ana@hga'), isNotNull);
      expect(validateUsername('ana965479649'), isNotNull);
    });
    test('3 to 20 characters', () {
      expect(validateUsername('jo'), isNotNull);
      expect(validateUsername('a' * 21), isNotNull);
    });
  });

  group('FakeUsernameService', () {
    test('an alias is unique whatever its capital letters', () async {
      final service = FakeUsernameService(delay: Duration.zero);
      expect(await service.isAvailable('Mateo_Ayacucho'), isFalse);
      expect(await service.isAvailable('mateo_hga'), isTrue);
      expect(await service.claim('Mateo_Hga'), isTrue);
      expect(await service.isAvailable('MATEO_HGA'), isFalse);
    });

    test('changing the alias frees the old one', () async {
      final service = FakeUsernameService(delay: Duration.zero);
      await service.claim('rosa_q');
      expect(await service.claim('rosa_q', previous: 'rosa_q'), isTrue);
      expect(await service.claim('rosa_quispe', previous: 'rosa_q'), isTrue);
      expect(await service.isAvailable('rosa_q'), isTrue);
    });

    test('suggestions are free and valid', () async {
      final service = FakeUsernameService(delay: Duration.zero);
      final free = await suggestUsernames(service, 'mateo');
      expect(free, isNotEmpty);
      for (final s in free) {
        expect(validateUsername(s), isNull);
        expect(await service.isAvailable(s), isTrue);
      }
    });
  });

  testWidgets('a taken alias must change before saving', (tester) async {
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/avatar',
      routes: [
        GoRoute(path: '/avatar', builder: (_, _) => const AvatarScreen()),
        GoRoute(
          path: '/pasajero',
          builder: (_, _) => const Scaffold(body: Text('Inicio pasajero')),
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        usernameServiceProvider.overrideWithValue(
          FakeUsernameService(delay: const Duration(milliseconds: 10)),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Tu nombre'),
      'Mateo Quispe',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Alias'), 'Mateo');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Ese alias ya existe. Elige otro'), findsOneWidget);
    // Free aliases close to the one taken.
    expect(find.textContaining('@Mateo'), findsWidgets);

    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Inicio pasajero'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Alias'),
      'Mateo_Hga',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Disponible. Los conductores no lo ven'), findsOneWidget);

    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Inicio pasajero'), findsOneWidget);
    final profile = container.read(onboardingProvider);
    expect(profile.name, 'Mateo Quispe');
    expect(profile.username, 'Mateo_Hga');
  });

  testWidgets('when the server refuses, the reason shows and nothing moves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/avatar',
      routes: [
        GoRoute(path: '/avatar', builder: (_, _) => const AvatarScreen()),
        GoRoute(
          path: '/pasajero',
          builder: (_, _) => const Scaffold(body: Text('Inicio pasajero')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [usernameServiceProvider.overrideWithValue(_Refusing())],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );

    await tester.enterText(find.widgetWithText(TextField, 'Tu nombre'), 'Rosa');
    await tester.enterText(find.widgetWithText(TextField, 'Alias'), 'rosa_q');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Ese nombre no está permitido'), findsOneWidget);
    expect(find.text('Inicio pasajero'), findsNothing);
  });
}

/// Answers like the saveProfile function when the name breaks RN-75.
class _Refusing implements UsernameService {
  @override
  Future<bool> isAvailable(String username) async => true;

  @override
  Future<bool> claim(
    String username, {
    String? previous,
    String? name,
    String? avatarId,
  }) => Future.error(const ProfileSaveFailure('Ese nombre no está permitido'));
}
