import 'dart:async';
import 'dart:typed_data';

import 'package:motoya/domain/features/driver/driver_profile.dart';
import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/domain/shared/format.dart';

/// What an approved driver can change after the registration (RF-C25).
/// Name and DNI only support changes.
enum DriverChangeKind {
  motorbike(
    'Cambié de moto',
    'Marca, modelo, placa, tarjeta de propiedad y su SOAT',
    [DocKind.motorbike, DocKind.tiv, DocKind.soat],
  ),
  color('Pinté mi moto', 'El nuevo color, con una foto de la moto', [
    DocKind.motorbike,
  ]),
  soat('Renové mi SOAT', 'La foto del SOAT nuevo y su vencimiento', [
    DocKind.soat,
  ]),
  license(
    'Renové mi licencia',
    'La foto de la licencia nueva y su vencimiento',
    [DocKind.license],
  ),
  helmet(
    'Casco para el pasajero',
    'Si ahora llevas o ya no llevas un casco para él',
    [],
  ),
  paymentQr('Mi QR de Yape o Plin', 'El QR con el que te pagan', [
    DocKind.paymentQr,
  ]);

  const DriverChangeKind(this.label, this.hint, this.photos);

  final String label;
  final String hint;

  /// Photos taken again for this change.
  final List<DocKind> photos;

