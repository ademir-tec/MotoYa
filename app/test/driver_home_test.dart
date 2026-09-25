import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/driver/driver_home_controller.dart';
import 'package:motoya/features/driver/driver_home_screen.dart';
import 'package:motoya/features/driver/driver_request_service.dart';
import 'package:motoya/features/driver/wallet.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';

void main() {
  late ProviderContainer container;
  DriverHomeController driver() => container.read(driverHomeProvider.notifier);
  DriverHomeState state() => container.read(driverHomeProvider);

  final launch = DriverAccount(
    balance: 0,
    launchEndsAt: DateTime.now().add(const Duration(days: 23)),
  );

  void run(void Function(FakeAsync async) body, {DriverAccount? account}) {
    fakeAsync((async) {
      container = ProviderContainer(
        overrides: [
          driverRequestServiceProvider.overrideWithValue(
            FakeDriverRequestService(speed: 100),
          ),
          walletServiceProvider.overrideWithValue(
            FakeWalletService(start: account ?? launch),
          ),
        ],
      );
      body(async);
      container.dispose();
      async.flushTimers();
    });
  }

  test('online drivers receive nearby requests (RF-C06, RF-C07)', () {
    run((async) {
      expect(state().online, isFalse);
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      final r = state().request!;
      expect(r.passengerName, 'Ana');
      expect(state().counter, r.offer + 0.5);
    });
  });

  test('counter-offers go up to +S/ 3.00 in steps of S/ 0.50 (RN-06)', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      final offer = state().request!.offer;
      driver().changeCounter(-0.5);
      expect(state().counter, offer + 0.5);
      for (var i = 0; i < 10; i++) {
        driver().changeCounter(0.5);
      }
      expect(state().counter, closeTo(offer + 3.0, 1e-9));
    });
  });

  test('accepting the price wins the ride', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      driver().accept();
      expect(state().sentPrice, state().request!.offer);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().outcome, AnswerOutcome.chosen);
    });
  });

  test('a big counter-offer loses; the next request comes later', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      for (var i = 0; i < 5; i++) {
        driver().changeCounter(0.5);
      }
      driver().sendCounter();
      // One answer per offer (RN-06).
      driver().accept();
      expect(state().sentPrice, closeTo(state().request!.offer + 3.0, 1e-9));
      async.elapse(const Duration(milliseconds: 100));
      expect(state().outcome, AnswerOutcome.choseAnother);

      driver().dismissOutcome();
      expect(state().request, isNull);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().request!.passengerName, 'Carlos');
    });
  });

  test('going offline while waiting for an answer is safe', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      driver().accept();
      driver().setOnline(false);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().online, isFalse);
      expect(state().request, isNull);
    });
  });

  test('no commission in the launch month; S/ 1 per 3 km after it', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().inLaunch, isTrue);
      expect(state().commissionFor(state().request!), 0);
    });
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().inLaunch, isFalse);
      expect(state().lowBalance, isTrue);
      expect(state().commissionFor(state().request!), 2.0); // 3.2 km
    }, account: const DriverAccount(balance: 3, launchEndsAt: null));
  });

  test('requests the balance cannot cover are not shown (RN-12)', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      // Ana's 3.2 km trip costs S/ 2.00; the balance is S/ 1.50.
      expect(state().request, isNull);
      expect(state().missedForBalance, 1);
      expect(state().needsTopUp, isTrue);
    }, account: const DriverAccount(balance: 1.5, launchEndsAt: null));
  });

  test('a confirmed top-up clears the notice', () {
    run((async) {
      final wallet = container.read(walletServiceProvider) as FakeWalletService;
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().needsTopUp, isTrue);
      wallet.requestTopUp(
        amount: 20,
        method: TopUpMethod.yape,
        operationCode: '123456',
        voucher: Uint8List(1),
      );
      async.elapse(const Duration(seconds: 1));
      expect(state().account.pendingTopUps, hasLength(1));
      async.elapse(wallet.reviewDelay);
      expect(state().account.balance, 21.5);
      expect(state().needsTopUp, isFalse);
    }, account: const DriverAccount(balance: 1.5, launchEndsAt: null));
  });

  testWidgets('the driver connects and sees the request card', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    debugReplaceMapWithPlaceholder = true;
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driverRequestServiceProvider.overrideWithValue(
            FakeDriverRequestService(speed: 100),
          ),
          walletServiceProvider.overrideWithValue(
            FakeWalletService(start: launch),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const DriverHomeScreen(),
        ),
      ),
    );
    expect(find.textContaining('Mes de lanzamiento'), findsOneWidget);
    await tester.tap(find.text('Conectarme'));
    await tester.pump();
    expect(find.text('En línea'), findsOneWidget);
    expect(find.text('Esperando solicitudes'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Nueva solicitud'), findsOneWidget);
    expect(find.text('Aceptar S/ 7.70'), findsOneWidget);
    // The commission shows crossed out, and what the driver keeps.
    expect(find.textContaining('S/ 0.00 (lanzamiento)'), findsOneWidget);
    expect(find.text('S/ 7.70'), findsWidgets);

    await tester.tap(find.text('Aceptar S/ 7.70'));
    await tester.pump();
    expect(find.textContaining('Esperando que Ana elija'), findsOneWidget);

    // Leaving the screen stops the simulated service.
    await tester.pumpWidget(const SizedBox());
  });
}
