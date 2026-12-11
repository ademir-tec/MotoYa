import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/yape_mercado_pago.dart';

/// The balance as the server keeps it: `drivers/{uid}.balance`, the launch
/// month from `config/pricing`, the moves in `walletMoves` (top-ups
/// confirmed by support, commissions charged when a trip ends, support's
/// adjustments) and the top-ups still waiting or rejected in `topUps`.
/// A top-up uploads its screenshot and goes to `requestTopUp`.
class FirebaseWalletService implements WalletService {
  FirebaseWalletService({
    required this.yape,
    FirebaseFirestore? db,
    FirebaseStorage? storage,
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
  }) : _db = db ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance,
       _functions = functions ?? appFunctions,
       _auth = auth ?? FirebaseAuth.instance {
    _users = _auth.authStateChanges().listen(_follow);
  }

  /// Mercado Pago's side of a Yape payment.
  final YapeTokenizer yape;
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;

  final _changes = StreamController<DriverAccount>.broadcast();
  StreamSubscription<User?>? _users;
  final _subscriptions = <StreamSubscription<Object?>>[];

  double _balance = 0;
  Map<String, dynamic>? _pricing;
  List<Map<String, dynamic>> _moves = const [];
  List<Map<String, dynamic>> _topUps = const [];
  DriverAccount _account = const DriverAccount(balance: 0, launchEndsAt: null);

  @override
  DriverAccount get current => _account;

  @override
  Stream<DriverAccount> watch() => _changes.stream;

  void _follow(User? user) {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
    _balance = 0;
    _moves = const [];
    _topUps = const [];
    if (user == null) return _emit();
    final uid = user.uid;
    void ignore(Object _) {}
    _subscriptions
      ..add(
        _db.doc('drivers/$uid').snapshots().listen((d) {
          _balance = (d.data()?['balance'] as num?)?.toDouble() ?? 0;
          _emit();
        }, onError: ignore),
      )
      ..add(
        _db.doc('config/pricing').snapshots().listen((d) {
          _pricing = d.data();
          _emit();
        }, onError: ignore),
      )
      ..add(
        _db
            .collection('walletMoves')
            .where('driverId', isEqualTo: uid)
            .orderBy('at', descending: true)
            .limit(50)
            .snapshots()
            .listen((q) {
              _moves = [for (final d in q.docs) d.data()];
              _emit();
            }, onError: ignore),
      )
      ..add(
        _db
            .collection('topUps')
            .where('driverId', isEqualTo: uid)
            .orderBy('createdAt', descending: true)
            .limit(30)
            .snapshots()
            .listen((q) {
              _topUps = [
                for (final d in q.docs) {...d.data(), 'id': d.id},
              ];
              _emit();
            }, onError: ignore),
      );
  }

  void _emit() {
    _account = accountFrom(
      balance: _balance,
      pricing: _pricing,
      moves: _moves,
      topUps: _topUps,
      now: DateTime.now(),
    );
    if (!_changes.isClosed) _changes.add(_account);
  }

  @override
  Future<void> requestTopUp({
    required double amount,
    required TopUpMethod method,
    required String operationCode,
    required Uint8List voucher,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const TopUpError('Inicia sesión para recargar');
    // Each screenshot under its own name.
    final requestId = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    try {
      await _storage
          .ref('topUps/$uid/$requestId.jpg')
          .putData(voucher, SettableMetadata(contentType: 'image/jpeg'));
    } on FirebaseException {
      throw const TopUpError(
        'No se pudo subir la captura. Revisa tu internet e inténtalo de nuevo',
      );
    }
    try {
      await _functions.httpsCallable('requestTopUp').call({
        'amount': amount,
        'method': method.name,
        'operationCode': operationCode.trim(),
        'requestId': requestId,
      });
    } on FirebaseFunctionsException catch (e) {
      throw TopUpError(functionsMessage(e));
    }
  }

  @override
  Future<YapeOutcome> payWithYape({
    required double amount,
    required String phone,
    required String code,
  }) async {
    if (_auth.currentUser == null) {
      throw const TopUpError('Inicia sesión para recargar');
    }
    // The number and the code go to Mercado Pago, never to MotoYa.
    final token = await yape.token(phone: phone, code: code);
    final Map<dynamic, dynamic> result;
    try {
      final call = await _functions.httpsCallable('topUpWithYape').call({
        'amount': amount,
        'token': token,
        'requestId': newRequestId(),
      });
      result = call.data as Map? ?? const {};
    } on FirebaseFunctionsException catch (e) {
      throw TopUpError(functionsMessage(e));
    }
    return switch (result['status']) {
      'approved' => YapeOutcome.approved,
      'pending' => YapeOutcome.pending,
      _ => throw TopUpError(
        result['message'] as String? ??
            'Yape no aprobó el pago. Revisa tus datos y vuelve a intentarlo',
      ),
    };
  }

  void dispose() {
    _users?.cancel();
    for (final s in _subscriptions) {
      s.cancel();
    }
    _changes.close();
  }
}

/// The account from the server's documents. Confirmed top-ups come from
/// `walletMoves` (with their method and number from `topUps`); pending and
/// rejected ones only live in `topUps`.
DriverAccount accountFrom({
  required double balance,
  required Map<String, dynamic>? pricing,
  required List<Map<String, dynamic>> moves,
  required List<Map<String, dynamic>> topUps,
  required DateTime now,
}) {
  DateTime at(Object? value) => value is Timestamp ? value.toDate() : now;
  TopUpMethod method(Object? value) =>
      value == 'plin' ? TopUpMethod.plin : TopUpMethod.yape;
  final byId = {for (final t in topUps) t['id']: t};

  final start = pricing?['launchStart'];
  final end = pricing?['launchEnd'];
  final inLaunch =
      start is Timestamp &&
      end is Timestamp &&
      !now.isBefore(start.toDate()) &&
      !now.isAfter(end.toDate());

  final movements = <WalletMovement>[
    for (final t in topUps)
      if (t['status'] == 'pending' || t['status'] == 'rejected')
        WalletMovement(
          kind: MovementKind.topUp,
          amount: (t['amount'] as num).toDouble(),
          at: at(t['createdAt']),
          status: t['status'] == 'pending'
              ? MovementStatus.pending
              : MovementStatus.rejected,
          method: method(t['method']),
          operationCode: t['operationCode'] as String?,
          detail: t['reason'] as String?,
        ),
    for (final m in moves)
      switch (m['type']) {
        'topup' => WalletMovement(
          kind: MovementKind.topUp,
          amount: (m['amount'] as num).toDouble().abs(),
          at: at(m['at']),
          method: method(byId[m['topUpId']]?['method']),
          operationCode: byId[m['topUpId']]?['operationCode'] as String?,
        ),
        'commission' => WalletMovement(
          kind: MovementKind.commission,
          amount: (m['amount'] as num).toDouble().abs(),
          at: at(m['at']),
          detail: 'Viaje en Huamanga',
        ),
        _ => WalletMovement(
          kind: MovementKind.adjustment,
          amount: (m['amount'] as num).toDouble().abs(),
          at: at(m['at']),
          adds: (m['amount'] as num) >= 0,
          detail: m['reason'] as String?,
        ),
      },
  ]..sort((a, b) => b.at.compareTo(a.at));

  return DriverAccount(
    balance: balance,
    launchEndsAt: inLaunch ? (end).toDate() : null,
    movements: movements,
  );
}