  static DriverChangeKind? fromServer(Object? name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// Where support's decision on the change is.
enum ChangeStatus { inReview, approved, rejected }

/// The latest change the driver sent (RF-C25).
class DriverChangeRequest {
  const DriverChangeRequest({
    required this.kind,
    required this.status,
    required this.sentAt,
    this.note,
  });

  final DriverChangeKind kind;
  final ChangeStatus status;
  final DateTime sentAt;

  /// Why support rejected it.
  final String? note;
}

/// The approved driver as the app shows them to themselves: the data
/// passengers see, the documents with their expiry dates, the numbers of
/// the rank, and the change waiting for support, if any.
class MyDriver {
  const MyDriver({
    required this.summary,
    required this.documents,
    required this.stats,
    this.change,
  });

  final DriverSummary summary;
  final DriverDocuments documents;
  final DriverStats stats;
  final DriverChangeRequest? change;

  bool get changeInReview => change?.status == ChangeStatus.inReview;

  MyDriver copyWith({
    DriverSummary? summary,
    DriverDocuments? documents,
    DriverChangeRequest? change,
  }) => MyDriver(
    summary: summary ?? this.summary,
    documents: documents ?? this.documents,
    stats: stats,
    change: change ?? this.change,
  );
}

/// What the driver fills in to change their data.
class DriverChangeDraft {
  const DriverChangeDraft({
    required this.kind,
    this.brand = '',
    this.model = '',
    this.color = '',
    this.plate = '',
    this.year,
    this.ownsMotorbike = false,
    this.soatExpires,
    this.licenseIsB2b = false,
    this.licenseExpires,
    this.helmet,
    this.photos = const {},
  });

  final DriverChangeKind kind;
  final String brand;
  final String model;
  final String color;
  final String plate;
  final int? year;
  final bool ownsMotorbike;
  final DateTime? soatExpires;
  final bool licenseIsB2b;
  final DateTime? licenseExpires;

  /// The new answer about the passenger helmet.
  final bool? helmet;
  final Map<DocKind, Uint8List> photos;

  DriverChangeDraft copyWith({
    String? brand,
    String? model,
    String? color,
    String? plate,
    int? year,
    bool clearYear = false,
    bool? ownsMotorbike,
    DateTime? soatExpires,
    bool? licenseIsB2b,
    DateTime? licenseExpires,
    bool? helmet,
    Map<DocKind, Uint8List>? photos,
  }) => DriverChangeDraft(
    kind: kind,
    brand: brand ?? this.brand,
    model: model ?? this.model,
    color: color ?? this.color,
    plate: plate ?? this.plate,
    year: clearYear ? null : year ?? this.year,
    ownsMotorbike: ownsMotorbike ?? this.ownsMotorbike,
    soatExpires: soatExpires ?? this.soatExpires,
    licenseIsB2b: licenseIsB2b ?? this.licenseIsB2b,
    licenseExpires: licenseExpires ?? this.licenseExpires,
    helmet: helmet ?? this.helmet,
    photos: photos ?? this.photos,
  );

  DriverChangeDraft withPhoto(DocKind kind, Uint8List bytes) =>
      copyWith(photos: {...photos, kind: bytes});
}

/// RN-21: an expired SOAT or licence stops the trips until support
/// approves the new one (RF-C25). Null when both are valid.
String? expiredDocument(MyDriver me, DateTime now) {
  final docs = me.documents;
  // Valid through the whole day it expires.
  final today = DateTime(now.year, now.month, now.day);
  if (docs.soatExpires.isBefore(today)) {
    return 'Tu SOAT venció el ${formatDate(docs.soatExpires)}';
  }
  if (docs.licenseExpires.isBefore(today)) {
    return 'Tu licencia venció el ${formatDate(docs.licenseExpires)}';
  }
  return null;
}

/// What is missing or wrong in [d], with the registration's own checks;
/// empty when it can go. Keys are field names, or [DocKind.name].
Map<String, String> validateChange(
  DriverChangeDraft d,
  MyDriver me,
  DateTime now,
) {
  final errors = <String, String>{
    for (final kind in d.kind.photos)
      if (!d.photos.containsKey(kind)) kind.name: 'Falta esta foto',
  };
  switch (d.kind) {
    case DriverChangeKind.motorbike:
      if (d.brand.trim().isEmpty) errors['brand'] = 'Escribe la marca';
      if (d.model.trim().isEmpty) errors['model'] = 'Escribe el modelo';
      if (d.color.trim().isEmpty) errors['color'] = 'Escribe el color';
      if (validatePlate(d.plate) case final e?) errors['plate'] = e;
      if (validateYear(d.year, now) case final e?) errors['year'] = e;
      if (!d.ownsMotorbike) {
        errors['ownsMotorbike'] =
            'Por ahora solo se aceptan motos a nombre del conductor';
      }
      if (validateExpiry(d.soatExpires, now, 'el SOAT') case final e?) {
        errors['soatExpires'] = e;
      }
    case DriverChangeKind.color:
      if (d.color.trim().isEmpty) errors['color'] = 'Escribe el color';
    case DriverChangeKind.soat:
      if (validateExpiry(d.soatExpires, now, 'el SOAT') case final e?) {
        errors['soatExpires'] = e;
      }
    case DriverChangeKind.license:
      if (!d.licenseIsB2b) {
        errors['licenseIsB2b'] =
            'Para moto lineal con pasajero se necesita la clase B-IIb';
      }
      if (validateExpiry(d.licenseExpires, now, 'la licencia') case final e?) {
        errors['licenseExpires'] = e;
      }
    case DriverChangeKind.helmet:
      if (d.helmet == null || d.helmet == me.documents.passengerHelmet) {
        errors['helmet'] = 'Tus datos ya dicen eso';
      }
    case DriverChangeKind.paymentQr:
      break;
  }
  return errors;
}

/// The driver's own data, from their approved registration. Changes go to
/// support and apply only when approved (RF-C25).
abstract interface class MyDriverService {
  MyDriver? get current;
  Stream<MyDriver?> watch();

  /// Sends [draft] to support; the approved data stays in use meanwhile.
  Future<void> requestChange(DriverChangeDraft draft);
}

/// The approved driver of the simulation.
MyDriver demoDriver() => MyDriver(
  summary: fakeMe,
  documents: DriverDocuments(
    soatExpires: DateTime(2027, 1, 15),
    licenseClass: 'B-IIb',
    licenseExpires: DateTime(2029, 6, 30),
    hasRecord: true,
    passengerHelmet: true,
    year: 2022,
  ),
  stats: const DriverStats(trips: 85, rating: 4.7, cancelPercent: 8),
);
