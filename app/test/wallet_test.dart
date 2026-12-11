import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/driver/top_up_screen.dart';
import 'package:motoya/features/driver/wallet.dart';
import 'package:motoya/features/driver/yape_mercado_pago.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('FakeWalletService (RF-C10, RN-15, RN-17)', () {
    Future<void> topUp(
      FakeWalletService w, {
      double amount = 20,
      String code = '123456',
    }) => w.requestTopUp(
      amount: amount,
      method: TopUpMethod.yape,
      operationCode: code,
      voucher: Uint8List(1),
    );

    test('a top-up waits for support, then adds to the balance', () {
      fakeAsync((async) {
        final w = FakeWalletService(
          start: const DriverAccount(balance: 2, launchEndsAt: null),
          reviewDelay: const Duration(minutes: 5),
        );
        topUp(w);
        async.flushTimers(flushPeriodicTimers: false);
        expect(w.current.balance, 22);
        expect(w.current.movements.first.status, MovementStatus.done);
        w.dispose();
      });
    });

    test('pending before support confirms', () {
      fakeAsync((async) {
        final w = FakeWalletService(
          start: const DriverAccount(balance: 2, launchEndsAt: null),
        );
        topUp(w);
        async.elapse(const Duration(seconds: 1));
        expect(w.current.balance, 2);
        expect(w.current.pendingTopUps.single.amount, 20);
        w.dispose();
      });
    });

    test('below S/ 10.00 or a repeated operation number is refused', () async {
      final w = FakeWalletService(
        start: const DriverAccount(balance: 0, launchEndsAt: null),
        reviewDelay: const Duration(hours: 1),
      );
      await expectLater(topUp(w, amount: 5), throwsA(isA<TopUpError>()));
      await topUp(w, code: '555555');
      await expectLater(topUp(w, code: '555555'), throwsA(isA<TopUpError>()));
      w.dispose();
    });

    test('operation numbers have 6 to 8 digits', () {
      expect(isValidOperationCode('123456'), isTrue);
      expect(isValidOperationCode('12345678'), isTrue);
      expect(isValidOperationCode('12345'), isFalse);
      expect(isValidOperationCode('12a456'), isFalse);
    });
  });

  Future<GoRouter> open(
    WidgetTester tester,
    FakeWalletService wallet, {
    required bool mercadoPago,
  }) async {
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/recarga'),
              child: const Text('Abrir'),
            ),
          ),
        ),
        GoRoute(path: '/recarga', builder: (_, _) => const TopUpScreen()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          walletServiceProvider.overrideWithValue(wallet),
          yapeByMercadoPagoProvider.overrideWithValue(mercadoPago),
          voucherPickerProvider.overrideWithValue(
            () async => Uint8List.fromList(_png),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('Yape by Mercado Pago: paid inside the app, credited at once, '
      "and MotoYa's own number never shows", (tester) async {
    final wallet = FakeWalletService(
      start: const DriverAccount(balance: 21.5, launchEndsAt: null),
    );
    await open(tester, wallet, mercadoPago: true);
    expect(find.text('965 479 649'), findsNothing);
    expect(find.text('Paga con Yape'), findsOneWidget);

    Future<void> reach(Finder f) => tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final phone = find.widgetWithText(TextField, '987654321');
    await reach(phone);
    await tester.enterText(phone, '987654321');
    final code = find.widgetWithText(TextField, '6 dígitos');
    await reach(code);
    // An expired code: refused, and the field clears for a new one.
    await tester.enterText(code, '000000');
    final pay = find.text('Pagar S/ 20.00 con Yape');
    await reach(pay);
    await tester.pump();
    await tester.tap(pay);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.textContaining('ya venció'), findsOneWidget);
    expect(wallet.current.balance, 21.5);

    await reach(code);
    await tester.enterText(code, '123456');
    await tester.pump();
    await reach(pay);
    await tester.tap(pay);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(wallet.current.balance, 41.5);
    expect(find.text('Abrir'), findsOneWidget);
    expect(
      find.text('Recarga de S/ 20.00 aprobada. Tu saldo ya subió.'),
      findsOneWidget,
    );
    wallet.dispose();
  });

  test('the Yape number and approval code', () {
    expect(isValidYapePhone('987654321'), isTrue);
    expect(isValidYapePhone('987 654 321'), isTrue);
    expect(isValidYapePhone('87654321'), isFalse);
    // Mercado Pago's test phones.
    expect(isValidYapePhone('111111111'), isTrue);
    expect(isValidYapeCode('123456'), isTrue);
    expect(isValidYapeCode('12345'), isFalse);
    expect(newRequestId(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4')));
  });

  testWidgets('the driver sends a top-up with the voucher', (tester) async {
    // Without Mercado Pago set up: pay to MotoYa's number, support checks.
    final wallet = FakeWalletService(
      start: const DriverAccount(balance: 21.5, launchEndsAt: null),
      reviewDelay: const Duration(hours: 1),
    );
    await open(tester, wallet, mercadoPago: false);

    expect(find.text('S/ 21.50'), findsOneWidget);
    expect(find.text('965 479 649'), findsOneWidget);
    expect(find.textContaining('S/ 20.00 al número'), findsOneWidget);

    await tester.tap(find.text('S/ 50'));
    await tester.pump();
    Future<void> reach(Finder f, {bool up = false}) =>
        tester.scrollUntilVisible(
          f,
          up ? -200 : 200,
          scrollable: find.byType(Scrollable).first,
        );
    final code = find.widgetWithText(TextField, 'Ej. 84920135');
    await reach(code);
    await tester.enterText(code, '84920135');
    await tester.pump();
    final send = find.text('Enviar recarga (S/ 50.00)');
    await reach(send);
    // Without the voucher the button stays off.
    await tester.tap(send);
    await tester.pump();
    expect(wallet.current.pendingTopUps, isEmpty);

    final voucher = find.text('Subir captura del pago');
    await reach(voucher, up: true);
    await tester.tap(voucher);
    await tester.pump();
    expect(find.text('Captura lista'), findsOneWidget);

    await reach(send);
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(wallet.current.pendingTopUps.single.amount, 50);
    expect(find.text('Abrir'), findsOneWidget);
    expect(find.textContaining('Recarga enviada'), findsOneWidget);
    // Support's review would come much later.
    wallet.dispose();
  });
}

/// A 1×1 transparent PNG.
const _png = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
