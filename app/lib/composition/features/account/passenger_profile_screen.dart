import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/presentation/features/account/passenger_profile_screen.dart';

final passengerRatingProvider =
    NotifierProvider<PassengerRatingController, double?>(
      PassengerRatingController.new,
    );
