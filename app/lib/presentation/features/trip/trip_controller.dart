import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/core/trip_notices.dart';
import 'package:motoya/composition/features/account/trip_history.dart';
import 'package:motoya/composition/features/trip/trip_service.dart';
import 'package:motoya/domain/core/trip_notices.dart';
import 'package:motoya/domain/features/account/trip_history.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/trip/trip_controller.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

class TripState {
  const TripState({
    this.phase = TripPhase.none,

    this.trip,

    this.acceptedAt,

    this.approachStart,

    this.approachRoute = const [],

    this.driverPosition,

    this.progress = 0,

    this.minutesLeft = 0,

    this.waited = Duration.zero,

    this.surcharge = 0,

    this.total = 0,

    this.boarded = false,

    this.messages = const [],

    this.readMessages = 0,

    this.safetyCheckSecondsLeft,

    this.sosSent = false,

    this.sosAutomatic = false,

    this.sosPanelOpen = false,
  });

  final TripPhase phase;

  final TripStart? trip;

  final DateTime? acceptedAt;

  /// Where the driver was when the passenger accepted; frames the map

  /// while they come to the pickup.

  final GeoPoint? approachStart;

  /// The streets the driver takes to the pickup.

  final List<GeoPoint> approachRoute;

  final GeoPoint? driverPosition;

  final double progress;

  final int minutesLeft;

  final Duration waited;

  final double surcharge;

  final double total;

  /// The passenger tapped "Ya subí" and waits for the driver's PIN.

  final bool boarded;

  final List<ChatMessage> messages;

  final int readMessages;

  /// Counting down while "¿Todo bien?" is on screen; null otherwise.

  final int? safetyCheckSecondsLeft;

  final bool sosSent;

  final bool sosAutomatic;

  final bool sosPanelOpen;

  bool get isLive =>
      phase == TripPhase.enRoute ||
      phase == TripPhase.waiting ||
      phase == TripPhase.onTrip;

  int get unreadMessages => messages
      .skip(readMessages)
      .where((m) => m.author == ChatAuthor.driver)
      .length;

  Duration get freeWaitLeft {
    final left = WaitRules.freeWait - waited;

    return left.isNegative ? Duration.zero : left;
  }

  TripState copyWith({
    TripPhase? phase,

    GeoPoint? approachStart,

    List<GeoPoint>? approachRoute,

    GeoPoint? driverPosition,

    double? progress,

    int? minutesLeft,

    Duration? waited,

    double? surcharge,

    double? total,

    bool? boarded,

    List<ChatMessage>? messages,

    int? readMessages,

    int? Function()? safetyCheckSecondsLeft,

    bool? sosSent,

    bool? sosAutomatic,

    bool? sosPanelOpen,
  }) {
    return TripState(
      phase: phase ?? this.phase,

      trip: trip,

      acceptedAt: acceptedAt,

      approachStart: approachStart ?? this.approachStart,

      approachRoute: approachRoute ?? this.approachRoute,

      driverPosition: driverPosition ?? this.driverPosition,

      progress: progress ?? this.progress,

      minutesLeft: minutesLeft ?? this.minutesLeft,

      waited: waited ?? this.waited,

      surcharge: surcharge ?? this.surcharge,

      total: total ?? this.total,

      boarded: boarded ?? this.boarded,

      messages: messages ?? this.messages,

      readMessages: readMessages ?? this.readMessages,

      safetyCheckSecondsLeft: safetyCheckSecondsLeft != null
          ? safetyCheckSecondsLeft()
          : this.safetyCheckSecondsLeft,

      sosSent: sosSent ?? this.sosSent,

      sosAutomatic: sosAutomatic ?? this.sosAutomatic,

      sosPanelOpen: sosPanelOpen ?? this.sosPanelOpen,
    );
  }
}

class TripController extends Notifier<TripState> {
  StreamSubscription<TripEvent>? _subscription;

  Timer? _safetyTimer;

  late TripService _service;

  late TripNotices _notices;

  @override
  TripState build() {
    // Kept in fields: `ref` cannot be read inside onDispose.

    _service = ref.read(tripServiceProvider);

    _notices = ref.read(tripNoticesProvider);

    ref.onDispose(() {
      _stop();

      unawaited(_notices.ended());
    });

    listenSelf((_, next) => _showOngoing(next));

    return const TripState();
  }

  /// The fixed notice while the trip lasts, so the phone keeps following

  /// it with MotoYa in the background; it goes away when the trip ends.

