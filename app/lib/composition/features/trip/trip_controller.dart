import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/presentation/features/trip/trip_controller.dart';

final tripProvider = NotifierProvider<TripController, TripState>(
  TripController.new,
);
