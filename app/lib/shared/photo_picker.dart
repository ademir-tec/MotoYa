import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme/app_colors.dart';

enum PhotoSource { camera, gallery }

/// Takes or picks one photo, already shrunk for upload. Null when the
/// person cancels. Tests replace it.
typedef PhotoPicker = Future<Uint8List?> Function(
  PhotoSource source, {
  bool front,
});

final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => (source, {front = false}) async {
    final file = await ImagePicker().pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      preferredCameraDevice: front ? CameraDevice.front : CameraDevice.rear,
      maxWidth: 1600,
      imageQuality: 80,
    );
    return file?.readAsBytes();
  },
);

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
