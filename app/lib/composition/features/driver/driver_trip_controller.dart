import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/driver/route_guide.dart';
import 'package:motoya/presentation/features/driver/driver_trip_controller.dart';

final driverTripProvider =
    NotifierProvider<DriverTripController, DriverTripState>(
      DriverTripController.new,
    );

/// Next maneuver for the leg being driven, recomputed as the driver moves.

final driverGuideProvider = Provider<RouteGuide?>((ref) {
  final route = ref.watch(driverTripProvider.select((s) => s.route));

  return route == null ? null : RouteGuide(route);
});
