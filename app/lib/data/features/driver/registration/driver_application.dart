import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';

import 'package:motoya/domain/features/driver/registration/driver_application.dart';

/// Stands in for the server. In demo mode the status screen has buttons
/// to play support's answer.
class FakeDriverRegistrationService
    implements DriverRegistrationService, DemoRegistrationControl {
  RegistrationStatus? _status;
  final _changes = StreamController<RegistrationStatus?>.broadcast();

  @override
  RegistrationStatus? get current => _status;

  @override
  Stream<RegistrationStatus?> watch() => _changes.stream;

  void _set(RegistrationStatus? status) {
    _status = status;
    if (!_changes.isClosed) _changes.add(status);
  }

  @override
  Future<void> submit(DriverApplication application) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _set(
      RegistrationStatus(state: ReviewState.inReview, sentAt: DateTime.now()),
    );
  }

  @override
  Future<void> resubmit(DriverApplication application) => submit(application);

  @override
  void debugApprove() => _answer(ReviewState.approved);

  @override
  void debugObserve() => _answer(
    ReviewState.observed,
    notes: const {
      DocKind.soat: 'La foto del SOAT está borrosa; tómala de nuevo',
    },
  );

  @override
  void debugReject() => _answer(
    ReviewState.rejected,
    reason: 'El nombre de la tarjeta de propiedad no coincide con el DNI',
  );

  void _answer(
    ReviewState state, {
    Map<DocKind, String> notes = const {},
    String? reason,
  }) {
    final sentAt = _status?.sentAt ?? DateTime.now();
    _set(
      RegistrationStatus(
        state: state,
        sentAt: sentAt,
        notes: notes,
        reason: reason,
      ),
    );
  }

  void dispose() => _changes.close();
}
