import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';

import 'package:motoya/domain/features/driver/driver_profile.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';

/// The simulated driver for demos and tests. In demo mode the profile has

/// buttons to play support's answer.

class FakeMyDriverService implements MyDriverService, DemoDriverControl {
  FakeMyDriverService({MyDriver? start}) : _me = start ?? demoDriver();

  MyDriver? _me;

  DriverChangeDraft? _draft;

  final _changes = StreamController<MyDriver?>.broadcast();

  @override
  MyDriver? get current => _me;

  @override
  Stream<MyDriver?> watch() => _changes.stream;

  void _set(MyDriver me) {
    _me = me;

    if (!_changes.isClosed) _changes.add(me);
  }

  @override
  Future<void> requestChange(DriverChangeDraft draft) async {
    final me = _me!;

    if (me.changeInReview) {
      throw const RegistrationFailure(
        'Ya tienes un cambio en revisión. Espera la respuesta de soporte',
      );
    }

    await Future<void>.delayed(const Duration(milliseconds: 400));

    _draft = draft;

    _set(
      me.copyWith(
        change: DriverChangeRequest(
          kind: draft.kind,

          status: ChangeStatus.inReview,

          sentAt: DateTime.now(),
        ),
      ),
    );
  }

  /// Support approves: the new data replaces the approved data.

  @override
  void debugApprove() {
    final me = _me!;

    final d = _draft;

    final change = me.change;

    if (d == null || change == null) return;

    final s = me.summary;

    final docs = me.documents;

    final newBike = d.kind == DriverChangeKind.motorbike;

    _set(
      MyDriver(
        summary: DriverSummary(
          id: s.id,

          name: s.name,

          rank: s.rank,

          rating: s.rating,

          trips: s.trips,

          motorbike: newBike
              ? '${d.brand.trim()} ${d.model.trim()}'
              : s.motorbike,

          color: newBike || d.kind == DriverChangeKind.color
              ? d.color.trim()
              : s.color,

          plate: newBike ? normalizePlate(d.plate) : s.plate,
        ),

        documents: DriverDocuments(
          soatExpires: d.soatExpires ?? docs.soatExpires,

          licenseClass: docs.licenseClass,

          licenseExpires: d.licenseExpires ?? docs.licenseExpires,

          hasRecord: docs.hasRecord,

          passengerHelmet: d.helmet ?? docs.passengerHelmet,

          year: newBike ? d.year ?? docs.year : docs.year,
        ),

        stats: me.stats,

        change: DriverChangeRequest(
          kind: change.kind,

          status: ChangeStatus.approved,

          sentAt: change.sentAt,
        ),
      ),
    );

    _draft = null;
  }

  @override
  void debugReject() {
    final me = _me!;

    final change = me.change;

    if (change == null) return;

    _set(
      me.copyWith(
        change: DriverChangeRequest(
          kind: change.kind,

          status: ChangeStatus.rejected,

          sentAt: change.sentAt,

          note: 'La foto no se lee bien; tómala de nuevo con más luz',
        ),
      ),
    );

    _draft = null;
  }

  void dispose() => _changes.close();
}
