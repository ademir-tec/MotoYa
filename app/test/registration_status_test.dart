import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/driver/registration/driver_application.dart';
import 'package:motoya/features/driver/registration/firebase_driver_registration_service.dart';

void main() {
  test('the photos keep the names the server and the panel use', () {
    expect(DocKind.tiv.serverName, 'propertyCard');
    expect(DocKind.record.serverName, 'background');
    expect(DocKind.soat.serverName, 'soat');
    for (final kind in DocKind.values) {
      expect(DocKind.fromServer(kind.serverName), kind);
    }
  });

  test('the review on the server, as the driver sees it', () {
    final sent = Timestamp.fromDate(DateTime(2026, 9, 29, 10));
    expect(statusFromDriver(null), isNull);
    expect(statusFromDriver({'name': 'Luis'}), isNull);

    final review = statusFromDriver({
      'status': 'in_review',
      'submittedAt': sent,
    })!;
    expect(review.state, ReviewState.inReview);
    expect(review.sentAt, sent.toDate());

    final observed = statusFromDriver({
      'status': 'observed',
      'submittedAt': sent,
      'observedDocs': ['soat', 'propertyCard'],
      'reviewNote': 'Fotos borrosas',
    })!;
    expect(observed.state, ReviewState.observed);
    expect(observed.notes, {
      DocKind.soat: 'Fotos borrosas',
      DocKind.tiv: 'Fotos borrosas',
    });

    final rejected = statusFromDriver({
      'status': 'rejected',
      'submittedAt': sent,
      'reviewNote': 'La TIV no está a tu nombre',
    })!;
    expect(rejected.state, ReviewState.rejected);
    expect(rejected.reason, 'La TIV no está a tu nombre');

    expect(
      statusFromDriver({'status': 'approved', 'submittedAt': sent})!.state,
      ReviewState.approved,
    );
  });
}
