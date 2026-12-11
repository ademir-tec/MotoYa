import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// One photo to take: a thumbnail once taken, with a hint before. Used by
/// the registration and by a change of data (RF-C01 to RF-C03, RF-C25).
class DocPhotoTile extends StatelessWidget {
  const DocPhotoTile({
    super.key,
    required this.kind,
    required this.bytes,
    required this.onTap,
    this.error,
  });

  final DocKind kind;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bytes = this.bytes;
    final error = this.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: error != null
                    ? AppColors.sos
                    : bytes != null
                    ? AppColors.positive
                    : AppColors.border,
                width: error != null || bytes != null ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 52,
                    height: 52,
                    color: AppColors.surfaceAlt,
                    child: bytes == null
                        ? Icon(
                            kind == DocKind.selfie
                                ? Icons.face_outlined
                                : Icons.add_a_photo_outlined,
                            color: AppColors.action,
                          )
                        : Image.memory(bytes, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kind.label, style: text.titleSmall),
                      Text(
                        error ??
                            (bytes == null ? kind.hint : 'Toca para cambiarla'),
                        style: text.bodySmall?.copyWith(
                          color: error != null ? AppColors.sos : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  bytes == null ? Icons.chevron_right : Icons.check_circle,
                  color: bytes == null
                      ? AppColors.textMuted
                      : AppColors.positive,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The expiry date of a document, picked from a calendar.
class ExpiryField extends StatelessWidget {
  const ExpiryField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.error,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          suffixIcon: const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(value == null ? 'Elegir fecha' : formatDate(value)),
      ),
    );
  }
}

/// The calendar for an expiry date: from last year to twelve years ahead.
Future<DateTime?> pickExpiryDate(BuildContext context, DateTime? current) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current ?? now,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 12),
    helpText: 'Fecha de vencimiento',
  );
}
