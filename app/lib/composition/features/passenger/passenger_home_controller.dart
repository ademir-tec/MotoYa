import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/presentation/features/passenger/passenger_home_controller.dart';

final passengerHomeProvider =
    NotifierProvider<PassengerHomeController, PassengerHomeState>(
      PassengerHomeController.new,
    );
