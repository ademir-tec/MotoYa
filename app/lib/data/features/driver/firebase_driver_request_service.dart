import 'package:motoya/data/features/places/routing_service.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

/// RN-05: requests farther than this never reach the driver.
const _maxKmToPickup = 3.0;

/// How long a driver waits for the passenger to choose (RN-08).
const _answerWait = Duration(minutes: 2);

/// The driver's side of the negotiation on Firestore. Approved drivers
/// read the requests still searching (the rules check the approval); the
/// answer goes through `sendRideOffer`, where the server checks balance,
/// distance and time to the pickup.
class FirebaseDriverRequestService implements DriverRequestService {
  FirebaseDriverRequestService({
    FirebaseFirestore? db,
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
  }) : _db = db ?? FirebaseFirestore.instance,
       _functions = functions ?? appFunctions,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;

  StreamController<RequestEvent>? _controller;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _requests;
  Timer? _sweep;
  GeoPoint _position = const GeoPoint(0, 0);
  QuerySnapshot<Map<String, dynamic>>? _last;
  final _shown = <String>{};
  final _skipped = <String>{};
  final _pending = <String, Completer<DriverAnswer>>{};
  final _watching = <StreamSubscription<Object?>>[];

  @override
  Stream<RequestEvent> goOnline(GeoPoint position) {
    goOffline();
    _position = position;
    final controller = _controller = StreamController<RequestEvent>();
    _requests = _db
        .collection('requests')
        .where('status', isEqualTo: 'searching')
        .snapshots()
        .listen(
          (snapshot) {
            _last = snapshot;
            _refresh();
          },
          onError: (Object e) {
            // Not approved yet, or offline: nothing arrives.
            debugPrint('Requests not readable: $e');
          },
        );
    // Requests expire on the server; the list forgets them on time.
    _sweep = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
    return controller.stream;
  }

  void _refresh() {
    final snapshot = _last;
    if (snapshot == null) return;
    final me = _auth.currentUser?.uid;
    final now = DateTime.now();
    final open = <String, IncomingRequest>{};
    for (final doc in snapshot.docs) {
      final data = doc.data();
      if (data['passengerId'] == me || _skipped.contains(doc.id)) continue;
      final expires = (data['expiresAt'] as Timestamp?)?.toDate();
      if (expires == null || expires.isBefore(now)) continue;
      final request = _requestFrom(doc.id, data);
      if (request.kmToPickup > _maxKmToPickup) continue;
      open[doc.id] = request;
    }
    for (final entry in open.entries) {
      if (_shown.add(entry.key)) _emit(RequestArrived(entry.value));
    }
    for (final id in [..._shown]) {
      if (open.containsKey(id) || _pending.containsKey(id)) continue;
      _shown.remove(id);
      _emit(RequestWithdrawn(id));
    }
  }

  IncomingRequest _requestFrom(String id, Map<String, dynamic> data) {
    GeoPoint point(Object? value) {
      final p = value as Map<String, dynamic>;
      return GeoPoint(
        (p['lat'] as num).toDouble(),
        (p['lng'] as num).toDouble(),
      );
    }

    String name(Object? value) =>
        (value as Map<String, dynamic>)['name'] as String? ?? '';

    final pickup = point(data['pickup']);
    final destination = point(data['destination']);
    final km = (data['km'] as num).toDouble();
    final kmToPickup = _position.distanceKmTo(pickup);
    int minutesFor(double km, {double detour = 1}) =>
        math.max(1, (km * detour / averageMotoKmh * 60).ceil());
    final fullName = data['passengerName'] as String? ?? 'Pasajero';
    return IncomingRequest(
      id: id,
      // The first name is enough for the driver.
      passengerName: fullName.split(' ').first,
      passengerRating: (data['passengerRating'] as num?)?.toDouble() ?? 5,
      pickupName: name(data['pickup']),
      destinationName: name(data['destination']),
      pickup: pickup,
      destination: destination,
      route: [pickup, destination],
      distanceKm: km,
      minutes: minutesFor(km),
      offer: (data['offer'] as num).toDouble(),
      payment: PaymentMethod.values.firstWhere(
        (p) => p.name == data['payment'],
        orElse: () => PaymentMethod.cash,
      ),
      kmToPickup: kmToPickup,
      minutesToPickup: minutesFor(
        kmToPickup,
        detour: EstimatedRoutingService.detourFactor,
      ),
    );
  }

  @override
  Future<DriverAnswer> answer(
    IncomingRequest request,
    double price, {
    GeoPoint? position,
  }) async {
    final at = position ?? _position;
    final completer = Completer<DriverAnswer>();
    _pending[request.id] = completer;
    try {
      await _functions.httpsCallable('sendRideOffer').call({
        'requestId': request.id,
        'position': {'lat': at.lat, 'lng': at.lng},
        'etaMinutes': request.minutesToPickup,
        'kind': price > request.offer + 1e-9 ? 'counter' : 'accept',
        'price': price,
      });
    } on FirebaseFunctionsException catch (e) {
      _pending.remove(request.id);
      return DriverAnswer(AnswerOutcome.expired, problem: functionsMessage(e));
    }
    final me = _auth.currentUser?.uid;
    void done(DriverAnswer answer) {
      _pending.remove(request.id);
      if (!completer.isCompleted) completer.complete(answer);
    }

    final timeout = Timer(
      _answerWait,
      () => done(const DriverAnswer(AnswerOutcome.expired)),
    );
    late final StreamSubscription<Object?> watch;
    watch = _db.doc('requests/${request.id}').snapshots().listen(
      (doc) {
        final data = doc.data();
        final status = data?['status'];
        if (status == 'matched' && data?['driverId'] == me) {
          done(
            DriverAnswer(
              AnswerOutcome.chosen,
              tripId: data?['tripId'] as String? ?? '',
            ),
          );
        } else if (status == 'matched') {
          done(const DriverAnswer(AnswerOutcome.choseAnother));
        } else if (status == 'cancelled' || status == 'expired') {
          done(const DriverAnswer(AnswerOutcome.expired));
        }
      },
      // The request closed for someone else: the rules stop showing it.
      onError: (Object _) =>
          done(const DriverAnswer(AnswerOutcome.choseAnother)),
    );
    _watching.add(watch);
    final answer = await completer.future;
    timeout.cancel();
    await watch.cancel();
    _watching.remove(watch);
    return answer;
  }

  @override
  void skip(IncomingRequest request) {
    _skipped.add(request.id);
    _shown.remove(request.id);
  }

  void _emit(RequestEvent event) {
    final controller = _controller;
    if (controller != null && !controller.isClosed) controller.add(event);
  }

  @override
  void goOffline() {
    _requests?.cancel();
    _requests = null;
    _sweep?.cancel();
    _sweep = null;
    _last = null;
    for (final w in _watching) {
      w.cancel();
    }
    _watching.clear();
    // Answers still waiting lose their request when the driver leaves.
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete(const DriverAnswer(AnswerOutcome.expired));
    }
    _pending.clear();
    _shown.clear();
    _controller?.close();
    _controller = null;
  }
}
