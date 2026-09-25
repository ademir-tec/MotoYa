import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Marker images in assets/markers, made from the owner's icons. Each map
/// image has its point (the tip of the pin) at the center, so every map
/// anchors them the same way.
enum MapMarker {
  /// A nearby free motorbike, drawn semi-transparent.
  helmet('assets/markers/helmet.png', 34),

  /// The motorbike of the trip.
  moto('assets/markers/moto.png', 50),

  /// The pickup point.
  pickup('assets/markers/pickup.png', 84),

  /// The destination.
  destination('assets/markers/destination.png', 66);

  const MapMarker(this.asset, this.size);

  final String asset;

  /// Width on screen, in logical pixels, of the whole image.
  final double size;

  /// How opaque nearby motorbikes look, so they read as "available".
  static const nearbyOpacity = 0.75;
}

/// Small versions of the pickup and destination icons for lists and rows.
const pickupIconAsset = 'assets/markers/pickup_icon.png';
const destinationIconAsset = 'assets/markers/destination_icon.png';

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
