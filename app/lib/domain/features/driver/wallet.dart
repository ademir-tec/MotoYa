import 'dart:async';
import 'dart:typed_data';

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

/// Support's adjustments (RF-S25) go either way, with a reason.
enum MovementKind { topUp, commission, adjustment }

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
    this.adds,
  });

  final MovementKind kind;

  /// Always positive: [credit] says whether it adds or takes away.
  final double amount;

  /// For an adjustment, whether it adds; the other kinds know it.
  final bool? adds;

  /// Top-ups add, commissions take away; an adjustment says which.
  bool get credit => adds ?? kind != MovementKind.commission;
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
    adds: adds,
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

  /// RF-C10 with Mercado Pago: pays [amount] by Yape with the driver's
  /// [phone] and the approval [code] from the Yape app, without leaving
  /// MotoYa. The server credits it as soon as Mercado Pago approves.
  /// Throws a [TopUpError] with the reason when it is refused.
  Future<YapeOutcome> payWithYape({
    required double amount,
    required String phone,
    required String code,
  });
}

/// A Yape payment went through: credited now, or still being checked by
/// Mercado Pago (it is credited by itself when approved).
enum YapeOutcome { approved, pending }
