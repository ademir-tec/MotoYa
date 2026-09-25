import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../core/map_config.dart';
import '../../core/theme/app_colors.dart';
import '../passenger/huamanga_map.dart';
import 'place.dart';

/// The map behind the fixed pin of [MapPickScreen]. Google Maps when a key
/// is configured, MapLibre with OpenFreeMap otherwise.
class PickMap extends StatelessWidget {
  const PickMap({
    super.key,
    required this.start,
    required this.showMyLocation,
    required this.onMoveStart,
    required this.onIdle,
    required this.onReady,
  });

  final GeoPoint start;
  final bool showMyLocation;
  final VoidCallback onMoveStart;

  /// The map stopped; the point under the pin.
  final ValueChanged<GeoPoint> onIdle;

  /// Hands over a way to move the camera, for "Ir a mi ubicación".
  final ValueChanged<Future<void> Function(GeoPoint)> onReady;

  @override
  Widget build(BuildContext context) {
    if (debugReplaceMapWithPlaceholder) {
      return const ColoredBox(color: AppColors.border);
    }
    return useGoogleMaps ? _GooglePickMap(this) : _MapLibrePickMap(this);
  }
}

const _pickZoom = 17.0;

class _MapLibrePickMap extends StatefulWidget {
  const _MapLibrePickMap(this.config);

  final PickMap config;

  @override
  State<_MapLibrePickMap> createState() => _MapLibrePickMapState();
}

class _MapLibrePickMapState extends State<_MapLibrePickMap> {
  ml.MapLibreMapController? _controller;

  @override
  Widget build(BuildContext context) {
    final c = widget.config;
    return ml.MapLibreMap(
      styleString: openFreeMapStyle,
      initialCameraPosition: ml.CameraPosition(
        target: ml.LatLng(c.start.lat, c.start.lng),
        zoom: _pickZoom,
      ),
      trackCameraPosition: true,
      compassEnabled: false,
      myLocationEnabled: c.showMyLocation,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      attributionButtonPosition: ml.AttributionButtonPosition.topRight,
      attributionButtonMargins: const math.Point(12, 72),
      onMapCreated: (controller) {
        _controller = controller;
        c.onReady(
          (p) async => controller.animateCamera(
            ml.CameraUpdate.newLatLngZoom(ml.LatLng(p.lat, p.lng), _pickZoom),
          ),
        );
      },
      onCameraMove: (_) => c.onMoveStart(),
      onCameraIdle: () {
        final target = _controller?.cameraPosition?.target;
        if (target != null) {
          c.onIdle(GeoPoint(target.latitude, target.longitude));
        }
      },
    );
  }
}

class _GooglePickMap extends StatefulWidget {
  const _GooglePickMap(this.config);

  final PickMap config;

  @override
  State<_GooglePickMap> createState() => _GooglePickMapState();
}

class _GooglePickMapState extends State<_GooglePickMap> {
  late gmaps.LatLng _target = gmaps.LatLng(
    widget.config.start.lat,
    widget.config.start.lng,
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.config;
    return gmaps.GoogleMap(
      initialCameraPosition: gmaps.CameraPosition(
        target: _target,
        zoom: _pickZoom,
      ),
      myLocationEnabled: c.showMyLocation,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      onMapCreated: (controller) => c.onReady(
        (p) => controller.animateCamera(
          gmaps.CameraUpdate.newLatLngZoom(
            gmaps.LatLng(p.lat, p.lng),
            _pickZoom,
          ),
        ),
      ),
      onCameraMoveStarted: c.onMoveStart,
      onCameraMove: (position) => _target = position.target,
      onCameraIdle: () =>
          c.onIdle(GeoPoint(_target.latitude, _target.longitude)),
    );
  }
}
