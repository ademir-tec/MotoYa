import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/driver/firebase_wallet_service.dart';
import 'package:motoya/features/driver/wallet.dart';

void main() {
  final now = DateTime(2026, 10, 10, 12);
  Timestamp ts(DateTime d) => Timestamp.fromDate(d);

  test('the balance, its moves and the top-ups waiting, from the server', () {
    final account = accountFrom(
      balance: 18.5,
      pricing: {
        'launchStart': ts(DateTime(2026, 10, 1)),
        'launchEnd': ts(DateTime(2026, 10, 31)),
      },
      moves: [
        {
          'type': 'commission',
          'amount': -1.07,
          'at': ts(DateTime(2026, 10, 9)),
        },
        {
          'type': 'topup',
          'amount': 20,
          'topUpId': 't1',
          'at': ts(DateTime(2026, 10, 8)),
        },
        {
          'type': 'adjustment',
          'amount': -2,
          'reason': 'Cobro duplicado',
          'at': ts(DateTime(2026, 10, 7)),
        },
      ],
      topUps: [
        {
          'id': 't2',
          'amount': 10,
          'method': 'plin',
          'operationCode': '555666',
          'status': 'pending',
          'createdAt': ts(DateTime(2026, 10, 10, 9)),
        },
        {
          'id': 't1',
          'amount': 20,
          'method': 'yape',
          'operationCode': '84920135',
          'status': 'confirmed',
          'createdAt': ts(DateTime(2026, 10, 8)),
        },
      ],
      now: now,
    );
    expect(account.balance, 18.5);
    // Inside the launch month (RN-28).
    expect(account.inLaunchAt(now), isTrue);
    expect(account.movements.map((m) => m.kind), [
      MovementKind.topUp,
      MovementKind.commission,
      MovementKind.topUp,
      MovementKind.adjustment,
    ]);
    final [pending, commission, confirmed, adjustment] = account.movements;
    expect(pending.status, MovementStatus.pending);
    expect(pending.method, TopUpMethod.plin);
    expect(account.pendingTopUps, [pending]);
    expect(commission.amount, 1.07);
    expect(commission.credit, isFalse);
    // The confirmed top-up keeps its method and number.
    expect(confirmed.operationCode, '84920135');
    expect(confirmed.status, MovementStatus.done);
    expect(adjustment.credit, isFalse);
    expect(adjustment.detail, 'Cobro duplicado');
  });

  test('after the launch month there is none', () {
    final account = accountFrom(
      balance: 0,
      pricing: {
        'launchStart': ts(DateTime(2026, 9, 1)),
        'launchEnd': ts(DateTime(2026, 9, 30)),
      },
      moves: const [],
      topUps: const [],
      now: now,
    );
    expect(account.launchEndsAt, isNull);
  });
}
