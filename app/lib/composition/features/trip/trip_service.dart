import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/places/routing_service.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/trip/firebase_trip_service.dart';
import 'package:motoya/data/features/trip/trip_service.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

final tripServiceProvider = Provider<TripService>((ref) {
  final TripService service = liveServer
      ? FirebaseTripService()
      : FakeTripService(routing: ref.read(routingServiceProvider));

  ref.onDispose(service.cancel);

  return service;
});
