/// Read models and query contracts owned by MotoYa, without Firebase types.
class PanelInstant {
  const PanelInstant(this.value);
  factory PanelInstant.fromDate(DateTime value) => PanelInstant(value);
  final DateTime value;
  DateTime toDate() => value;
}

class PanelCoordinates {
  const PanelCoordinates(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

abstract interface class PanelDocument<T> {
  String get id;
  bool get exists;
  T? data();
}

abstract interface class PanelQueryDocument<T> implements PanelDocument<T> {
  @override
  T data();
}

class PanelQueryResult<T> {
  const PanelQueryResult(this.docs);
  final List<PanelQueryDocument<T>> docs;
  int get size => docs.length;
  bool get empty => docs.isEmpty;
}

class PanelAggregateField {
  const PanelAggregateField(this.field);
  final String? field;
}

PanelAggregateField sum(String field) => PanelAggregateField(field);
PanelAggregateField count() => const PanelAggregateField(null);

class PanelAggregateResult {
  const PanelAggregateResult({this.count, this.sums = const {}});
  final int? count;
  final Map<String, num?> sums;
  num? getSum(String field) => sums[field];
}

abstract interface class PanelAggregation {
  Future<PanelAggregateResult> get();
}

abstract interface class PanelQuery<T> {
  PanelQuery<T> where(
    String field, {
    Object? isEqualTo,
    Object? isGreaterThanOrEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Iterable<Object?>? whereIn,
  });
  PanelQuery<T> orderBy(String field, {bool descending = false});
  PanelQuery<T> limit(int size);
  PanelQuery<T> startAt(List<Object?> values);
  PanelQuery<T> endAt(List<Object?> values);
  Stream<PanelQueryResult<T>> snapshots();
  Future<PanelQueryResult<T>> get();
  PanelAggregation count();
  PanelAggregation aggregate(
    PanelAggregateField first, [
    PanelAggregateField? second,
  ]);
}

abstract interface class PanelDocumentReference<T> {
  Future<PanelDocument<T>> get();
  Stream<PanelDocument<T>> snapshots();
}

abstract interface class PanelDataRepository {
  PanelQuery<Map<String, dynamic>> collection(String path);
  PanelDocumentReference<Map<String, dynamic>> doc(String path);
}
