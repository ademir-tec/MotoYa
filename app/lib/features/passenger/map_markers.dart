import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Motorbikes show on the map as a helmet, not a dot. Drawn from the
/// Material "sports_motorsports" icon with a white outline so it reads on
/// any street color. Swap for a designed PNG later without touching the map.
Future<ui.Image> _drawHelmet(Color color, double sizePx) async {
  const icon = Icons.sports_motorsports;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  TextPainter glyph(Paint foreground) => TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: sizePx * 0.84,
        foreground: foreground,
      ),
    ),
  )..layout();

  final outline = glyph(
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sizePx * 0.1
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white,
  );
  final fill = glyph(Paint()..color = color);
  final offset = Offset((sizePx - fill.width) / 2, (sizePx - fill.height) / 2);
  outline.paint(canvas, offset);
  fill.paint(canvas, offset);
  return recorder.endRecording().toImage(sizePx.ceil(), sizePx.ceil());
}

/// PNG bytes for `MapLibreMapController.addImage`.
Future<Uint8List> helmetPng(Color color, double sizePx) async {
  final image = await _drawHelmet(color, sizePx);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}
