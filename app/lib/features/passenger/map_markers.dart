import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Marker images in assets/markers, made from the owner's icons. Each map
/// image has its point (the tip of the pin) at the center, so every map
/// anchors them the same way.
enum MapMarker {
  /// A nearby free motorbike: a red motorbike, drawn semi-transparent.
  nearby('assets/markers/moto.png', 34),

  /// Where the trip is: an orange helmet with a white border.
  rider('assets/markers/rider.png', 34),

  /// The pickup point: an orange pin.
  pickup('assets/markers/pin.png', 50),

  /// The destination: the same orange pin.
  destination('assets/markers/pin.png', 50);

  const MapMarker(this.asset, this.size);

  final String asset;

  /// Width on screen, in logical pixels, of the whole image.
  final double size;

  /// How opaque nearby motorbikes look, so they read as "available".
  static const nearbyOpacity = 0.75;
}

/// Small version of the pin for lists and rows.
const pinIconAsset = 'assets/markers/pin_icon.png';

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
