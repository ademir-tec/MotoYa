import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Picks the Yape or Plin voucher from the gallery. Tests replace it.

final voucherPickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,

      maxWidth: 1600,

      imageQuality: 80,
    );

    return file?.readAsBytes();
  },
);
