import 'dart:io';

import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';

import 'dart:async';

import 'package:motoya/application/features/ride/ride_search.dart';
import 'package:motoya/domain/features/ride/offer_service.dart';
import 'package:motoya/domain/features/ride/ride_search_controller.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/domain/features/places/place.dart';

void check(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

class Offers implements OfferService {
  StreamController<DriverOffer>? events;
  bool reject = false;
  Completer<AcceptedRide>? pending;
  @override
  Stream<DriverOffer> request(RideRequest request) {
    events = StreamController<DriverOffer>();
    return events!.stream;
  }

  @override
  void updatePassengerOffer(double offer) {}
  @override
  Future<AcceptedRide> accept(DriverOffer offer) async {
    if (reject) throw const RideFailure('El conductor tomó otro viaje');
    return pending?.future ??
        Future.value(const AcceptedRide(tripId: 'trip', pin: '1234'));
  }

  @override
  void cancel({String? reason}) {
    events?.close();
    events = null;
  }
}

Future<void> main() async {
  const point = GeoPoint(-13.16, -74.22);
  const draft = RideDraft(
    pickupName: 'Recojo',
    destinationName: 'Destino',
    pickup: point,
    destination: GeoPoint(-13.15, -74.21),
    route: [point],
    distanceKm: 3,
    minutes: 10,
    recommended: 7,
    offer: 7,
    payment: PaymentMethod.cash,
  );
  const offer = DriverOffer(
    driver: DriverSummary(
      id: 'driver',
      name: 'Luis',
      rank: DriverRank.gold,
      rating: 5,
      trips: 10,
      motorbike: 'Moto',
      color: 'Roja',
      plate: '1234-AB',
    ),
    price: 7,
    etaMinutes: 2,
  );
  final repository = Offers();
  var changes = 0;
  final useCase = RideSearchUseCase(repository, onChanged: (_) => changes++);
  useCase.start(draft);
  repository.events!.add(offer);
  await Future<void>.delayed(Duration.zero);
  check(
    useCase.state.offers.length == 1,
    'The case must receive repository offers',
  );
  final current = useCase.state.offer;
  useCase.changeOffer(-100);
  check(useCase.state.offer == current, 'Invalid offers must be rejected');
  repository.reject = true;
  await useCase.accept('driver');
  check(
    useCase.state.status == SearchStatus.searching &&
        useCase.state.offers.isEmpty,
    'A rejected assignment must keep searching',
  );
  repository.reject = false;
  repository.events!.add(offer);
  await Future<void>.delayed(Duration.zero);
  await useCase.accept('driver');
  check(
    useCase.state.tripId == 'trip' && useCase.state.pin == '1234',
    'Only confirmed assignment opens the trip',
  );
  useCase.dispose();
  final second = Offers()..pending = Completer<AcceptedRide>();
  final disposed = RideSearchUseCase(second, onChanged: (_) => changes++);
  disposed.start(draft);
  second.events!.add(offer);
  await Future<void>.delayed(Duration.zero);
  final acceptance = disposed.accept('driver');
  disposed.dispose();
  final before = changes;
  second.pending!.complete(const AcceptedRide(tripId: 'late', pin: '9999'));
  await acceptance;
  check(
    changes == before,
    'A disposed workflow must not publish a late response',
  );
  stdout.writeln(
    'Ride use case passed without Flutter, Riverpod or Firebase: validation, rejection, confirmation and disposal.',
  );
}