  void _showOngoing(TripState s) {
    final trip = s.trip;

    if (!s.isLive || trip == null) {
      unawaited(_notices.ended());

      return;
    }

    final driver = trip.offer.driver;

    final minutes = '${s.minutesLeft < 1 ? 1 : s.minutesLeft} min';

    final (title, body) = switch (s.phase) {
      TripPhase.enRoute => (
        '${driver.firstName} viene por ti',

        'Llega en $minutes · ${driver.motorbike} · Placa ${driver.plate}',
      ),

      TripPhase.waiting => (
        '${driver.firstName} te espera',

        'En ${trip.draft.pickupName} · Placa ${driver.plate}',
      ),

      _ => (
        'En viaje a ${trip.draft.destinationName}',

        'Llegas en $minutes · Pagas ${formatSoles(trip.offer.price)} '
            '${_howToPay(trip.draft.payment)}',
      ),
    };

    unawaited(_notices.ongoing(title: title, body: body));
  }

  static String _howToPay(PaymentMethod payment) => switch (payment) {
    PaymentMethod.cash => 'en efectivo',

    PaymentMethod.yape => 'por Yape',

    PaymentMethod.plin => 'por Plin',
  };

  void start(TripStart trip) {
    _stop();

    final name = trip.offer.driver.firstName;

    state = TripState(
      phase: TripPhase.enRoute,

      trip: trip,

      acceptedAt: DateTime.now(),

      minutesLeft: trip.offer.etaMinutes,

      messages: [
        ChatMessage(
          ChatAuthor.system,

          'Chat abierto con $name. Se cierra al terminar el viaje.',
        ),
      ],

      readMessages: 1,
    );

    _subscription = _service.follow(trip).listen(_onEvent);
  }

  void _onEvent(TripEvent event) {
    if (!state.isLive) return;

    final name = state.trip!.offer.driver.firstName;

    switch (event) {
      case DriverMoved(:final position, :final progress, :final minutesLeft):
        state = state.copyWith(
          approachStart: state.approachStart ?? position,

          driverPosition: position,

          progress: progress,

          minutesLeft: minutesLeft,
        );

      case DriverRoute(:final points):
        state = state.copyWith(approachRoute: points);

      case DriverArrived():
        state = state.copyWith(
          phase: TripPhase.waiting,

          driverPosition: state.trip!.draft.pickup,

          progress: 0,

          messages: _with(ChatAuthor.system, '$name marcó "Llegué"'),
        );

        _notice(
          'arrived',

          '$name llegó',

          'Te espera en ${state.trip!.draft.pickupName} · Placa '
              '${state.trip!.offer.driver.plate}. Sal ahora: en '
              '${WaitRules.noShowAfter.inMinutes} minutos puede irse.',
        );

      case WaitUpdated(:final waited, :final surcharge):
        state = state.copyWith(waited: waited, surcharge: surcharge);

      case TripStarted():
        state = state.copyWith(
          phase: TripPhase.onTrip,

          progress: 0,

          minutesLeft: state.trip!.draft.minutes,

          messages: _with(ChatAuthor.system, 'Viaje iniciado con el PIN'),
        );

      case TripFinished(:final total):
        _closeSafetyCheck();

        _record(TripOutcome.completed, total);

        state = state.copyWith(
          phase: TripPhase.finished,

          total: total,

          progress: 1,

          driverPosition: state.trip!.draft.destination,

          sosPanelOpen: false,
        );

        _notice(
          'finished',

          '¡Llegaste!',

          'Paga ${formatSoles(total)} ${_howToPay(state.trip!.draft.payment)} '
              'a $name. Califica tu viaje en MotoYa.',
        );

      case DriverCancelledNoShow():
        _record(TripOutcome.noShow, 0);

        state = state.copyWith(phase: TripPhase.noShow);

        _notice(
          'noshow',

          '$name canceló el viaje',

          'Te esperó ${WaitRules.noShowAfter.inMinutes} minutos y no saliste. '
              'Es una advertencia; no se te cobra nada.',
        );

      case DriverCancelled(:final reason):
        _closeSafetyCheck();

        _record(TripOutcome.cancelled, 0);

        state = state.copyWith(
          phase: TripPhase.driverCancelled,

          messages: _with(
            ChatAuthor.system,

            reason.isEmpty
                ? '$name canceló el viaje'
                : '$name canceló: $reason',
          ),
        );

        _notice(
          'cancelled',

          '$name canceló el viaje',

          reason.isEmpty
              ? 'Pide otra moto en MotoYa.'
              : 'Motivo: $reason. Pide otra moto en MotoYa.',
        );

      case MessageReceived(:final message):
        state = state.copyWith(messages: [...state.messages, message]);

        // "Ya llegué" already has its own notice.

        if (message.author == ChatAuthor.driver && !message.automatic) {
          _notice('chat', name, message.text);
        }

      case SafetyCheckRequested():
        _openSafetyCheck();
    }
  }

