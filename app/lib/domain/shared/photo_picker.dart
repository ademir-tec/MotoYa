import 'dart:typed_data';

enum PhotoSource { camera, gallery }

/// Takes or picks one photo, already shrunk for upload. Null when the
/// person cancels. Tests replace it.
typedef PhotoPicker = Future<Uint8List?> Function(
  PhotoSource source, {
  bool front,
});
