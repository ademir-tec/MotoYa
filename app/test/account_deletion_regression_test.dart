import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/account_service.dart';
import 'package:motoya/composition/features/onboarding/phone_auth_service.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/account/account_service.dart';
import 'package:motoya/domain/features/account/account_service.dart';
import 'package:motoya/domain/features/onboarding/phone_auth_service.dart';
import 'package:motoya/presentation/features/account/account_actions.dart';

class _Account implements AccountService {
  final deletion = Completer<void>();
  int calls = 0;
  @override
  Future<void> deleteAccount() {
    calls++;
    return deletion.future;
  }

  @override
  Future<void> sendFeedback(
    FeedbackKind kind,
    String topic,
    String text,
  ) async {}
}

class _Phone implements PhoneAuthService {
  final signedOut = Completer<void>();
  int signOuts = 0;
  @override
  Future<void> signOut() {
    signOuts++;
    return signedOut.future;
  }

  @override
  Future<void> sendCode(
    String phoneDigits, {
    void Function()? onAutoVerified,
  }) async {}
  @override
  Future<bool> verifyCode(String phoneDigits, String code) async => true;
}

class _AccountPage extends ConsumerWidget {
  const _AccountPage();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: TextButton(
      onPressed: () => confirmDeleteAccount(context, ref),
      child: const Text('Delete test account'),
    ),
  );
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  _Account account,
  _Phone phone,
) async {
  final container = ProviderContainer(
    overrides: [
      accountServiceProvider.overrideWithValue(account),
      phoneAuthServiceProvider.overrideWithValue(phone),
    ],
  );
  container.read(onboardingProvider.notifier).phoneVerified('900000001');
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/account',
    routes: [
      GoRoute(path: '/account', builder: (_, _) => const _AccountPage()),
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('WELCOME')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delete test account'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Eliminar cuenta'));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  test(
    'real identity uses real account deletion even with simulated trips',
    () {
      final wasReady = firebaseReady;
      addTearDown(() => firebaseReady = wasReady);
      firebaseReady = true;
      expect(liveServer, isFalse);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(accountServiceProvider),
        isA<FirebaseAccountService>(),
      );
    },
  );
  test('offline exhibition uses simulated account actions', () {
    final wasReady = firebaseReady;
    addTearDown(() => firebaseReady = wasReady);
    firebaseReady = false;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(accountServiceProvider), isA<FakeAccountService>());
  });
  testWidgets(
    'deletion waits for server and sign-out before clearing identity',
    (tester) async {
      final account = _Account();
      final phone = _Phone();
      final container = await _open(tester, account, phone);
      expect(account.calls, 1);
      expect(phone.signOuts, 0);
      expect(find.text('WELCOME'), findsNothing);
      account.deletion.complete();
      await tester.pumpAndSettle();
      expect(phone.signOuts, 1);
      expect(find.text('WELCOME'), findsNothing);
      expect(container.read(onboardingProvider).phone, '900000001');
      phone.signedOut.complete();
      await tester.pumpAndSettle();
      expect(find.text('WELCOME'), findsOneWidget);
      expect(container.read(onboardingProvider).phone, isNull);
      expect(find.text('Tu cuenta fue eliminada'), findsOneWidget);
    },
  );
  testWidgets('server refusal preserves session and does not claim success', (
    tester,
  ) async {
    final account = _Account();
    final phone = _Phone();
    final container = await _open(tester, account, phone);
    account.deletion.completeError(
      const AccountFailure('Termina tu viaje primero'),
    );
    await tester.pumpAndSettle();
    expect(phone.signOuts, 0);
    expect(container.read(onboardingProvider).phone, '900000001');
    expect(find.text('Termina tu viaje primero'), findsOneWidget);
    expect(find.text('Tu cuenta fue eliminada'), findsNothing);
    expect(find.text('WELCOME'), findsNothing);
  });
}
