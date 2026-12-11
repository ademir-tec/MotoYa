import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/account/trip_history.dart';
import 'package:motoya/presentation/features/account/trip_history.dart';

final tripHistoryProvider =
    NotifierProvider<TripHistoryController, List<TripRecord>>(
      TripHistoryController.new,
    );
