import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/features/legal/legal_screen.dart';

/// The registration on the server. The photos go to Storage, each into the
/// driver's own folder (nobody reads them from a phone; support sees them
/// through the panel, which records who looked); the data goes to
/// `submitDriverApplication`, which checks everything again. The status
/// comes from `drivers/{uid}`, which only the driver and support read.
class FirebaseDriverRegistrationService implements DriverRegistrationService {
  FirebaseDriverRegistrationService({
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

  final _changes = StreamController<RegistrationStatus?>.broadcast();
  StreamSubscription<User?>? _users;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _driver;
  RegistrationStatus? _status;

  @override
  RegistrationStatus? get current => _status;

  @override
  Stream<RegistrationStatus?> watch() => _changes.stream;

  void _follow(User? user) {
    _driver?.cancel();
    _driver = null;
    if (user == null) return _set(null);
    _driver = _db
        .doc('drivers/${user.uid}')
        .snapshots()
        .listen((doc) => _set(statusFromDriver(doc.data())), onError: (_) {});
  }

  void _set(RegistrationStatus? status) {
    _status = status;
    if (!_changes.isClosed) _changes.add(status);
  }

  @override
  Future<void> submit(DriverApplication application) async {
    await _upload(application, application.photos.keys);
    await _call('submitDriverApplication', {
      'fullName': application.fullName.trim(),
      'dni': application.dni.trim(),
      'brand': application.brand.trim(),
      'model': application.model.trim(),
      'color': application.color.trim(),
      'plate': normalizePlate(application.plate),
      'year': application.year,
      'passengerHelmet': application.passengerHelmet,
      'ownsMotorbike': application.ownsMotorbike,
      'licenseIsB2b': application.licenseIsB2b,
      'acceptedTerms': application.acceptedTerms,
      'licenseExpires': _day(application.licenseExpires),
      'soatExpires': _day(application.soatExpires),
      'termsVersion': legalVersion,
    });
  }

  /// RF-C05: only the photos support observed, taken again.
  @override
  Future<void> resubmit(DriverApplication application) async {
    final observed = _status?.notes.keys.toSet() ?? const <DocKind>{};
    await _upload(
      application,
      application.photos.keys.where(observed.contains),
    );
    await _call('resubmitDriverDocuments', const {});
  }

  Future<void> _upload(DriverApplication a, Iterable<DocKind> kinds) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegistrationFailure('Inicia sesión para enviar tu registro');
    }
    for (final kind in kinds) {
      try {
        await _storage
            .ref('drivers/$uid/${kind.serverName}.jpg')
            .putData(
              a.photos[kind]!,
              SettableMetadata(contentType: 'image/jpeg'),
            );
      } on FirebaseException {
        throw RegistrationFailure(
          'No se pudo subir la foto "${kind.label}". Revisa tu internet e '
          'inténtalo de nuevo',
        );
      }
    }
  }

  Future<void> _call(String name, Map<String, Object?> data) async {
    try {
      await _functions.httpsCallable(name).call(data);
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

/// The review as the driver sees it, from `drivers/{uid}`. Null before
/// sending anything.
RegistrationStatus? statusFromDriver(Map<String, dynamic>? data) {
  final state = switch (data?['status']) {
    'in_review' => ReviewState.inReview,
    'observed' => ReviewState.observed,
    'approved' => ReviewState.approved,
    'rejected' || 'suspended' => ReviewState.rejected,
    _ => null,
  };
  if (data == null || state == null) return null;
  final sent =
      (data['resubmittedAt'] ?? data['submittedAt']) as Timestamp? ??
      Timestamp.now();
  final note = data['reviewNote'] as String?;
  return RegistrationStatus(
    state: state,
    sentAt: sent.toDate(),
    notes: {
      if (state == ReviewState.observed)
        for (final name in (data['observedDocs'] as List? ?? const []))
          ?DocKind.fromServer(name as String):
              note ?? 'Vuelve a tomar esta foto',
    },
    reason: data['status'] == 'suspended'
        ? 'Tu cuenta de conductor está suspendida. Escribe a soporte'
        : state == ReviewState.rejected
        ? note
        : null,
  );
}
