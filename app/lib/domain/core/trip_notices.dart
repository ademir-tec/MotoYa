/// The passenger's trip on the phone's notices while MotoYa is in the
/// background (the owner, 29 Sep 2026):
///
/// - A fixed notice while the trip lasts ("Edwin viene por ti · 3 min"),
///   shown by a foreground service: Android does not freeze or close the
///   app meanwhile, so the trip keeps following the driver.
/// - A notice when something happens: the motorbike arrived, the driver
///   wrote, cancelled or left, the trip ended. With the app on screen the
///   trip screen already says it, so nothing is shown then.
///
/// With the server, Firebase Cloud Messaging sends the same notices even
/// when the app is closed (functions/src/push.ts); both use the same tag,
/// so the phone shows only one.
abstract interface class TripNotices {
  /// Shows [title] and [body] unless the app is on screen.
  Future<void> show({
    required String tag,
    required String title,
    required String body,
  });

  /// The fixed notice of the trip in progress; starts it or updates it.
  Future<void> ongoing({required String title, required String body});

  /// The trip is over: the fixed notice goes away.
  Future<void> ended();

  /// Asks Android 13 or later for permission to show notices, once.
  Future<void> askPermission();
}

/// Id of the fixed notice (a foreground service's cannot be 0).
const moduleTripNoticesLiveId = 1;