  void _record(TripOutcome outcome, double amount) {
    final trip = state.trip!;

    ref
        .read(tripHistoryProvider.notifier)
        .add(
          TripRecord(
            at: state.acceptedAt ?? DateTime.now(),

            pickupName: trip.draft.pickupName,

            destinationName: trip.draft.destinationName,

            driverName: trip.offer.driver.firstName,

            plate: trip.offer.driver.plate,

            amount: amount,

            payment: trip.draft.payment,

            outcome: outcome,
          ),
        );
  }

  /// What happened (arrived, wrote, cancelled, left, trip ended), on the

  /// phone's notices when MotoYa is in the background. The tag matches the

  /// server's (functions/src/push.ts), so the same notice never shows

  /// twice.

  void _notice(String event, String title, String body) {
    final tripId = state.trip!.tripId;

    unawaited(
      _notices.show(
        tag: 'trip-${tripId.isEmpty ? 'local' : tripId}-$event',

        title: title,

        body: body,
      ),
    );
  }

  List<ChatMessage> _with(ChatAuthor author, String text) => [
    ...state.messages,

    ChatMessage(author, text),
  ];

  void sendMessage(String text) {
    final clean = text.trim();

    if (clean.isEmpty || !state.isLive) return;

    state = state.copyWith(
      messages: _with(ChatAuthor.passenger, clean),

      readMessages: state.messages.length + 1,
    );

    _service.sendMessage(clean);
  }

  void markChatRead() =>
      state = state.copyWith(readMessages: state.messages.length);

  void boarded() {
    if (state.phase != TripPhase.waiting || state.boarded) return;

    state = state.copyWith(boarded: true);

    _service.notifyBoarded();
  }

  void _openSafetyCheck() {
    if (state.safetyCheckSecondsLeft != null) return;

    state = state.copyWith(safetyCheckSecondsLeft: () => safetyCheckSeconds);

    _safetyTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = (state.safetyCheckSecondsLeft ?? 0) - 1;

      if (left > 0) {
        state = state.copyWith(safetyCheckSecondsLeft: () => left);

        return;
      }

      _closeSafetyCheck();

      _service.answerSafetyCheck(fine: false);

      sos(automatic: true);
    });
  }

  void _closeSafetyCheck() {
    _safetyTimer?.cancel();

    _safetyTimer = null;

    if (state.safetyCheckSecondsLeft != null) {
      state = state.copyWith(safetyCheckSecondsLeft: () => null);
    }
  }

  void answerSafetyCheck({required bool fine}) {
    if (state.safetyCheckSecondsLeft == null) return;

    _closeSafetyCheck();

    _service.answerSafetyCheck(fine: fine);

    if (!fine) sos();
  }

  void sos({bool automatic = false}) {
    if (!state.isLive) return;

    state = state.copyWith(
      sosSent: true,

      sosAutomatic: automatic,

      sosPanelOpen: true,
    );

    _service.sendSos(automatic: automatic);
  }

  void closeSosPanel() => state = state.copyWith(sosPanelOpen: false);

  /// A cancellation waiting for the server: a second tap does nothing.

  bool _cancelling = false;

  /// Cancels the trip. It never costs money; after "Llegué" it is a

  /// warning, like a no-show (RN-34). Null when done; otherwise why the

  /// server said no, and the trip goes on.

  Future<String?> cancel({String? reason}) async {
    if (_cancelling) return null;

    _cancelling = true;

    try {
      final phase = state.phase;

      final live = state.isLive;

      final refused = await _service.cancel(reason: reason);

      if (refused != null || !ref.mounted) return refused;

      if (live) {
        _record(
          phase == TripPhase.waiting
              ? TripOutcome.cancelledLate
              : TripOutcome.cancelled,

          0,
        );
      }

      _stop();

      state = const TripState();

      return null;
    } finally {
      _cancelling = false;
    }
  }

  void submitReview({required int stars, required String comment}) {
    if (state.phase != TripPhase.finished) return;

    _service.submitReview(stars: stars, comment: comment.trim());

    ref.read(tripHistoryProvider.notifier).rateLatest(stars);

    reset();
  }

  void reset() {
    _stop();

    state = const TripState();
  }

  void _stop() {
    _safetyTimer?.cancel();

    _safetyTimer = null;

    _subscription?.cancel();

    _subscription = null;
  }
}
