import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../core/map_config.dart';
import '../places/place.dart';
import 'google_huamanga_map.dart';
import 'map_markers.dart';

/// OpenFreeMap: free vector tiles, no API key, commercial use allowed
/// (section 8.1). The style can be replaced with a custom MotoYa style later.
const openFreeMapStyle = 'https://tiles.openfreemap.org/styles/liberty';

/// Widget tests cannot host the native map view; they set this to true.
/// Only tests may change it. Every map widget in the app checks it.
bool debugReplaceMapWithPlaceholder = false;

const _actionHex = '#D9480F';

/// Map of Huamanga with the pickup, destination, route, search radius and
/// nearby drivers. During a trip [mover] is the assigned driver; it moves
/// without redrawing the rest, and the camera keeps showing [frame].
///
/// Drawn by Google Maps when a key is configured (map_config.dart), by
/// MapLibre with OpenFreeMap tiles otherwise.
class HuamangaMap extends StatelessWidget {
  const HuamangaMap({
    super.key,
    required this.pickup,
    this.destination,
    this.route = const [],
    this.drivers = const [],
    this.radiusKm,
    this.mover,
    this.frame,
    this.showMyLocation = false,
    this.follow,
    this.showPickup = true,
  });

  /// Center of the map and of [radiusKm]; its pin shows when [showPickup].
  final GeoPoint pickup;

  /// Off for the driver waiting for requests: the helmet already marks
  /// where they are.
  final bool showPickup;
  final GeoPoint? destination;
  final List<GeoPoint> route;
  final List<GeoPoint> drivers;

  /// Search circle around the pickup; none when null.
  final double? radiusKm;
  final GeoPoint? mover;

  /// Points the camera keeps in view; pickup and destination by default.
  final List<GeoPoint>? frame;

  /// Navigation mode: the camera stays centered on this point, close in,
  /// and [frame] is ignored (RF-C12).
  final GeoPoint? follow;

  /// Shows the phone's position as a blue dot. Only once the location
  /// permission is granted; the map plugin fails without it.
  final bool showMyLocation;

  @override
  Widget build(BuildContext context) {
    if (debugReplaceMapWithPlaceholder) {
      return const ColoredBox(color: Color(0xFFE5E7EB));
    }
    return useGoogleMaps
        ? GoogleHuamangaMap(config: this)
        : _MapLibreHuamangaMap(this);
  }
}

class _MapLibreHuamangaMap extends StatefulWidget {
  const _MapLibreHuamangaMap(this.config);

  final HuamangaMap config;

  @override
  State<_MapLibreHuamangaMap> createState() => _HuamangaMapState();
}

class _HuamangaMapState extends State<_MapLibreHuamangaMap> {
  HuamangaMap get _w => widget.config;

  MapLibreMapController? _controller;
  bool _styleReady = false;
  Symbol? _moverSymbol;
  Line? _routeLine;

  /// Map calls are asynchronous; running them one after another keeps a
  /// fast series of updates from interleaving.
  Future<void> _queue = Future.value();

  void _enqueue(Future<void> Function() job) =>
      _queue = _queue.then((_) => job()).catchError((_) {});

