import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:motoya/domain/features/driver/wallet.dart';

/// Stands in for the server. Support "confirms" each top-up after

/// [reviewDelay], and [chargeCommission] plays the Cloud Function.

class FakeWalletService implements WalletService, DemoWalletControl {
  FakeWalletService({
    DriverAccount? start,

    this.reviewDelay = const Duration(seconds: 20),
  }) : _account = start ?? _demoAccount();

  final Duration reviewDelay;

  DriverAccount _account;

  final _changes = StreamController<DriverAccount>.broadcast();

  final _timers = <Timer>[];

  /// After the launch month, with some history, like the Stitch design.

  static DriverAccount _demoAccount() {
    final now = DateTime.now();

    return DriverAccount(
      balance: 21.50,

      launchEndsAt: null,

      movements: [
        WalletMovement(
          kind: MovementKind.commission,

          amount: 1.00,

          at: now.subtract(const Duration(hours: 2)),

          detail: 'Viaje a Plaza de Armas',
        ),

        WalletMovement(
          kind: MovementKind.commission,

          amount: 2.00,

          at: now.subtract(const Duration(hours: 5)),

          detail: 'Viaje a UNSCH',
        ),

        WalletMovement(
          kind: MovementKind.topUp,

          amount: 20.00,

          at: now.subtract(const Duration(days: 1)),

          method: TopUpMethod.yape,

          operationCode: '84920135',
        ),
      ],
    );
  }

  @override
  DriverAccount get current => _account;

  @override
  Stream<DriverAccount> watch() => _changes.stream;

  void _set(DriverAccount account) {
    _account = account;

    if (!_changes.isClosed) _changes.add(account);
  }

  @override
  Future<void> requestTopUp({
    required double amount,

    required TopUpMethod method,

    required String operationCode,

    required Uint8List voucher,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final code = operationCode.trim();

    if (amount < minTopUp) {
      throw const TopUpError('La recarga mínima es S/ 10.00');
    }

    // RN-47: a repeated operation number is a fraud pattern.

    if (_account.movements.any((m) => m.operationCode == code)) {
      throw const TopUpError(
        'Ese número de operación ya se usó. Revisa tu comprobante.',
      );
    }

    final movement = WalletMovement(
      kind: MovementKind.topUp,

      amount: amount,

      at: DateTime.now(),

      status: MovementStatus.pending,

      method: method,

      operationCode: code,
    );

    _set(_account.copyWith(movements: [movement, ..._account.movements]));

    _timers.add(Timer(reviewDelay, () => _confirm(movement)));
  }

  /// The demo's Yape: any valid number is approved at once, except the

  /// approval code 000000, refused like an expired one.

  @override
  Future<YapeOutcome> payWithYape({
    required double amount,

    required String phone,

    required String code,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));

    if (code.trim() == '000000') {
      throw const TopUpError(
        'El código de aprobación no es válido o ya venció. Pide uno nuevo en '
        'Yape',
      );
    }

    _set(
      _account.copyWith(
        balance: _account.balance + amount,

        movements: [
          WalletMovement(
            kind: MovementKind.topUp,

            amount: amount,

            at: DateTime.now(),

            method: TopUpMethod.yape,

            operationCode:
                'MP-${DateTime.now().millisecondsSinceEpoch % 1000000}',
          ),

          ..._account.movements,
        ],
      ),
    );

    return YapeOutcome.approved;
  }

  void _confirm(WalletMovement movement) {
    if (!_account.movements.contains(movement)) return;

    _set(
      _account.copyWith(
        balance: _account.balance + movement.amount,

        movements: [
          for (final m in _account.movements)
            identical(m, movement) ? m.withStatus(MovementStatus.done) : m,
        ],
      ),
    );
  }

  /// What the trip-closing Cloud Function does (RN-11).

  void chargeCommission(double amount, String detail) {
    if (amount <= 0) return;

    _set(
      _account.copyWith(
        balance: _account.balance - amount,

        movements: [
          WalletMovement(
            kind: MovementKind.commission,

            amount: amount,

            at: DateTime.now(),

            detail: detail,
          ),

          ..._account.movements,
        ],
      ),
    );
  }

  /// Demo only: switch between the launch month and normal commissions.

  @override
  void debugSetLaunch(bool inLaunch) => _set(
    inLaunch
        ? _account.copyWith(
            launchEndsAt: DateTime.now().add(const Duration(days: 23)),
          )
        : _account.copyWith(clearLaunch: true),
  );

  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }

    _changes.close();
  }
}
