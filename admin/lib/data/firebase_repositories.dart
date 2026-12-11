import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:firebase_auth/firebase_auth.dart' as fa;
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/panel_data.dart';
import '../domain/panel_identity.dart';

Object? _encode(Object? value) =>
    value is PanelInstant ? fs.Timestamp.fromDate(value.toDate()) : value;
dynamic _decode(dynamic value) {
  if (value is fs.GeoPoint) {
    return PanelCoordinates(value.latitude, value.longitude);
  }
  if (value is fs.Timestamp) return PanelInstant(value.toDate());
  if (value is Map) {
    return value.map((k, v) => MapEntry(k as String, _decode(v)));
  }
  if (value is List) return value.map(_decode).toList();
  return value;
}

class FirebasePanelDocument implements PanelDocument<Map<String, dynamic>> {
  FirebasePanelDocument(this.raw);
  final fs.DocumentSnapshot<Map<String, dynamic>> raw;
  @override
  String get id => raw.id;
  @override
  bool get exists => raw.exists;
  @override
  Map<String, dynamic>? data() => _decode(raw.data()) as Map<String, dynamic>?;
}

class FirebasePanelQueryDocument extends FirebasePanelDocument
    implements PanelQueryDocument<Map<String, dynamic>> {
  FirebasePanelQueryDocument(
    fs.QueryDocumentSnapshot<Map<String, dynamic>> super.raw,
  );
  @override
  Map<String, dynamic> data() => super.data()!;
}

class FirebasePanelAggregation implements PanelAggregation {
  FirebasePanelAggregation(this.raw, this.fields);
  final fs.AggregateQuery raw;
  final List<PanelAggregateField> fields;
  @override
  Future<PanelAggregateResult> get() async {
    final result = await raw.get();
    return PanelAggregateResult(
      count: fields.any((f) => f.field == null) ? result.count : null,
      sums: {
        for (final f in fields)
          if (f.field != null) f.field!: result.getSum(f.field!),
      },
    );
  }
}

class FirebasePanelQuery implements PanelQuery<Map<String, dynamic>> {
  FirebasePanelQuery(this.raw);
  final fs.Query<Map<String, dynamic>> raw;
  @override
  PanelQuery<Map<String, dynamic>> where(
    String field, {
    Object? isEqualTo,
    Object? isGreaterThanOrEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Iterable<Object?>? whereIn,
  }) => FirebasePanelQuery(
    raw.where(
      field,
      isEqualTo: _encode(isEqualTo),
      isGreaterThanOrEqualTo: _encode(isGreaterThanOrEqualTo),
      isLessThan: _encode(isLessThan),
      isLessThanOrEqualTo: _encode(isLessThanOrEqualTo),
      isGreaterThan: _encode(isGreaterThan),
      whereIn: whereIn,
    ),
  );
  @override
  PanelQuery<Map<String, dynamic>> orderBy(
    String field, {
    bool descending = false,
  }) => FirebasePanelQuery(raw.orderBy(field, descending: descending));
  @override
  PanelQuery<Map<String, dynamic>> startAt(List<Object?> values) =>
      FirebasePanelQuery(raw.startAt(values.map(_encode).toList()));
  @override
  PanelQuery<Map<String, dynamic>> endAt(List<Object?> values) =>
      FirebasePanelQuery(raw.endAt(values.map(_encode).toList()));
  @override
  PanelQuery<Map<String, dynamic>> limit(int size) =>
      FirebasePanelQuery(raw.limit(size));
  PanelQueryResult<Map<String, dynamic>> _result(
    fs.QuerySnapshot<Map<String, dynamic>> q,
  ) => PanelQueryResult(q.docs.map(FirebasePanelQueryDocument.new).toList());
  @override
  Stream<PanelQueryResult<Map<String, dynamic>>> snapshots() =>
      raw.snapshots().map(_result);
  @override
  Future<PanelQueryResult<Map<String, dynamic>>> get() async =>
      _result(await raw.get());
  @override
  PanelAggregation count() =>
      FirebasePanelAggregation(raw.count(), [const PanelAggregateField(null)]);
  @override
  PanelAggregation aggregate(
    PanelAggregateField first, [
    PanelAggregateField? second,
  ]) {
    fs.AggregateField field(PanelAggregateField f) =>
        f.field == null ? fs.count() : fs.sum(f.field!);
    return FirebasePanelAggregation(
      second == null
          ? raw.aggregate(field(first))
          : raw.aggregate(field(first), field(second)),
      [first, ?second],
    );
  }
}

