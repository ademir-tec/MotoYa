import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/data/core/demo.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/driver_trip_service.dart';
import 'package:motoya/data/features/driver/firebase_driver_trip_service.dart';
import 'package:motoya/data/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/driver_trip_service.dart';

final driverTripServiceProvider = Provider<DriverTripService>((ref) {
  final wallet = ref.read(walletServiceProvider);

  final DriverTripService service = liveServer
      ? FirebaseDriverTripService()
      : FakeDriverTripService(
          wallet: wallet is FakeWalletService ? wallet : null,
        );

  ref.onDispose(service.close);

  return service;
});

/// The real GPS for live trips on a real phone; the simulated drive for

/// demos (the demo build keeps it so a trip can be shown sitting down).

final driverPositionFeedProvider = Provider<DriverPositionFeed>(
  (ref) => liveServer && !demoMode
      ? GpsDrive(ref.read(locationTrackerProvider))
      : SimulatedDrive(),
);
