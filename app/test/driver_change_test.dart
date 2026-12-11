import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/driver/driver_change_screen.dart';
import 'package:motoya/features/driver/driver_profile.dart';
import 'package:motoya/features/driver/driver_profile_screen.dart';
import 'package:motoya/features/driver/firebase_my_driver.dart';
import 'package:motoya/features/driver/my_driver.dart';
import 'package:motoya/features/driver/registration/document_fields.dart';
import 'package:motoya/features/driver/registration/driver_application.dart';
import 'package:motoya/features/ride/driver_summary.dart';
import 'package:motoya/shared/photo_picker.dart';

void main() {
  final now = DateTime(2026, 9, 30);
  final me = demoDriver();
  // A real 1×1 PNG: the screen shows the photo it took.
  final photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  group('what each change needs (RF-C25)', () {
    test('a new motorbike: its data, the owner, its SOAT and 3 photos', () {
      var d = const DriverChangeDraft(kind: DriverChangeKind.motorbike);
      expect(validateChange(d, me, now).keys, {
        'brand',
        'model',
        'color',
        'plate',
        'year',
        'ownsMotorbike',
        'soatExpires',
        DocKind.motorbike.name,
        DocKind.tiv.name,
        DocKind.soat.name,
      });
      d = d.copyWith(
        brand: 'Yamaha',
        model: 'FZ 2.0',
        color: 'Azul',
        plate: '7788-9B',
        year: 2024,
        ownsMotorbike: true,
        soatExpires: DateTime(2027, 8, 1),
        photos: {
          DocKind.motorbike: photo,
          DocKind.tiv: photo,
          DocKind.soat: photo,
        },
      );
      expect(validateChange(d, me, now), isEmpty);
      expect(validateChange(d.copyWith(soatExpires: DateTime(2026)), me, now), {
        'soatExpires': 'el SOAT está vencido',
      });
    });

    test('a renewed licence must be B-IIb and still valid', () {
      final d = DriverChangeDraft(
        kind: DriverChangeKind.license,
        licenseExpires: DateTime(2031, 5, 1),
        photos: {DocKind.license: photo},
      );
      expect(validateChange(d, me, now).keys, {'licenseIsB2b'});
      expect(validateChange(d.copyWith(licenseIsB2b: true), me, now), isEmpty);
    });

    test('the helmet needs no photo, only a different answer', () {
      // The demo driver already carries one.
      const d = DriverChangeDraft(kind: DriverChangeKind.helmet, helmet: true);
      expect(validateChange(d, me, now), {'helmet': 'Tus datos ya dicen eso'});
      expect(validateChange(d.copyWith(helmet: false), me, now), isEmpty);
    });
  });

  test('support decides; the approved data stays in use until then', () async {
    final service = FakeMyDriverService();
    addTearDown(service.dispose);
    final soat = DriverChangeDraft(
      kind: DriverChangeKind.soat,
      soatExpires: DateTime(2027, 12, 31),
      photos: {DocKind.soat: photo},
    );
    await service.requestChange(soat);
    expect(service.current!.change!.status, ChangeStatus.inReview);
    expect(service.current!.documents.soatExpires, DateTime(2027, 1, 15));
    // One change at a time.
    await expectLater(
      service.requestChange(soat),
      throwsA(isA<RegistrationFailure>()),
    );
    service.debugApprove();
    expect(service.current!.documents.soatExpires, DateTime(2027, 12, 31));
    expect(service.current!.change!.status, ChangeStatus.approved);

    // A new motorbike brings its plate, model and colour.
    await service.requestChange(
      DriverChangeDraft(
        kind: DriverChangeKind.motorbike,
        brand: 'Yamaha',
        model: 'FZ 2.0',
        color: 'Azul',
        plate: '7788-9b',
        year: 2024,
        ownsMotorbike: true,
        soatExpires: DateTime(2027, 8, 1),
      ),
    );
    service.debugReject();
    expect(service.current!.change!.status, ChangeStatus.rejected);
    expect(service.current!.change!.note, isNotEmpty);
    expect(service.current!.summary.plate, '5520-4C');
  });

  test('an expired SOAT or licence stops the trips (RN-21)', () {
    expect(expiredDocument(me, now), isNull);
    MyDriver withDocs({DateTime? soat, DateTime? license}) => MyDriver(
      summary: me.summary,
      documents: DriverDocuments(
        soatExpires: soat ?? me.documents.soatExpires,
        licenseClass: 'B-IIb',
        licenseExpires: license ?? me.documents.licenseExpires,
        hasRecord: false,
        passengerHelmet: true,
        year: 2022,
      ),
      stats: me.stats,
    );
    expect(
      expiredDocument(withDocs(soat: DateTime(2026, 9, 1)), now),
      'Tu SOAT venció el 01/09/2026',
    );
    expect(
      expiredDocument(withDocs(license: DateTime(2026, 9, 29)), now),
      'Tu licencia venció el 29/09/2026',
    );
  });

  test('the driver as drivers/{uid} holds them', () {
    final me = myDriverFrom('luis', {
      'name': 'Luis Gómez',
      'plate': '5520-4C',
      'brand': 'Honda',
      'model': 'CB190R',
      'color': 'Rojo',
      'year': 2022,
      'helmet': false,
      'rating': 4.7,
      'trips': 18,
      'rank': 'Bronce',
      // As the server keeps them: the end of that day in Lima.
      'soatExpires': Timestamp.fromDate(DateTime.utc(2027, 1, 16, 4, 59, 59)),
      'licenseExpires': Timestamp.fromDate(DateTime.utc(2029, 7, 1, 4, 59, 59)),
      'docs': {'background': 'drivers/luis/background.jpg'},
      'pendingChange': {
        'kind': 'soat',
        'status': 'rejected',
        'submittedAt': Timestamp.fromDate(DateTime(2026, 9, 29)),
        'reviewNote': 'La foto está borrosa',
      },
    })!;
    expect(me.summary.id, 'luis');
    expect(me.summary.motorbike, 'Honda CB190R');
    expect(me.summary.rank, DriverRank.bronze);
    expect(me.documents.soatExpires, DateTime(2027, 1, 15));
    // The server keeps the end of that day in Lima: still the 15th on a
    // phone in any time zone.
    expect(
      limaDay(Timestamp.fromDate(DateTime.utc(2027, 1, 16, 4, 59, 59))),
      DateTime(2027, 1, 15),
    );
    expect(me.documents.passengerHelmet, isFalse);
    expect(me.documents.hasRecord, isTrue);
    expect(me.stats.trips, 18);
    expect(me.change!.kind, DriverChangeKind.soat);
    expect(me.change!.status, ChangeStatus.rejected);
    expect(me.change!.note, 'La foto está borrosa');
    expect(myDriverFrom('nadie', null), isNull);
  });

  testWidgets('the driver renews the SOAT from the profile', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/conductor/perfil',
      routes: [
        GoRoute(
          path: '/conductor/perfil',
          builder: (_, _) => const DriverProfileScreen(),
        ),
        GoRoute(
          path: '/conductor/cambios',
          builder: (_, _) => const DriverChangeScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          photoPickerProvider.overrideWithValue(
            (source, {front = false}) async => photo,
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Modificar y enviar a revisión'),
      300,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modificar y enviar a revisión'));
    await tester.pumpAndSettle();
    expect(router.state.matchedLocation, '/conductor/cambios');
    expect(find.text('¿Qué cambió?'), findsOneWidget);

    await tester.tap(find.text('Renové mi SOAT'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ahora: SOAT vence'), findsOneWidget);
    // Nothing yet: the photo and the date are missing.
    await tester.tap(find.text('Enviar a revisión'));
    await tester.pump();
    expect(find.text('Falta esta foto'), findsOneWidget);

    await tester.tap(find.text('SOAT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ExpiryField));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpiryField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar a revisión'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // Back on the profile: in review, with the approved data meanwhile.
    expect(
      find.textContaining('Sigues trabajando con tus datos aprobados'),
      findsWidgets,
    );
    await tester.scrollUntilVisible(
      find.textContaining('"Renové mi SOAT" está en revisión'),
      300,
    );
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Modificar y enviar a revisión'),
    );
    expect(button.onPressed, isNull);

    // Demo: support approves.
    await tester.tap(find.text('Prueba: aprobar'));
    await tester.pump();
    expect(
      find.textContaining('Soporte aprobó "Renové mi SOAT"'),
      findsOneWidget,
    );
  });
}
