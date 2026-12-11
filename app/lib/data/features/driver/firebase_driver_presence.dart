import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/domain/features/driver/driver_presence.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/places/place.dart';

/// RN-57: a driver's point rounded to about 50 m (0.0005° in Huamanga), so
/// passengers see where motorbikes are without seeing where a driver lives
/// or waits. The exact position is shared only during a trip.
GeoPoint approximate(GeoPoint p) {
  double round(double v) => (v / 0.0005).round() * 0.0005;
  return GeoPoint(round(p.lat), round(p.lng));
}

/// Online drivers heard from in the last [maxAge]; older points are phones
/// that closed the app without going offline.
List<MapMotorbike> freshDrivers(
  Iterable<Map<String, dynamic>> docs,
  DateTime now, {
  Duration maxAge = FirebaseDriverPresence.maxAge,
}) => [
  for (final d in docs)
    if ((d['at'] as Timestamp?)?.toDate() case final at?
        when now.difference(at) <= maxAge)
      MapMotorbike(
        GeoPoint((d['lat'] as num).toDouble(), (d['lng'] as num).toDouble()),
        heading: (d['heading'] as num? ?? 0).toDouble(),
      ),
];

/// Free drivers in `presence/{uid}`. The driver's app publishes its point
/// while online and deletes it when it takes a trip or goes offline; the
/// passenger's app reads the ones heard from recently.
class FirebaseDriverPresence implements DriverPresenceService {
  FirebaseDriverPresence({FirebaseFirestore? db, FirebaseAuth? auth})
    : _db = db ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const maxAge = Duration(minutes: 3);

  /// A parked driver sends no new points: this keeps them visible.
  static const heartbeat = Duration(minutes: 1);
  static const _minGap = Duration(seconds: 10);

  // Driver side.
  GeoPoint? _exact;
  GeoPoint? _sent;
  DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  final _heading = HeadingTracker();
  Timer? _beat;

  // Passenger side.
  final _changes = StreamController<List<MapMotorbike>>.broadcast();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _query;
  Timer? _sweep;
  List<Map<String, dynamic>> _docs = const [];
  List<MapMotorbike> _current = const [];

  DocumentReference<Map<String, dynamic>>? get _mine {
    final uid = _auth.currentUser?.uid;
    return uid == null ? null : _db.doc('presence/$uid');
  }

  @override
  void publish(String driverId, GeoPoint at) {
    _exact = at;
    _heading.update(at);
    _beat ??= Timer.periodic(heartbeat, (_) => _send(force: true));
    _send();
  }

  void _send({bool force = false}) {
    final at = _exact;
    final ref = _mine;
    if (at == null || ref == null) return;
    final point = approximate(at);
    final now = DateTime.now();
    final moved = point != _sent;
    if (!force && (!moved || now.difference(_sentAt) < _minGap)) return;
    _sent = point;
    _sentAt = now;
    unawaited(
      ref
          .set({
            'lat': point.lat,
            'lng': point.lng,
            'heading': _heading.heading,
            'at': FieldValue.serverTimestamp(),
          })
          // Not approved yet: the rules refuse it, and nobody sees it.
          .catchError((Object e) => debugPrint('Presence not sent: $e')),
    );
  }

  @override
  void remove(String driverId) {
    _beat?.cancel();
    _beat = null;
    _exact = null;
    _sent = null;
    unawaited(_mine?.delete().catchError((Object _) {}));
  }

  @override
  List<MapMotorbike> get current {
    _listen();
    return _current;
  }

  @override
  Stream<List<MapMotorbike>> watch() {
    _listen();
    return _changes.stream;
  }

  void _listen() {
    if (_query != null) return;
    final since = DateTime.now().subtract(const Duration(minutes: 30));
    _query = _db
        .collection('presence')
        .where('at', isGreaterThan: Timestamp.fromDate(since))
        .snapshots()
        .listen((snapshot) {
          final me = _auth.currentUser?.uid;
          _docs = [
            for (final doc in snapshot.docs)
              if (doc.id != me) doc.data(),
          ];
          _emit();
        }, onError: (Object e) => debugPrint('Presence not readable: $e'));
    // Points age even when nothing changes.
    _sweep = Timer.periodic(const Duration(seconds: 30), (_) => _emit());
  }

  void _emit() {
    _current = freshDrivers(_docs, DateTime.now());
    if (!_changes.isClosed) _changes.add(_current);
  }

  void dispose() {
    _beat?.cancel();
    _sweep?.cancel();
    _query?.cancel();
    _changes.close();
  }
}
