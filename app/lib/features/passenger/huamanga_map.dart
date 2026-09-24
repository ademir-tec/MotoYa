import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../places/place.dart';

/// OpenFreeMap: free vector tiles, no API key, commercial use allowed
/// (section 8.1). The style can be replaced with a custom MotoYa style later.
const _styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

/// Widget tests cannot host the native map view; they set this to true.
@visibleForTesting
bool debugReplaceMapWithPlaceholder = false;

const _actionHex = '#D9480F';
const _positiveHex = '#0E7A62';
const _textHex = '#15171C';

/// Map of Huamanga with the pickup, destination, route, search radius and
/// nearby drivers. Everything is redrawn when the inputs change.
class HuamangaMap extends StatefulWidget {
  const HuamangaMap({
    super.key,
    required this.pickup,
    this.destination,
    this.route = const [],
    this.drivers = const [],
    required this.radiusKm,
  });

  final GeoPoint pickup;
  final GeoPoint? destination;
  final List<GeoPoint> route;
  final List<GeoPoint> drivers;
  final double radiusKm;

  @override
  State<HuamangaMap> createState() => _HuamangaMapState();
}

class _HuamangaMapState extends State<HuamangaMap> {
  MapLibreMapController? _controller;
  bool _styleReady = false;

  @override
  void didUpdateWidget(HuamangaMap old) {
    super.didUpdateWidget(old);
    if (_styleReady) _redraw();
  }

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  Future<void> _redraw() async {
    final c = _controller;
    if (c == null) return;
    await c.clearFills();
    await c.clearLines();
    await c.clearCircles();

    await c.addFill(
      FillOptions(
        geometry: [_circlePolygon(widget.pickup, widget.radiusKm)],
        fillColor: _actionHex,
        fillOpacity: 0.10,
        fillOutlineColor: _actionHex,
      ),
    );
    if (widget.route.length > 1) {
      await c.addLine(
        LineOptions(
          geometry: widget.route.map(_ll).toList(),
          lineColor: _actionHex,
          lineWidth: 5,
          lineJoin: 'round',
        ),
      );
    }
    for (final d in widget.drivers) {
      await c.addCircle(
        CircleOptions(
          geometry: _ll(d),
          circleRadius: 8,
          circleColor: _textHex,
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2.5,
        ),
      );
    }
    await c.addCircle(
      CircleOptions(
        geometry: _ll(widget.pickup),
        circleRadius: 9,
        circleColor: _positiveHex,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
      ),
    );
    final destination = widget.destination;
    if (destination != null) {
      await c.addCircle(
        CircleOptions(
          geometry: _ll(destination),
          circleRadius: 9,
          circleColor: _actionHex,
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
      );
    }
    await _fitCamera();
  }

  Future<void> _fitCamera() async {
    final c = _controller!;
    final destination = widget.destination;
    if (destination == null) {
      await c.animateCamera(CameraUpdate.newLatLngZoom(_ll(widget.pickup), 14));
      return;
    }
    final a = widget.pickup;
    await c.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(
            math.min(a.lat, destination.lat),
            math.min(a.lng, destination.lng),
          ),
          northeast: LatLng(
            math.max(a.lat, destination.lat),
            math.max(a.lng, destination.lng),
          ),
        ),
        left: 48,
        right: 48,
        top: 96,
        bottom: 56,
      ),
    );
  }

  /// A circle drawn as a 64-point polygon; MapLibre has no metric circle.
  List<LatLng> _circlePolygon(GeoPoint center, double radiusKm) {
    const points = 64;
    final latDeg = radiusKm / 110.574;
    final lngDeg = radiusKm / (111.320 * math.cos(center.lat * math.pi / 180));
    return [
      for (var i = 0; i <= points; i++)
        LatLng(
          center.lat + latDeg * math.sin(2 * math.pi * i / points),
          center.lng + lngDeg * math.cos(2 * math.pi * i / points),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (debugReplaceMapWithPlaceholder) {
      return const ColoredBox(color: Color(0xFFE5E7EB));
    }
    return MapLibreMap(
      styleString: _styleUrl,
      initialCameraPosition: CameraPosition(
        target: _ll(widget.pickup),
        zoom: 14,
      ),
      compassEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      attributionButtonPosition: AttributionButtonPosition.topRight,
      attributionButtonMargins: const math.Point(12, 96),
      onMapCreated: (controller) => _controller = controller,
      onStyleLoadedCallback: () {
        _styleReady = true;
        _redraw();
      },
    );
  }
}
