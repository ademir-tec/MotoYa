import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/presentation/features/ride/ride_search_controller.dart';

final rideSearchProvider =
    NotifierProvider<RideSearchController, RideSearchState>(
      RideSearchController.new,
    );
