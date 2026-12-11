import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/shared/photo_picker.dart';
import 'package:motoya/domain/shared/photo_picker.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// Asks whether to use the camera or the gallery, then gets the photo.
/// With [cameraOnly] (the selfie) it opens the front camera directly.
Future<Uint8List?> pickPhoto(
  BuildContext context,
  WidgetRef ref, {
  bool cameraOnly = false,
}) async {
  final picker = ref.read(photoPickerProvider);
  if (cameraOnly) return picker(PhotoSource.camera, front: true);
  final source = await showModalBottomSheet<PhotoSource>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar foto'),
              onTap: () => Navigator.pop(context, PhotoSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.pop(context, PhotoSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
  if (source == null) return null;
  return picker(source);
}
