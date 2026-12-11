import 'package:motoya/data/features/places/routing_service.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';
import 'package:motoya/domain/features/trip/route_follower.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

/// The passenger's trip as the server keeps it: `trips/{id}` for each
/// step, `live/driver` for where the motorbike is and `messages` for the
/// chat. Every step that matters goes through a Cloud Function; the only
/// thing the phone writes is its own chat messages.
class FirebaseTripService implements TripService {
  FirebaseTripService({
    FirebaseFirestore? db,
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
  }) : _db = db ?? FirebaseFirestore.instance,
       _functions = functions ?? appFunctions,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;

  StreamController<TripEvent>? _events;
  final _listeners = <StreamSubscription<Object?>>[];
  Timer? _waitTicker;

  /// Slides the motorbike along the driver's streets between updates.
  final _follower = RouteFollower();
  Timer? _slide;

  /// How long the slide between two positions takes: about the time
  /// between updates, so the motorbike never stops or jumps.
  static const _slideTime = Duration(seconds: 3);
  TripStart? _trip;
  String _status = 'to_pickup';
  GeoPoint? _driverAt;

  /// How far the driver was when the current leg began, for the progress.
  double? _legKm;

  String get _tripId => _trip!.tripId;
  DocumentReference<Map<String, dynamic>> get _tripRef =>
      _db.doc('trips/$_tripId');

