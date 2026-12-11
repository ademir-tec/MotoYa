import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/trip_notices.dart';
import 'package:motoya/domain/core/trip_notices.dart';

/// Replaced in main() by [LocalTripNotices].

final tripNoticesProvider = Provider<TripNotices>(
  (ref) => const NoTripNotices(),
);
