import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where drivers send top-ups (RN-16). Support sets it in the admin panel;
/// the app reads it from the server later.
const motoyaTopUpNumber = '965479649';

/// RN-15: the smallest top-up.
const minTopUp = 10.00;

/// Quick amounts on the top-up screen.
const topUpPresets = [10.00, 20.00, 50.00];

/// Yape and Plin operation numbers have 6 to 8 digits.
bool isValidOperationCode(String code) =>
    RegExp(r'^\d{6,8}$').hasMatch(code.trim());

enum TopUpMethod {
  yape('Yape'),
  plin('Plin');

  const TopUpMethod(this.label);
  final String label;
}

enum MovementKind { topUp, commission }

/// A top-up waits for support (RN-17); commissions are final.
enum MovementStatus { pending, done, rejected }

/// One line of the balance history (RF-C09).
class WalletMovement {
  const WalletMovement({
    required this.kind,
    required this.amount,
    required this.at,
    this.status = MovementStatus.done,
    this.method,
    this.operationCode,
    this.detail,
  });

  final MovementKind kind;

  /// Always positive: top-ups add it, commissions take it away.
  final double amount;
  final DateTime at;
  final MovementStatus status;
  final TopUpMethod? method;
  final String? operationCode;

  /// For commissions, the trip that paid it.
  final String? detail;

  WalletMovement withStatus(MovementStatus status) => WalletMovement(
    kind: kind,
    amount: amount,
    at: at,
    status: status,
    method: method,
    operationCode: operationCode,
    detail: detail,
  );
}

/// The driver's balance as the server keeps it (RN-11 to RN-17, RN-28).
class DriverAccount {
  const DriverAccount({
    required this.balance,
    required this.launchEndsAt,
    this.movements = const [],
  });

  final double balance;

  /// End of the commission-free launch month; null once it is over.
  final DateTime? launchEndsAt;

  /// Newest first.
  final List<WalletMovement> movements;

  bool inLaunchAt(DateTime now) {
    final end = launchEndsAt;
    return end != null && now.isBefore(end);
  }

  List<WalletMovement> get pendingTopUps => [
    for (final m in movements)
      if (m.kind == MovementKind.topUp && m.status == MovementStatus.pending) m,
  ];

  DriverAccount copyWith({
    double? balance,
    DateTime? launchEndsAt,
    bool clearLaunch = false,
    List<WalletMovement>? movements,
  }) => DriverAccount(
    balance: balance ?? this.balance,
    launchEndsAt: clearLaunch ? null : launchEndsAt ?? this.launchEndsAt,
    movements: movements ?? this.movements,
  );
}

/// Why the server turned a top-up request down right away.
class TopUpError implements Exception {
  const TopUpError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The balance lives on the server: the app only asks for top-ups and
/// shows what the server says. Commissions are charged by the Cloud
/// Function that closes the trip.
abstract interface class WalletService {
  DriverAccount get current;

  /// Every change: a confirmed top-up, a commission, support's answer.
  Stream<DriverAccount> watch();

  /// RF-C10: amount, Yape or Plin operation number and the voucher
  /// picture. It stays pending until support checks the bank statement.
  Future<void> requestTopUp({
    required double amount,
    required TopUpMethod method,
    required String operationCode,
    required Uint8List voucher,
  });
}

/// Stands in for the server. Support "confirms" each top-up after
/// [reviewDelay], and [chargeCommission] plays the Cloud Function.
class FakeWalletService implements WalletService {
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

final walletServiceProvider = Provider<WalletService>((ref) {
  final service = FakeWalletService();
  ref.onDispose(service.dispose);
  return service;
});

/// The driver's balance, kept up to date from the server.
class DriverAccountController extends Notifier<DriverAccount> {
  @override
  DriverAccount build() {
    final service = ref.watch(walletServiceProvider);
    final subscription = service.watch().listen((a) => state = a);
    ref.onDispose(subscription.cancel);
    return service.current;
  }
}

final driverAccountProvider =
    NotifierProvider<DriverAccountController, DriverAccount>(
      DriverAccountController.new,
    );
