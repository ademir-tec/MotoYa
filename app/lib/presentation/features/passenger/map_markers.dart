import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';

/// The marker as PNG bytes sized for the screen's density.

Future<Uint8List> markerPng(MapMarker marker, double pixelRatio) async {
  final data = await rootBundle.load(marker.asset);

  final codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(),

    targetWidth: (marker.size * pixelRatio).round(),
  );

  final frame = await codec.getNextFrame();

  final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);

  return bytes!.buffer.asUint8List();
}
