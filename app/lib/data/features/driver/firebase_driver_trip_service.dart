import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/driver/driver_trip_service.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

/// The driver's trip on the server. "Llegué", the PIN, the end, the
/// no-show and the cancel are Cloud Functions, which check the distance,
/// the PIN and the money; the phone only writes its chat messages and its
/// position (`trips/{id}/live/driver`) for the passenger's map.
class FirebaseDriverTripService implements DriverTripService {
  FirebaseDriverTripService({
    FirebaseFirestore? db,
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
  }) : _db = db ?? FirebaseFirestore.instance,
       _functions = functions ?? appFunctions,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;

  /// The passenger's map needs no more than this: a point every few
  /// seconds, or sooner after a real move.
  static const _publishEvery = Duration(seconds: 4);
  static const _publishAfterMeters = 25.0;

  StreamController<DriverTripEvent>? _events;
  final _listeners = <StreamSubscription<Object?>>[];
  Timer? _waitTicker;
  DriverTripStart? _trip;
  GeoPoint? _published;
  DateTime _publishedAt = DateTime.fromMillisecondsSinceEpoch(0);
  double _heading = 0;

  String get _tripId => _trip!.tripId;
  DocumentReference<Map<String, dynamic>> get _tripRef =>
      _db.doc('trips/$_tripId');

  @override
  Stream<DriverTripEvent> open(DriverTripStart trip) {
    close();
    _trip = trip;
    final events = _events = StreamController<DriverTripEvent>();
    final me = _auth.currentUser?.uid;
    _listeners
      ..add(
        _tripRef.collection('messages').orderBy('at').snapshots().listen((
          snapshot,
        ) {
          for (final change in snapshot.docChanges) {
            final data = change.doc.data();
            if (change.type != DocumentChangeType.added || data == null) {
              continue;
            }
            if (data['authorId'] == me) continue;
            _emit(
              PassengerMessage(
                ChatMessage(
                  ChatAuthor.passenger,
                  data['text'] as String? ?? '',
                  automatic: data['automatic'] == true,
                ),
              ),
            );
          }
        }),
      )
      ..add(
        _tripRef.snapshots().listen((doc) {
          final data = doc.data();
          if (data?['status'] == 'cancelled' &&
              data?['cancelledBy'] == 'passenger') {
            _waitTicker?.cancel();
            _emit(PassengerCancelled(data?['cancelReason'] as String? ?? ''));
          }
        }),
      );
    return events.stream;
  }

  @override
  Future<bool> markArrived(GeoPoint position) async {
    if (_trip == null) return false;
    updatePosition(position, force: true);
    await _call('markArrived', {'position': _point(position)});
    // A preview of the wait; the server computes the real surcharge.
    final arrived = DateTime.now();
    _waitTicker?.cancel();
    _waitTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final waited = DateTime.now().difference(arrived);
      _emit(WaitTick(waited, WaitRules.surcharge(waited)));
    });
    return true;
  }

  @override
  Future<PinResult> checkPin(String pin, GeoPoint position) async {
    final data = await _call('startTrip', {
      'pin': pin,
      'position': _point(position),
    });
    switch (data['result']) {
      case 'started':
        _waitTicker?.cancel();
        return const PinAccepted();
      case 'wrong':
        return PinWrong((data['triesLeft'] as num).toInt());
      default:
        return const PinLocked();
    }
  }

  @override
  Future<TripClosing> finishTrip(GeoPoint position) async {
    final data = await _call('finishTrip', {'position': _point(position)});
    double money(String key) => (data[key] as num? ?? 0).toDouble();
    return TripClosing(
      total: money('total'),
      surcharge: money('surcharge'),
      commission: money('commission'),
      commissionWaived: money('commissionWaived'),
    );
  }

  @override
  Future<bool> noShow(GeoPoint position) async {
    await _call('markNoShow', {'position': _point(position)});
    _waitTicker?.cancel();
    return true;
  }

  @override
  Future<void> cancel(String reason) async {
    await _call('cancelTrip', {'reason': reason});
    close();
  }

  @override
  void sendMessage(String text) => unawaited(_write(text));

  Future<void> _write(String text) async {
    final me = _auth.currentUser?.uid;
    if (me == null || _trip == null) return;
    try {
      await _tripRef.collection('messages').add({
        'authorId': me,
        'role': 'driver',
        'text': text,
        'automatic': false,
        'at': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      debugPrint('Chat message not sent: ${e.code}');
    }
  }

  @override
  void ratePassenger(int stars) {
    if (_trip == null) return;
    // A rating that does not go through is not worth an error on screen.
    unawaited(
      _call('reviewTrip', {'stars': stars}).then((_) {}, onError: (_) {}),
    );
  }

  @override
  void updatePosition(GeoPoint position, {bool force = false}) {
    if (_trip == null) return;
    final last = _published;
    final now = DateTime.now();
    final moved = last == null
        ? double.infinity
        : last.distanceKmTo(position) * 1000;
    final due = now.difference(_publishedAt) >= _publishEvery;
    if (!force && !due && moved < _publishAfterMeters) return;
    if (last != null && moved >= 5) _heading = last.headingTo(position);
    _published = position;
    _publishedAt = now;
    unawaited(
      _tripRef
          .collection('live')
          .doc('driver')
          .set({
            'lat': position.lat,
            'lng': position.lng,
            'heading': _heading,
            'at': FieldValue.serverTimestamp(),
          })
          .catchError((Object e) => debugPrint('Position not sent: $e')),
    );
  }

  /// Most routes in Huamanga have a few hundred points; more than this
  /// only makes the document heavier.
  static const _maxRoutePoints = 400;

  @override
  void publishRoute(List<GeoPoint> points, {required bool toPickup}) {
    if (_trip == null || points.length < 2) return;
    final every = (points.length / _maxRoutePoints).ceil();
    final kept = [
      for (var i = 0; i < points.length; i += every) points[i],
      if ((points.length - 1) % every != 0) points.last,
    ];
    unawaited(
      _tripRef
          .collection('live')
          .doc('route')
          .set({
            // Flat [lat, lng, lat, lng...]: small, and simple for the rules.
            'points': [
              for (final p in kept) ...[p.lat, p.lng],
            ],
            'leg': toPickup ? 'to_pickup' : 'to_destination',
            'at': FieldValue.serverTimestamp(),
          })
          .catchError((Object e) => debugPrint('Route not sent: $e')),
    );
  }

  /// A step of the trip; false when the server refused it (too far, too
  /// soon), true when done.
  /// Calls [name] for this trip; what the server refuses comes back as a
  /// [DriverTripFailure] the driver reads.
  Future<Map<dynamic, dynamic>> _call(
    String name,
    Map<String, Object?> data,
  ) async {
    try {
      final result = await _functions.httpsCallable(name).call({
        'tripId': _tripId,
        ...data,
      });
      return result.data as Map? ?? const {};
    } on FirebaseFunctionsException catch (e) {
      debugPrint('$name refused: ${e.code} ${e.message}');
      throw DriverTripFailure(functionsMessage(e));
    }
  }

  Map<String, double> _point(GeoPoint p) => {'lat': p.lat, 'lng': p.lng};

  void _emit(DriverTripEvent event) {
    final events = _events;
    if (events != null && !events.isClosed) events.add(event);
  }

  @override
  void close() {
    _waitTicker?.cancel();
    _waitTicker = null;
    for (final l in _listeners) {
      l.cancel();
    }
    _listeners.clear();
    _events?.close();
    _events = null;
  }
}