  @override
  Stream<TripEvent> follow(TripStart trip) {
    _close();
    _trip = trip;
    _status = 'to_pickup';
    _legKm = null;
    _follower.follow(const []);
    final events = _events = StreamController<TripEvent>(onCancel: _close);
    final me = _auth.currentUser?.uid;
    _listeners
      ..add(_tripRef.snapshots().listen((doc) => _onTrip(doc.data())))
      ..add(
        _tripRef.collection('live').doc('driver').snapshots().listen((doc) {
          final data = doc.data();
          if (data == null) return;
          _slideTo(
            GeoPoint(
              (data['lat'] as num).toDouble(),
              (data['lng'] as num).toDouble(),
            ),
          );
        }),
      )
      ..add(
        _tripRef.collection('live').doc('route').snapshots().listen((doc) {
          final data = doc.data();
          final flat = (data?['points'] as List?)?.cast<num>();
          if (flat == null || flat.length < 4) return;
          final points = [
            for (var i = 0; i + 1 < flat.length; i += 2)
              GeoPoint(flat[i].toDouble(), flat[i + 1].toDouble()),
          ];
          _follower.follow(points);
          if (data?['leg'] == 'to_pickup') _emit(DriverRoute(points));
        }),
      )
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
              MessageReceived(
                ChatMessage(
                  ChatAuthor.driver,
                  data['text'] as String? ?? '',
                  automatic: data['automatic'] == true,
                ),
              ),
            );
          }
        }),
      );
    return events.stream;
  }

  void _onTrip(Map<String, dynamic>? data) {
    if (data == null) return;
    final status = data['status'] as String? ?? _status;
    if (status == _status) return;
    _status = status;
    switch (status) {
      case 'arrived':
        _emit(const DriverArrived());
        final arrivedAt = (data['arrivedAt'] as Timestamp?)?.toDate();
        if (arrivedAt != null) _tickWait(arrivedAt);
      case 'in_progress':
        _waitTicker?.cancel();
        _legKm = null;
        // Until the driver sends the new leg, the planned trip route.
        _follower.follow(_trip!.draft.route);
        _emit(const TripStarted());
      case 'finished':
        _waitTicker?.cancel();
        _emit(TripFinished((data['total'] as num).toDouble()));
      case 'cancelled':
        _waitTicker?.cancel();
        switch (data['cancelledBy']) {
          case 'no_show':
            _emit(const DriverCancelledNoShow());
          case 'driver':
            _emit(DriverCancelled(data['cancelReason'] as String? ?? ''));
        }
    }
  }

  /// The wait shown while the driver is at the pickup. Only a preview:
  /// the server computes the real surcharge when the trip starts.
  void _tickWait(DateTime arrivedAt) {
    _waitTicker?.cancel();
    void tick() {
      final waited = DateTime.now().difference(arrivedAt);
      _emit(
        WaitUpdated(
          waited.isNegative ? Duration.zero : waited,
          WaitRules.surcharge(waited),
        ),
      );
    }

    tick();
    _waitTicker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  /// Shows the new position step by step along the street.
  void _slideTo(GeoPoint position) {
    _slide?.cancel();
    final steps = _follower.stepsTo(position);
    if (steps.length == 1) return _onDriverAt(steps.single);
    var i = 0;
    _onDriverAt(steps[i++]);
    _slide = Timer.periodic(_slideTime ~/ steps.length, (timer) {
      _onDriverAt(steps[i++]);
      if (i >= steps.length) timer.cancel();
    });
  }

  void _onDriverAt(GeoPoint position) {
    _driverAt = position;
    final trip = _trip;
    if (trip == null) return;
    final target = switch (_status) {
      'to_pickup' => trip.draft.pickup,
      'in_progress' => trip.draft.destination,
      _ => null,
    };
    if (target == null) return;
    // Along the streets when the driver is on the route; otherwise the
    // straight line plus the usual detour.
    final km =
        _follower.kmLeft(position) ??
        position.distanceKmTo(target) * EstimatedRoutingService.detourFactor;
    final legKm = _legKm = math.max(_legKm ?? km, km);
    final minutes = km / averageMotoKmh * 60;
    _emit(
      DriverMoved(
        position,
        legKm == 0 ? 1 : (1 - km / legKm).clamp(0, 1).toDouble(),
        math.max(1, minutes.ceil()),
      ),
    );
  }

  @override
  void sendMessage(String text) => unawaited(_write(text));

  Future<void> _write(String text, {bool automatic = false}) async {
    final me = _auth.currentUser?.uid;
    if (me == null || _trip == null) return;
    try {
      await _tripRef.collection('messages').add({
        'authorId': me,
        'role': 'passenger',
        'text': text,
        'automatic': automatic,
        'at': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      debugPrint('Chat message not sent: ${e.code}');
    }
  }

  /// The driver still types the PIN; the chat tells them the passenger
  /// is on the motorbike.
  @override
  void notifyBoarded() => unawaited(_write('Ya subí', automatic: true));

  /// The server does not raise safety checks yet (section 4.9).
  @override
  void answerSafetyCheck({required bool fine}) {}

  @override
  void sendSos({required bool automatic}) {
    final at = _driverAt;
    unawaited(
      _call('sendSos', {
        'tripId': _tripId,
        'automatic': automatic,
        if (at != null) 'position': {'lat': at.lat, 'lng': at.lng},
      }),
    );
  }

  @override
  Future<String?> cancel({String? reason}) async {
    if (_trip != null && (_status == 'to_pickup' || _status == 'arrived')) {
      try {
        await _functions.httpsCallable('cancelTrip').call({
          'tripId': _tripId,
          'reason': reason ?? '',
        });
      } on FirebaseFunctionsException catch (e) {
        // Still following the trip: its next state comes from the server.
        return functionsMessage(e);
      }
      _status = 'cancelled';
    }
    _close();
    return null;
  }

  @override
  void submitReview({required int stars, required String comment}) {
    if (_trip == null) return;
    unawaited(
      _call('reviewTrip', {
        'tripId': _tripId,
        'stars': stars,
        'comment': comment,
      }),
    );
  }

  Future<void> _call(String name, Map<String, Object?> data) async {
    try {
      await _functions.httpsCallable(name).call(data);
    } on FirebaseFunctionsException catch (e) {
      debugPrint('$name failed: ${e.code} ${e.message}');
    }
  }

  void _emit(TripEvent event) {
    final events = _events;
    if (events != null && !events.isClosed) events.add(event);
  }

  void _close() {
    _waitTicker?.cancel();
    _waitTicker = null;
    _slide?.cancel();
    _slide = null;
    for (final l in _listeners) {
      l.cancel();
    }
    _listeners.clear();
    final events = _events;
    _events = null;
    if (events != null && !events.isClosed) events.close();
  }
}
