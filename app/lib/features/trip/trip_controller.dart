import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/trip_history.dart';
import '../fare/fare_rules.dart';
import '../places/place.dart';
import 'trip_service.dart';

enum TripPhase { none, enRoute, waiting, onTrip, finished, noShow }

/// Seconds the passenger has to answer "¿Todo bien?" before the SOS goes
/// off by itself (section 4.9).
const safetyCheckSeconds = 60;

class TripState {
  const TripState({
    this.phase = TripPhase.none,
    this.trip,
    this.acceptedAt,
    this.approachStart,
    this.driverPosition,
    this.progress = 0,
    this.minutesLeft = 0,
    this.waited = Duration.zero,
    this.surcharge = 0,
    this.total = 0,
    this.penalty = 0,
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
  final GeoPoint? driverPosition;
  final double progress;
  final int minutesLeft;
  final Duration waited;
  final double surcharge;
  final double total;
  final double penalty;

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
    GeoPoint? driverPosition,
    double? progress,
    int? minutesLeft,
    Duration? waited,
    double? surcharge,
    double? total,
    double? penalty,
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
      driverPosition: driverPosition ?? this.driverPosition,
      progress: progress ?? this.progress,
      minutesLeft: minutesLeft ?? this.minutesLeft,
      waited: waited ?? this.waited,
      surcharge: surcharge ?? this.surcharge,
      total: total ?? this.total,
      penalty: penalty ?? this.penalty,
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

  @override
  TripState build() {
    // Kept in a field: `ref` cannot be read inside onDispose.
    _service = ref.read(tripServiceProvider);
    ref.onDispose(_stop);
    return const TripState();
  }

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
      case DriverArrived():
        state = state.copyWith(
          phase: TripPhase.waiting,
          driverPosition: state.trip!.draft.pickup,
          progress: 0,
          messages: _with(ChatAuthor.system, '$name marcó "Llegué"'),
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
      case DriverCancelledNoShow(:final penalty):
        _record(TripOutcome.noShow, penalty);
        state = state.copyWith(phase: TripPhase.noShow, penalty: penalty);
      case MessageReceived(:final message):
        state = state.copyWith(messages: [...state.messages, message]);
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
            driverName: trip.offer.driver.name,
            plate: trip.offer.driver.plate,
            amount: amount,
            payment: trip.draft.payment,
            outcome: outcome,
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

  /// Cancels the trip and returns the penalty the passenger now owes the
  /// driver: none before "Llegué" (RN-34), [WaitRules.cancelPenalty] after.
  double cancel({String? reason}) {
    final penalty = state.phase == TripPhase.waiting
        ? WaitRules.cancelPenalty
        : 0.0;
    if (state.isLive) _record(TripOutcome.cancelled, penalty);
    _service.cancel(reason: reason);
    _stop();
    state = const TripState();
    return penalty;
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

final tripProvider = NotifierProvider<TripController, TripState>(
  TripController.new,
);
