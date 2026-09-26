import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/driver/registration/driver_application.dart';
import 'package:motoya/features/driver/registration/driver_registration_screen.dart';
import 'package:motoya/features/driver/registration/registration_status_screen.dart';
import 'package:motoya/shared/photo_picker.dart';

final _now = DateTime(2026, 9, 26);
final _photo = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

DriverApplication _complete() => DriverApplication(
  fullName: 'Rosa Quispe Huamán',
  dni: '45678912',
  brand: 'Honda',
  model: 'XR150L',
  color: 'Rojo',
  plate: '1234-5A',
  year: 2022,
  ownsMotorbike: true,
  licenseIsB2b: true,
  licenseExpires: DateTime(2029, 6, 30),
  soatExpires: DateTime(2027, 1, 15),
  photos: {
    for (final kind in DocKind.values)
      if (!kind.optional) kind: _photo,
  },
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('registration rules (RF-C01 to RF-C03)', () {
    test('an empty form stops at every step', () {
      const empty = DriverApplication();
      expect(
        validateStep(RegistrationStep.personal, empty, _now).keys,
        containsAll(['fullName', 'dni', 'selfie']),
      );
      expect(
        validateStep(RegistrationStep.motorbike, empty, _now).keys,
        containsAll(['brand', 'plate', 'year', 'motorbike', 'ownsMotorbike']),
      );
      expect(
        validateStep(RegistrationStep.documents, empty, _now).keys,
        containsAll(['dniFront', 'soat', 'soatExpires', 'licenseIsB2b']),
      );
      expect(
        validateStep(RegistrationStep.documents, empty, _now),
        isNot(contains('record')),
      );
      // The Yape or Plin QR is optional.
      expect(validateStep(RegistrationStep.payment, empty, _now), isEmpty);
    });

    test('a complete registration passes every step', () {
      final a = _complete().copyWith(acceptedTerms: true);
      for (final step in RegistrationStep.values) {
        expect(validateStep(step, a, _now), isEmpty, reason: step.name);
      }
    });

    test('an expired SOAT is refused (RN-21)', () {
      final a = _complete().copyWith(soatExpires: DateTime(2026, 9, 1));
      expect(
        validateStep(RegistrationStep.documents, a, _now)['soatExpires'],
        'el SOAT está vencido',
      );
    });

    test('names, DNI and plates', () {
      expect(validateFullName('Rosa'), isNotNull);
      expect(validateFullName('Rosa Quispe'), isNull);
      expect(validateFullName('Rosa 123'), isNotNull);
      expect(validateDni('4567891'), isNotNull);
      expect(validateDni('45678912'), isNull);
      expect(validatePlate('1234-5a'), isNull);
      expect(validatePlate('AB-1234'), isNull);
      expect(validatePlate('12'), isNotNull);
      expect(normalizePlate(' 1234-5a '), '1234-5A');
      expect(validateYear(1985, _now), isNotNull);
      expect(validateYear(2027, _now), isNull);
    });
  });

  testWidgets('send, fix what support observed and get approved', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        photoPickerProvider.overrideWithValue(
          (source, {front = false}) async => _photo,
        ),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/conductor/registro/formulario',
      routes: [
        GoRoute(
          path: '/conductor/registro/formulario',
          builder: (_, _) => const DriverRegistrationScreen(),
        ),
        GoRoute(
          path: '/conductor/registro/estado',
          builder: (_, _) => const RegistrationStatusScreen(),
        ),
        GoRoute(
          path: '/conductor',
          builder: (_, _) => const Scaffold(body: Text('Inicio conductor')),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );

    // Nothing filled: the first step does not move on.
    await tester.tap(find.text('Siguiente'));
    await tester.pump();
    expect(find.text('Revisa lo marcado en rojo'), findsOneWidget);
    expect(find.text('Paso 1 de 5'), findsOneWidget);

    // The selfie comes straight from the camera.
    await tester.tap(find.text('Selfie'));
    await tester.pump();
    expect(
      container.read(driverApplicationProvider).photos,
      contains(DocKind.selfie),
    );

    container
        .read(driverApplicationProvider.notifier)
        .update((_) => _complete());
    for (var step = 1; step <= 4; step++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pump();
      expect(find.text('Paso ${step + 1} de 5'), findsOneWidget);
    }
    expect(find.text('Rosa Quispe Huamán'), findsOneWidget);

    await tester.tap(find.text('Enviar a revisión'));
    await tester.pump();
    expect(find.text('Acepta los términos para enviar'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(find.text('Enviar a revisión'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Tu registro está en revisión'), findsOneWidget);

    await tester.tap(find.text('Observar SOAT'));
    await tester.pump();
    expect(find.text('Soporte te pide corregir algo'), findsOneWidget);
    expect(find.textContaining('borrosa'), findsOneWidget);
    await tester.tap(find.text('Corregir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(find.text('Foto nueva lista'), findsOneWidget);
    await tester.tap(find.text('Reenviar a revisión'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tu registro está en revisión'), findsOneWidget);

    await tester.tap(find.text('Aprobar'));
    await tester.pump();
    await tester.tap(find.text('Empezar a trabajar'));
    await tester.pumpAndSettle();
    expect(find.text('Inicio conductor'), findsOneWidget);
  });
}
