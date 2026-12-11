import 'package:flutter/material.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// A driver's registration status (RF-C04) and how it shows.

enum DriverStatus {
  inReview('in_review', 'En revisión', AppColors.action),

  observed('observed', 'Observado', Color(0xFFB45309)),

  approved('approved', 'Aprobado', AppColors.positive),

  rejected('rejected', 'Rechazado', AppColors.muted),

  suspended('suspended', 'Suspendido', AppColors.sos);

  const DriverStatus(this.value, this.label, this.color);

  final String value;

  final String label;

  final Color color;

  static DriverStatus parse(Object? value) =>
      values.firstWhere((s) => s.value == value, orElse: () => inReview);

  Widget chip() => StatusChip(label, color: color);
}

enum TopUpStatus {
  pending('pending', 'Pendiente', AppColors.action),

  confirmed('confirmed', 'Confirmada', AppColors.positive),

  rejected('rejected', 'Rechazada', AppColors.muted);

  const TopUpStatus(this.value, this.label, this.color);

  final String value;

  final String label;

  final Color color;

  static TopUpStatus parse(Object? value) =>
      values.firstWhere((s) => s.value == value, orElse: () => pending);

  Widget chip() => StatusChip(label, color: color);
}

/// The data a change can touch, with its name in the panel.

const driverChangeFields = {
  'brand': 'Marca',

  'model': 'Modelo',

  'year': 'Año',

  'color': 'Color',

  'plate': 'Placa',

  'helmet': 'Casco para el pasajero',

  'soatExpires': 'SOAT vence',

  'licenseExpires': 'Licencia vence',
};

Widget accountStatusChip(Object? status, {bool permanent = false}) =>
    status != 'suspended'
    ? const StatusChip('Activo', color: AppColors.positive)
    : permanent
    ? const StatusChip('Baneado', color: AppColors.sos)
    : const StatusChip('Suspendido', color: Color(0xFFB45309));