class FirebasePanelDocumentReference
    implements PanelDocumentReference<Map<String, dynamic>> {
  FirebasePanelDocumentReference(this.raw);
  final fs.DocumentReference<Map<String, dynamic>> raw;
  @override
  Future<PanelDocument<Map<String, dynamic>>> get() async =>
      FirebasePanelDocument(await raw.get());
  @override
  Stream<PanelDocument<Map<String, dynamic>>> snapshots() =>
      raw.snapshots().map(FirebasePanelDocument.new);
}

class FirebasePanelDataRepository implements PanelDataRepository {
  FirebasePanelDataRepository(this.raw);
  final fs.FirebaseFirestore raw;
  @override
  PanelQuery<Map<String, dynamic>> collection(String path) =>
      FirebasePanelQuery(raw.collection(path));
  @override
  PanelDocumentReference<Map<String, dynamic>> doc(String path) =>
      FirebasePanelDocumentReference(raw.doc(path));
}

class FirebasePanelUser implements PanelUser {
  FirebasePanelUser(this.raw);
  final fa.User raw;
  @override
  String get uid => raw.uid;
  @override
  String? get email => raw.email;
  @override
  Future<PanelToken> getIdTokenResult([bool forceRefresh = false]) async {
    final t = await raw.getIdTokenResult(forceRefresh);
    return PanelToken(t.claims, t.authTime);
  }
}

class FirebasePanelIdentityRepository implements PanelIdentityRepository {
  FirebasePanelIdentityRepository(this.raw);
  final fa.FirebaseAuth raw;
  PanelUser? _user(fa.User? u) => u == null ? null : FirebasePanelUser(u);
  @override
  PanelUser? get currentUser => _user(raw.currentUser);
  @override
  Stream<PanelUser?> idTokenChanges() => raw.idTokenChanges().map(_user);
  @override
  Stream<PanelUser?> authStateChanges() => raw.authStateChanges().map(_user);
  @override
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      await raw.signInWithEmailAndPassword(email: email, password: password);
    } on fa.FirebaseAuthException catch (e) {
      throw PanelAuthFailure(e.code, e.message);
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await raw.sendPasswordResetEmail(email: email);
    } on fa.FirebaseAuthException catch (e) {
      throw PanelAuthFailure(e.code, e.message);
    }
  }

  @override
  Future<void> signOut() => raw.signOut();
}

class FirebasePanelCommandGateway implements PanelCommandGateway {
  FirebasePanelCommandGateway(this.raw);
  final FirebaseFunctions raw;
  @override
  Future<Map<String, dynamic>> execute(
    String command,
    Map<String, Object?> data,
  ) async {
    try {
      final result = await raw.httpsCallable(command).call(data);
      return result.data is Map
          ? Map<String, dynamic>.from(result.data as Map)
          : const {};
    } on FirebaseFunctionsException catch (e) {
      throw ActionFailure(switch (e.code) {
        'unavailable' || 'deadline-exceeded' =>
          'No hay conexión con el servidor. Inténtalo de nuevo',
        'internal' => 'Algo falló en el servidor. Inténtalo de nuevo',
        _ =>
          e.message?.replaceFirst(RegExp(r'\s*\[\d{3}\]$'), '') ??
              'No se pudo completar',
      });
    }
  }
}
