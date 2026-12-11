import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/driver_presence.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';

/// The online drivers' motorbikes, kept up to date.

class OnlineDriversController extends Notifier<List<MapMotorbike>> {
  @override
  List<MapMotorbike> build() {
    final presence = ref.watch(driverPresenceProvider);

    final subscription = presence.watch().listen((d) => state = d);

    ref.onDispose(subscription.cancel);

    return presence.current;
  }
}
