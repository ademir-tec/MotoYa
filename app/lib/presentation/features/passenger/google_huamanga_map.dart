import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:motoya/presentation/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/passenger/huamanga_map.dart';

/// [HuamangaMap] drawn with the Google Maps SDK: the same pickup,

/// destination, route, search radius, motorbikes and camera rules as the

/// MapLibre version.

class GoogleHuamangaMap extends StatefulWidget {
  const GoogleHuamangaMap({super.key, required this.config});

  final HuamangaMap config;

  @override
  State<GoogleHuamangaMap> createState() => _GoogleHuamangaMapState();
}

class _GoogleHuamangaMapState extends State<GoogleHuamangaMap> {
  GoogleMapController? _controller;

  /// Filled in once the images load; markers wait for them.

  Map<MapMarker, BitmapDescriptor> _icons = const {};

  /// Which way the trip's motorbike faces.

  final _moverHeading = HeadingTracker();

  HuamangaMap get _w => widget.config;

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  @override
  void initState() {
    super.initState();

    final mover = _w.mover;

    if (mover != null) _moverHeading.update(mover);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _loadIcons(MediaQuery.devicePixelRatioOf(context));
  }

  Future<void> _loadIcons(double pixelRatio) async {
    final icons = {
      for (final marker in MapMarker.values)
        marker: BitmapDescriptor.bytes(
          await markerPng(marker, pixelRatio),

          width: marker.size,
        ),
    };

    if (mounted) setState(() => _icons = icons);
  }

  @override
  void didUpdateWidget(GoogleHuamangaMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    final old = oldWidget.config;

    final mover = _w.mover;

    if (mover != null) _moverHeading.update(mover);

    final moved = _w.follow != null
        ? old.follow != _w.follow
        : !listEquals(old.frame, _w.frame) ||
              old.pickup != _w.pickup ||
              old.destination != _w.destination;

    if (moved) _fitCamera();
  }

  Future<void> _fitCamera() async {
    final c = _controller;

    if (c == null) return;

    final follow = _w.follow;

    if (follow != null) {
      await c.animateCamera(CameraUpdate.newLatLngZoom(_ll(follow), 17));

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

        56,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destination = _w.destination;

    final mover = _w.mover;

    final radiusKm = _w.radiusKm;

    const center = Offset(0.5, 0.5);

    return GoogleMap(
      initialCameraPosition: CameraPosition(target: _ll(_w.pickup), zoom: 14),

      // The header buttons cover the top of the map.
      padding: const EdgeInsets.only(top: 96),

      myLocationButtonEnabled: false,

      zoomControlsEnabled: false,

      mapToolbarEnabled: false,

      compassEnabled: false,

      rotateGesturesEnabled: false,

      tiltGesturesEnabled: false,

      onMapCreated: (controller) {
        _controller = controller;

        _fitCamera();
      },

      circles: {
        if (radiusKm != null)
          Circle(
            circleId: const CircleId('radius'),

            center: _ll(_w.pickup),

            radius: radiusKm * 1000,

            fillColor: AppColors.action.withValues(alpha: 0.10),

            strokeColor: AppColors.action,

            strokeWidth: 1,
          ),
      },

      polylines: {
        if (_w.route.length > 1)
          Polyline(
            polylineId: const PolylineId('route'),

            points: _w.route.map(_ll).toList(),

            color: AppColors.action,

            width: 5,

            jointType: JointType.round,
          ),
      },

      markers: {
        if (_icons.isNotEmpty) ...{
          for (final (i, d) in _w.drivers.indexed)
            Marker(
              markerId: MarkerId('driver-$i'),

              position: _ll(d.at),

              icon: _icons[MapMarker.nearby]!,

              alpha: MapMarker.nearbyOpacity,

              anchor: center,

              // Flat on the map, so the rotation follows the street.
              flat: true,

              rotation: d.heading,
            ),

          if (destination != null)
            Marker(
              markerId: const MarkerId('destination'),

              position: _ll(destination),

              icon: _icons[MapMarker.destination]!,

              anchor: center,
            ),

          if (_w.showPickup)
            Marker(
              markerId: const MarkerId('pickup'),

              position: _ll(_w.pickup),

              icon: _icons[MapMarker.pickup]!,

              anchor: center,

              zIndexInt: 1,
            ),

          if (mover != null)
            Marker(
              markerId: const MarkerId('mover'),

              position: _ll(mover),

              icon:
                  _icons[_w.moverOnBoard
                      ? MapMarker.onBoard
                      : MapMarker.driver]!,

              anchor: center,

              // The helmet stays upright; the motorbike follows the street.
              flat: !_w.moverOnBoard,

              rotation: _w.moverOnBoard ? 0 : moverHeading(_w, _moverHeading),

              zIndexInt: 2,
            ),
        },
      },
    );
  }
}
