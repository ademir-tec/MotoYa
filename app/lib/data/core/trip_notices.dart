import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:motoya/domain/core/trip_notices.dart';

/// Tests and platforms without notices.

class NoTripNotices implements TripNotices {
  const NoTripNotices();

  @override
  Future<void> show({
    required String tag,

    required String title,

    required String body,
  }) async {}

  @override
  Future<void> ongoing({required String title, required String body}) async {}

  @override
  Future<void> ended() async {}

  @override
  Future<void> askPermission() async {}
}

/// Android channel for trip notices; the server uses the same id.

const tripNoticeChannel = AndroidNotificationChannel(
  'trip',

  'Tu viaje',

  description: 'Cuando tu moto llega, cuando te escriben y cuando termina',

  importance: Importance.high,
);

/// The fixed notice while a trip lasts: silent, it only keeps you posted.

const tripLiveChannel = AndroidNotificationChannel(
  'trip_live',

  'Viaje en curso',

  description: 'Dónde está tu moto mientras dura el viaje',

  importance: Importance.low,

  playSound: false,

  enableVibration: false,
);

const _orange = Color(0xFFD9480F);

class LocalTripNotices implements TripNotices {
  LocalTripNotices._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static Future<LocalTripNotices> create() async {
    final plugin = FlutterLocalNotificationsPlugin();

    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_motoya'),
      ),
    );

    final notices = LocalTripNotices._(plugin);

    await notices._android?.createNotificationChannel(tripNoticeChannel);

    await notices._android?.createNotificationChannel(tripLiveChannel);

    // A fixed notice left by a run of the app that was closed mid-trip.

    await notices._android?.stopForegroundService();

    return notices;
  }

  @override
  Future<void> show({
    required String tag,

    required String title,

    required String body,
  }) async {
    final onScreen =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

    if (onScreen) return;

    await _plugin.show(
      // Id 0 and the tag, like Firebase Cloud Messaging: one replaces the

      // other instead of showing twice.
      id: 0,

      title: title,

      body: body,

      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          tripNoticeChannel.id,

          tripNoticeChannel.name,

          channelDescription: tripNoticeChannel.description,

          importance: Importance.high,

          priority: Priority.high,

          color: _orange,

          tag: tag,

          styleInformation: BigTextStyleInformation(body),
        ),
      ),
    );
  }

  /// The last fixed notice shown, so an unchanged one is not sent again.

  String? _live;

  /// Whether the foreground service runs. It starts once, with the app on

  /// screen (Android refuses to start one from the background); after

  /// that only its notice changes.

  bool _serviceUp = false;

  static const _liveDetails = AndroidNotificationDetails(
    'trip_live',

    'Viaje en curso',

    channelDescription: 'Dónde está tu moto mientras dura el viaje',

    importance: Importance.low,

    priority: Priority.low,

    ongoing: true,

    autoCancel: false,

    onlyAlertOnce: true,

    showWhen: false,

    color: _orange,
  );

  @override
  Future<void> ongoing({required String title, required String body}) async {
    final text = '$title\n$body';

    if (text == _live) return;

    _live = text;

    try {
      if (_serviceUp) {
        // Same id as the service's notice: it changes in place.

        await _plugin.show(
          id: moduleTripNoticesLiveId,

          title: title,

          body: body,

          notificationDetails: const NotificationDetails(android: _liveDetails),
        );

        return;
      }

      await _android?.startForegroundService(
        id: moduleTripNoticesLiveId,

        title: title,

        body: body,

        notificationDetails: _liveDetails,

        startType: AndroidServiceStartType.startNotSticky,

        foregroundServiceTypes: {
          AndroidServiceForegroundType.foregroundServiceTypeSpecialUse,
        },
      );

      _serviceUp = true;
    } on Object catch (e) {
      // Without it the trip still works; notices may come late.

      debugPrint('Trip in progress notice failed: $e');
    }
  }

  @override
  Future<void> ended() async {
    if (_live == null && !_serviceUp) return;

    _live = null;

    _serviceUp = false;

    await _android?.stopForegroundService();

    await _plugin.cancel(id: moduleTripNoticesLiveId);
  }

  @override
  Future<void> askPermission() async {
    await _android?.requestNotificationsPermission();
  }
}
