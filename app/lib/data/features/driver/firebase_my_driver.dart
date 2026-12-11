import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/driver/driver_profile.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';

/// The driver's own data from `drivers/{uid}` (only the driver and support
/// read it). A change uploads its photos into a folder of its own
/// (drivers/{uid}/changes/{request}/…) and goes to `requestDriverChange`,
/// which checks it again and leaves it for support (RF-C25).
class FirebaseMyDriverService implements MyDriverService {
  FirebaseMyDriverService({
    FirebaseFirestore? db,
    FirebaseStorage? storage,
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
  }) : _db = db ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance,
       _functions = functions ?? appFunctions,
       _auth = auth ?? FirebaseAuth.instance {
    _users = _auth.authStateChanges().listen(_follow);
  }

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;

  final _changes = StreamController<MyDriver?>.broadcast();
  StreamSubscription<User?>? _users;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _driver;
  MyDriver? _me;

  @override
  MyDriver? get current => _me;

  @override
  Stream<MyDriver?> watch() => _changes.stream;

  void _follow(User? user) {
    _driver?.cancel();
    _driver = null;
    if (user == null) return _set(null);
    _driver = _db
        .doc('drivers/${user.uid}')
        .snapshots()
        .listen(
          (doc) => _set(myDriverFrom(user.uid, doc.data())),
          onError: (_) {},
        );
  }

  void _set(MyDriver? me) {
    _me = me;
    if (!_changes.isClosed) _changes.add(me);
  }

  @override
  Future<void> requestChange(DriverChangeDraft draft) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegistrationFailure('Inicia sesión para enviar el cambio');
    }
    // Its own folder: what support reviews is never overwritten.
    final requestId = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    for (final kind in draft.kind.photos) {
      try {
        await _storage
            .ref('drivers/$uid/changes/$requestId/${kind.serverName}.jpg')
            .putData(
              draft.photos[kind]!,
              SettableMetadata(contentType: 'image/jpeg'),
            );
      } on FirebaseException {
        throw RegistrationFailure(
          'No se pudo subir la foto "${kind.label}". Revisa tu internet e '
          'inténtalo de nuevo',
        );
      }
    }
    try {
      await _functions.httpsCallable('requestDriverChange').call({
        'kind': draft.kind.name,
        'requestId': requestId,
        'brand': draft.brand.trim(),
        'model': draft.model.trim(),
        'color': draft.color.trim(),
        'plate': normalizePlate(draft.plate),
        'year': draft.year,
        'ownsMotorbike': draft.ownsMotorbike,
        'soatExpires': _day(draft.soatExpires),
        'licenseIsB2b': draft.licenseIsB2b,
        'licenseExpires': _day(draft.licenseExpires),
        'helmet': draft.helmet,
      });
    } on FirebaseFunctionsException catch (e) {
      throw RegistrationFailure(functionsMessage(e));
    }
  }

  static String? _day(DateTime? date) => date == null
      ? null
      : '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';

  void dispose() {
    _users?.cancel();
    _driver?.cancel();
    _changes.close();
  }
}

/// The calendar day in Lima of a server date. An expiry is kept as the end
/// of that day in Lima (UTC−5), so the phone's own time zone must not move
/// it to the next day.
DateTime limaDay(Timestamp t) {
  final lima = t.toDate().toUtc().subtract(const Duration(hours: 5));
  return DateTime(lima.year, lima.month, lima.day);
}

/// The driver as `drivers/{uid}` holds them; null before a registration.
MyDriver? myDriverFrom(String uid, Map<String, dynamic>? d) {
  if (d == null || d['name'] is! String) return null;
  DateTime date(Object? value, DateTime fallback) =>
      value is Timestamp ? limaDay(value) : fallback;
  final rating = (d['rating'] as num?)?.toDouble() ?? 0;
  final trips = (d['trips'] as num?)?.toInt() ?? 0;
  final docs = d['docs'] as Map? ?? const {};
  final change = d['pendingChange'] as Map?;
  final kind = DriverChangeKind.fromServer(change?['kind']);
  final status = switch (change?['status']) {
    'in_review' => ChangeStatus.inReview,
    'approved' => ChangeStatus.approved,
    'rejected' => ChangeStatus.rejected,
    _ => null,
  };
  final now = DateTime.now();
  return MyDriver(
    summary: DriverSummary(
      id: uid,
      name: d['name'] as String,
      rank: DriverRank.values.firstWhere(
        (r) => r.label == d['rank'],
        orElse: () => DriverRank.newcomer,
      ),
      rating: rating,
      trips: trips,
      motorbike: [d['brand'], d['model']].whereType<String>().join(' '),
      color: d['color'] as String? ?? '',
      plate: d['plate'] as String? ?? '',
    ),
    documents: DriverDocuments(
      soatExpires: date(d['soatExpires'], now),
      licenseClass: 'B-IIb',
      licenseExpires: date(d['licenseExpires'], now),
      hasRecord: docs.containsKey('background'),
      passengerHelmet: d['helmet'] != false,
      year: (d['year'] as num?)?.toInt() ?? now.year,
    ),
    stats: DriverStats(
      trips: trips,
      rating: rating,
      cancelPercent: (d['cancelPercent'] as num?)?.toInt() ?? 0,
    ),
    change: kind == null || status == null
        ? null
        : DriverChangeRequest(
            kind: kind,
            status: status,
            sentAt: date(change?['submittedAt'], now),
            note: change?['reviewNote'] as String?,
          ),
  );
}
