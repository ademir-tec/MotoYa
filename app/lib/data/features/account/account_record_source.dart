import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:motoya/data/features/account/passenger_record.dart';
import 'package:motoya/domain/features/account/account_record_source.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/account/trip_history.dart';

class FirebaseAccountRecordSource implements AccountRecordSource {
  FirebaseAccountRecordSource(this.enabled);

  @override
  final bool enabled;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  Stream<List<TripRecord>> history() {
    final uid = _uid;

    if (uid == null) return Stream.value(const []);

    return FirebaseFirestore.instance
        .collection('trips')
        .where('passengerId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((q) => [for (final d in q.docs) ?tripRecordFrom(d.data())]);
  }

  @override
  Stream<double?> rating() {
    final uid = _uid;

    if (uid == null) return Stream.value(null);

    return FirebaseFirestore.instance
        .doc('users/$uid')
        .snapshots()
        .map((d) => (d.data()?['rating'] as num?)?.toDouble());
  }

  @override
  Stream<PassengerStanding> standing() {
    final uid = _uid;

    if (uid == null) {
      return Stream.value(const PassengerStanding(activeWarnings: 0));
    }

    var warnings = <Map<String, dynamic>>[];

    var suspended = false;

    final subscriptions = <StreamSubscription<dynamic>>[];

    late StreamController<PassengerStanding> controller;

    void emit() {
      if (!controller.isClosed) {
        controller.add(
          standingFrom(
            warnings: warnings,
            suspended: suspended,
            now: DateTime.now(),
          ),
        );
      }
    }

    controller = StreamController<PassengerStanding>(
      onListen: () {
        final db = FirebaseFirestore.instance;

        subscriptions.add(
          db
              .collection('sanctions')
              .where('uid', isEqualTo: uid)
              .where('kind', isEqualTo: 'warning')
              .snapshots()
              .listen((q) {
                warnings = [for (final d in q.docs) d.data()];
                emit();
              }, onError: controller.addError),
        );

        subscriptions.add(
          db.doc('users/$uid').snapshots().listen((d) {
            suspended = d.data()?['status'] == 'suspended';
            emit();
          }, onError: controller.addError),
        );
      },
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      },
    );

    return controller.stream;
  }
}
