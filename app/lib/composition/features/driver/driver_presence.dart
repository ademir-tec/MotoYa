import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/driver_presence.dart';
import 'package:motoya/data/features/driver/firebase_driver_presence.dart';
import 'package:motoya/domain/features/driver/driver_presence.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/presentation/features/driver/driver_presence.dart';

final driverPresenceProvider = Provider<DriverPresenceService>((ref) {
  if (liveServer) {
    final presence = FirebaseDriverPresence();

    ref.onDispose(presence.dispose);

    return presence;
  }

  final presence = LocalDriverPresence();

  ref.onDispose(presence.dispose);

  return presence;
});

final onlineDriversProvider =
    NotifierProvider<OnlineDriversController, List<MapMotorbike>>(
      OnlineDriversController.new,
    );
