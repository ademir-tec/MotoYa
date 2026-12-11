import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:motoya/domain/shared/photo_picker.dart';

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
