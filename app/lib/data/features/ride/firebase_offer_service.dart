import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/domain/features/ride/offer_service.dart';

/// Requests and offers through the Cloud Functions (section 5.1). The
/// server prices the request and keeps the offers; the app listens to
/// `requests/{id}/offers`, which only this passenger can read.
class FirebaseOfferService implements OfferService {
  FirebaseOfferService({FirebaseFirestore? db, FirebaseFunctions? functions})
    : _db = db ?? FirebaseFirestore.instance,
      _functions = functions ?? appFunctions;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  StreamController<DriverOffer>? _controller;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _offers;
  String? _requestId;

  /// The server counts each new passenger offer; answers "at your price"
  /// from an older round no longer hold (RN-07).
  int _round = 1;
  bool _accepted = false;

  @override
  Stream<DriverOffer> request(RideRequest request) {
    cancel();
    final controller = _controller = StreamController<DriverOffer>();
    _open(request, controller);
    return controller.stream;
  }

  Future<void> _open(
    RideRequest request,
    StreamController<DriverOffer> controller,
  ) async {
    try {
      final quote = request.quote;
      if (quote == null || !quote.expiresAt.isAfter(DateTime.now())) {
        throw const RideFailure(
          'La tarifa venció. Vuelve al mapa para cotizar nuevamente',
        );
      }
      final result = await _functions.httpsCallable('createRideRequest').call({
        'quoteId': quote.id,
        'pickupName': request.pickupName,
        'destinationName': request.destinationName,
        'offer': request.offer,
        'payment': request.payment.name,
      });
      final id = (result.data as Map)['requestId'] as String;
      if (controller.isClosed) {
        // The passenger left while the request was being created.
        unawaited(_cancelOnServer(id));
        return;
      }
      _requestId = id;
      _round = 1;
      _accepted = false;
      _offers = _db
          .collection('requests/$id/offers')
          .snapshots()
          .listen(
            (snapshot) {
              for (final change in snapshot.docChanges) {
                if (change.type == DocumentChangeType.removed) continue;
                final offer = _offerFrom(change.doc.data());
                if (offer != null && !controller.isClosed) {
                  controller.add(offer);
                }
              }
            },
            onError: (Object _) {
              if (!controller.isClosed) {
                controller.addError(
                  const RideFailure('Se perdió la conexión con la búsqueda'),
                );
              }
            },
          );
    } on RideFailure catch (e) {
      if (!controller.isClosed) controller.addError(e);
    } on FirebaseFunctionsException catch (e) {
      if (!controller.isClosed) {
        controller.addError(RideFailure(functionsMessage(e)));
      }
    }
  }

  DriverOffer? _offerFrom(Map<String, dynamic>? data) {
    if (data == null) return null;
    if (data['kind'] == 'accept' && data['round'] != _round) return null;
    final motorbike = (data['moto'] as String? ?? '').trim();
    return DriverOffer(
      driver: DriverSummary(
        id: data['driverId'] as String,
        name: data['driverName'] as String? ?? 'Conductor',
        rank: DriverRank.values.firstWhere(
          (r) => r.label == data['rank'],
          orElse: () => DriverRank.newcomer,
        ),
        rating: (data['rating'] as num?)?.toDouble() ?? 0,
        trips: (data['trips'] as num?)?.toInt() ?? 0,
        motorbike: motorbike,
        color: '',
        plate: data['plate'] as String? ?? '',
      ),
      price: (data['price'] as num).toDouble(),
      etaMinutes: (data['etaMinutes'] as num).toInt(),
    );
  }

  @override
  void updatePassengerOffer(double offer) => unawaited(_sendOffer(offer));

  Future<void> _sendOffer(double offer) async {
    final id = _requestId;
    if (id == null) return;
    try {
      await _functions.httpsCallable('updateRideOffer').call({
        'requestId': id,
        'offer': offer,
      });
      _round++;
    } on FirebaseFunctionsException catch (e) {
      final controller = _controller;
      if (controller != null && !controller.isClosed) {
        controller.addError(RideFailure(functionsMessage(e)));
      }
    }
  }

  @override
  Future<AcceptedRide> accept(DriverOffer offer) async {
    final id = _requestId;
    if (id == null) throw const RideFailure('La búsqueda ya terminó');
    try {
      final result = await _functions.httpsCallable('acceptRideOffer').call({
        'requestId': id,
        'driverId': offer.driver.id,
      });
      final tripId = (result.data as Map)['tripId'] as String;
      _accepted = true;
      await _offers?.cancel();
      _offers = null;
      // RN-62: the PIN lives apart and only this passenger can read it.
      final pin = await _db.doc('trips/$tripId/private/pin').get();
      return AcceptedRide(tripId: tripId, pin: pin.data()?['pin'] as String);
    } on FirebaseFunctionsException catch (e) {
      throw RideFailure(functionsMessage(e));
    }
  }

  @override
  void cancel({String? reason}) {
    _offers?.cancel();
    _offers = null;
    _controller?.close();
    _controller = null;
    final id = _requestId;
    _requestId = null;
    if (id != null && !_accepted) unawaited(_cancelOnServer(id));
  }

  Future<void> _cancelOnServer(String id) async {
    try {
      await _functions.httpsCallable('cancelRideRequest').call({
        'requestId': id,
      });
    } on FirebaseFunctionsException {
      // Already closed (taken or expired): nothing to cancel.
    }
  }
}
