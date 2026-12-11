import 'dart:async';

import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/account/trip_history.dart';

abstract interface class AccountRecordSource {
  bool get enabled;
  Stream<List<TripRecord>> history();
  Stream<PassengerStanding> standing();
  Stream<double?> rating();
}
