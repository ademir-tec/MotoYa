import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Every photo the registration asks for (RF-C01 to RF-C03).
enum DocKind {
  selfie('Selfie', 'Será tu foto de perfil verificada'),
  dniFront('DNI, frente', 'Que se lean tus datos'),
  dniBack('DNI, reverso', 'Foto completa, sin reflejos'),
  license('Licencia de conducir', 'Clase B, categoría II-b'),
  soat('SOAT', 'Vigente'),
  tiv('Tarjeta de propiedad (TIV)', 'A tu nombre'),
  record('Certificado de antecedentes', 'Opcional; ayuda a que confíen en ti'),
  motorbike('Foto de tu moto', 'Con la placa visible'),
  paymentQr('QR de Yape o Plin', 'Opcional; para que te paguen el viaje');

  const DocKind(this.label, this.hint);

  final String label;
  final String hint;

  bool get optional => this == DocKind.record || this == DocKind.paymentQr;
}

/// The registration the driver fills in, step by step. It stays on the
/// phone until sent; the photos go to Storage when Firebase is connected.
class DriverApplication {
  const DriverApplication({
    this.fullName = '',
    this.dni = '',
    this.brand = '',
    this.model = '',
    this.color = '',
    this.plate = '',
    this.year,
    this.passengerHelmet = true,
    this.ownsMotorbike = false,
    this.licenseIsB2b = false,
    this.licenseExpires,
    this.soatExpires,
    this.photos = const {},
    this.acceptedTerms = false,
  });

  final String fullName;
  final String dni;
  final String brand;
  final String model;
  final String color;
  final String plate;
  final int? year;

  /// Carries a helmet for the passenger (RF-C02).
  final bool passengerHelmet;

  /// RN-20: the TIV is in the driver's name.
  final bool ownsMotorbike;
  final bool licenseIsB2b;
  final DateTime? licenseExpires;
  final DateTime? soatExpires;
  final Map<DocKind, Uint8List> photos;

  /// Terms and privacy policy (Ley 29733).
  final bool acceptedTerms;

  DriverApplication copyWith({
    String? fullName,
    String? dni,
    String? brand,
    String? model,
    String? color,
    String? plate,
    int? year,
    bool clearYear = false,
    bool? passengerHelmet,
    bool? ownsMotorbike,
    bool? licenseIsB2b,
    DateTime? licenseExpires,
    DateTime? soatExpires,
    Map<DocKind, Uint8List>? photos,
    bool? acceptedTerms,
  }) => DriverApplication(
    fullName: fullName ?? this.fullName,
    dni: dni ?? this.dni,
    brand: brand ?? this.brand,
    model: model ?? this.model,
    color: color ?? this.color,
    plate: plate ?? this.plate,
    year: clearYear ? null : year ?? this.year,
    passengerHelmet: passengerHelmet ?? this.passengerHelmet,
    ownsMotorbike: ownsMotorbike ?? this.ownsMotorbike,
    licenseIsB2b: licenseIsB2b ?? this.licenseIsB2b,
    licenseExpires: licenseExpires ?? this.licenseExpires,
    soatExpires: soatExpires ?? this.soatExpires,
    photos: photos ?? this.photos,
    acceptedTerms: acceptedTerms ?? this.acceptedTerms,
  );

  DriverApplication withPhoto(DocKind kind, Uint8List bytes) =>
      copyWith(photos: {...photos, kind: bytes});
}

/// The five steps of the form, in order.
enum RegistrationStep {
  personal('Tus datos'),
  motorbike('Tu moto'),
  documents('Documentos'),
  payment('Cobros por Yape o Plin'),
  review('Revisar y enviar');

  const RegistrationStep(this.title);
  final String title;
}

/// "Juan Carlos Quispe Huamán": two words or more, letters only.
String? validateFullName(String raw) {
  final name = raw.trim();
  if (name.split(RegExp(r'\s+')).length < 2) {
    return 'Escribe tu nombre y apellidos como en tu DNI';
  }
  if (!RegExp(r"^[\p{L} '-]+$", unicode: true).hasMatch(name)) {
    return 'Usa solo letras';
  }
  return null;
}

String? validateDni(String raw) =>
    RegExp(r'^\d{8}$').hasMatch(raw.trim()) ? null : 'El DNI tiene 8 dígitos';

/// Peruvian motorbike plates: "1234-5A" today, "AB-1234" on older ones.
String normalizePlate(String raw) =>
    raw.trim().toUpperCase().replaceAll(RegExp(r'\s'), '');

String? validatePlate(String raw) {
  final plate = normalizePlate(raw);
  return RegExp(r'^[A-Z0-9]{1,4}-?[A-Z0-9]{2,4}$').hasMatch(plate) &&
          plate.replaceAll('-', '').length >= 5
      ? null
      : 'Escribe la placa como figura en la moto, por ejemplo 1234-5A';
}

String? validateYear(int? year, DateTime now) {
  if (year == null) return 'Escribe el año de la moto';
  if (year < 1990 || year > now.year + 1) return 'Revisa el año';
  return null;
}