  @override
  void didUpdateWidget(_MapLibreHuamangaMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.config;
    if (!_styleReady) return;
    final sameScene =
        old.pickup == _w.pickup &&
        old.showPickup == _w.showPickup &&
        old.destination == _w.destination &&
        old.radiusKm == _w.radiusKm &&
        listEquals(old.drivers, _w.drivers);
    if (!sameScene) {
      _enqueue(_redraw);
      return;
    }
    // The driver's route shrinks on every position; only the line moves.
    if (!listEquals(old.route, _w.route)) _enqueue(_updateRoute);
    if (old.mover != _w.mover) _enqueue(_moveMover);
    if (_w.follow != null) {
      if (old.follow != _w.follow) _enqueue(_fitCamera);
    } else if (!listEquals(old.frame, _w.frame)) {
      _enqueue(_fitCamera);
    }
  }

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  Future<void> _redraw() async {
    final c = _controller;
    if (c == null) return;
    await c.clearFills();
    await c.clearLines();
    await c.clearCircles();
    await c.clearSymbols();
    _moverSymbol = null;
    _routeLine = null;

    final radiusKm = _w.radiusKm;
    if (radiusKm != null) {
      await c.addFill(
        FillOptions(
          geometry: [_circlePolygon(_w.pickup, radiusKm)],
          fillColor: _actionHex,
          fillOpacity: 0.10,
          fillOutlineColor: _actionHex,
        ),
      );
    }
    if (_w.route.length > 1) {
      _routeLine = await c.addLine(
        LineOptions(
          geometry: _w.route.map(_ll).toList(),
          lineColor: _actionHex,
          lineWidth: 5,
          lineJoin: 'round',
        ),
      );
    }
    for (final d in _w.drivers) {
      await c.addSymbol(
        SymbolOptions(
          geometry: _ll(d),
          iconImage: MapMarker.nearby.name,
          iconOpacity: MapMarker.nearbyOpacity,
        ),
      );
    }
    final destination = _w.destination;
    if (destination != null) {
      await c.addSymbol(
        SymbolOptions(
          geometry: _ll(destination),
          iconImage: MapMarker.destination.name,
        ),
      );
    }
    if (_w.showPickup) {
      await c.addSymbol(
        SymbolOptions(
          geometry: _ll(_w.pickup),
          iconImage: MapMarker.pickup.name,
        ),
      );
    }
    await _moveMover();
    await _fitCamera();
  }

  Future<void> _updateRoute() async {
    final c = _controller;
    final line = _routeLine;
    if (c == null) return;
    if (line == null || _w.route.length < 2) return _redraw();
    await c.updateLine(line, LineOptions(geometry: _w.route.map(_ll).toList()));
  }

  Future<void> _moveMover() async {
    final c = _controller;
    final mover = _w.mover;
    if (c == null) return;
    final symbol = _moverSymbol;
    if (mover == null) {
      if (symbol != null) await c.removeSymbol(symbol);
      _moverSymbol = null;
    } else if (symbol == null) {
      _moverSymbol = await c.addSymbol(
        SymbolOptions(geometry: _ll(mover), iconImage: MapMarker.rider.name),
      );
    } else {
      await c.updateSymbol(symbol, SymbolOptions(geometry: _ll(mover)));
    }
  }

  /// Registers the marker images at the screen's density.
  Future<void> _loadMarkers(double pixelRatio) async {
    final c = _controller;
    if (c == null) return;
    for (final marker in MapMarker.values) {
      await c.addImage(marker.name, await markerPng(marker, pixelRatio));
    }
    // Every motorbike stays visible even when two are close together.
    await c.setSymbolIconAllowOverlap(true);
    await c.setSymbolIconIgnorePlacement(true);
  }

  Future<void> _fitCamera() async {
    final c = _controller!;
    final follow = _w.follow;
    if (follow != null) {
      await c.animateCamera(
        CameraUpdate.newLatLngZoom(_ll(follow), 17),
        duration: const Duration(milliseconds: 250),
      );
      return;
    }
    final points =
        _w.frame ?? [_w.pickup, if (_w.destination != null) _w.destination!];
    if (points.length < 2) {
      await c.animateCamera(CameraUpdate.newLatLngZoom(_ll(points.first), 14));
      return;
    }
    await c.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(
            points.map((p) => p.lat).reduce(math.min),
            points.map((p) => p.lng).reduce(math.min),
          ),
          northeast: LatLng(
            points.map((p) => p.lat).reduce(math.max),
            points.map((p) => p.lng).reduce(math.max),
          ),
        ),
        // The header buttons (logo, avatar, SOS) cover the top of the map.
        left: 48,
        right: 48,
        top: 128,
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
    return MapLibreMap(
      styleString: openFreeMapStyle,
      initialCameraPosition: CameraPosition(target: _ll(_w.pickup), zoom: 14),
      compassEnabled: false,
      myLocationEnabled: _w.showMyLocation,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      attributionButtonPosition: AttributionButtonPosition.topRight,
      // Below the header buttons of every screen that shows this map.
      attributionButtonMargins: const math.Point(12, 124),
      onMapCreated: (controller) => _controller = controller,
      onStyleLoadedCallback: () {
        _styleReady = true;
        final pixelRatio = MediaQuery.devicePixelRatioOf(context);
        _enqueue(() => _loadMarkers(pixelRatio));
        _enqueue(_redraw);
      },
    );
  }
}
