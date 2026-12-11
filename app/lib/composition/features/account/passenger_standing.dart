import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/presentation/features/account/passenger_standing.dart';

final passengerStandingProvider =
    NotifierProvider<PassengerStandingController, PassengerStanding>(
      PassengerStandingController.new,
    );