/// RN-21: the document must still be valid.
String? validateExpiry(DateTime? date, DateTime now, String what) {
  if (date == null) return 'Elige la fecha de vencimiento de $what';
  final today = DateTime(now.year, now.month, now.day);
  return date.isBefore(today) ? '$what está vencido' : null;
}

/// What is missing or wrong in [step]; empty when it can move on. Keys
/// are field names, or [DocKind.name] for photos.
Map<String, String> validateStep(
  RegistrationStep step,
  DriverApplication a,
  DateTime now,
) {
  final errors = <String, String>{};
  void photo(DocKind kind) {
    if (!a.photos.containsKey(kind)) errors[kind.name] = 'Falta esta foto';
  }

  switch (step) {
    case RegistrationStep.personal:
      if (validateFullName(a.fullName) case final e?) errors['fullName'] = e;
      if (validateDni(a.dni) case final e?) errors['dni'] = e;
      photo(DocKind.selfie);
    case RegistrationStep.motorbike:
      if (a.brand.trim().isEmpty) errors['brand'] = 'Escribe la marca';
      if (a.model.trim().isEmpty) errors['model'] = 'Escribe el modelo';
      if (a.color.trim().isEmpty) errors['color'] = 'Escribe el color';
      if (validatePlate(a.plate) case final e?) errors['plate'] = e;
      if (validateYear(a.year, now) case final e?) errors['year'] = e;
      photo(DocKind.motorbike);
      if (!a.ownsMotorbike) {
        errors['ownsMotorbike'] =
            'Por ahora solo se aceptan motos a nombre del conductor';
      }
    case RegistrationStep.documents:
      photo(DocKind.dniFront);
      photo(DocKind.dniBack);
      photo(DocKind.license);
      photo(DocKind.soat);
      photo(DocKind.tiv);
      if (!a.licenseIsB2b) {
        errors['licenseIsB2b'] =
            'Para moto lineal con pasajero se necesita la clase B-IIb';
      }
      if (validateExpiry(a.licenseExpires, now, 'la licencia') case final e?) {
        errors['licenseExpires'] = e;
      }
      if (validateExpiry(a.soatExpires, now, 'el SOAT') case final e?) {
        errors['soatExpires'] = e;
      }
    case RegistrationStep.payment:
      break;
    case RegistrationStep.review:
      if (!a.acceptedTerms) {
        errors['acceptedTerms'] = 'Acepta los términos para enviar';
      }
  }
  return errors;
}

/// The draft while the driver fills the form.
class DriverApplicationController extends Notifier<DriverApplication> {
  @override
  DriverApplication build() => const DriverApplication();

  void update(DriverApplication Function(DriverApplication) change) =>
      state = change(state);

  void setPhoto(DocKind kind, Uint8List bytes) =>
      state = state.withPhoto(kind, bytes);
}

final driverApplicationProvider =
    NotifierProvider<DriverApplicationController, DriverApplication>(
      DriverApplicationController.new,
    );

/// RF-C04: where support's review is.
enum ReviewState {
  inReview('En revisión'),
  observed('Observado'),
  approved('Aprobado'),
  rejected('Rechazado');

  const ReviewState(this.label);
  final String label;
}

class RegistrationStatus {
  const RegistrationStatus({
    required this.state,
    required this.sentAt,
    this.notes = const {},
    this.reason,
  });

  final ReviewState state;
  final DateTime sentAt;

  /// What support asks to fix, per document (RF-C05).
  final Map<DocKind, String> notes;

  /// Why it was rejected.
  final String? reason;
}

/// Sends the registration and follows support's review. A Cloud Function
/// stores it and support decides in the panel (CU-10).
abstract interface class DriverRegistrationService {
  RegistrationStatus? get current;
  Stream<RegistrationStatus?> watch();
  Future<void> submit(DriverApplication application);

  /// RF-C05: only the documents support observed go again.
  Future<void> resubmit(DriverApplication application);
}

/// Stands in for the server. In demo mode the status screen has buttons
/// to play support's answer.
class FakeDriverRegistrationService implements DriverRegistrationService {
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

  void debugApprove() => _answer(ReviewState.approved);

  void debugObserve() => _answer(
    ReviewState.observed,
    notes: const {
      DocKind.soat: 'La foto del SOAT está borrosa; tómala de nuevo',
    },
  );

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

final driverRegistrationServiceProvider = Provider<DriverRegistrationService>((
  ref,
) {
  final service = FakeDriverRegistrationService();
  ref.onDispose(service.dispose);
  return service;
});

class RegistrationStatusController extends Notifier<RegistrationStatus?> {
  @override
  RegistrationStatus? build() {
    final service = ref.watch(driverRegistrationServiceProvider);
    final subscription = service.watch().listen((s) => state = s);
    ref.onDispose(subscription.cancel);
    return service.current;
  }
}

final registrationStatusProvider =
    NotifierProvider<RegistrationStatusController, RegistrationStatus?>(
      RegistrationStatusController.new,
    );
