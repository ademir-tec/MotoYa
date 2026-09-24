import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../core/theme/app_colors.dart';
import '../passenger/huamanga_map.dart';
import 'geocoding_service.dart';
import 'location_service.dart';
import 'place.dart';

/// RN-27: the passenger moves the map under a fixed pin; when it stops, the
/// address of that point shows up. Pops with the chosen [Place].
class MapPickScreen extends ConsumerStatefulWidget {
  const MapPickScreen({
    super.key,
    required this.start,
    required this.forPickup,
  });

  final GeoPoint start;
  final bool forPickup;

  @override
  ConsumerState<MapPickScreen> createState() => _MapPickScreenState();
}

class _MapPickScreenState extends ConsumerState<MapPickScreen> {
  MapLibreMapController? _controller;
  late GeoPoint _center = widget.start;
  Place? _place;
  bool _moving = false;
  bool _showMyLocation = false;

  /// Only the answer for the latest pin position counts.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _lookUp();
  }

  Future<void> _lookUp() async {
    final request = ++_request;
    final point = _center;
    if (!inServiceArea(point)) return;
    final place = await ref.read(geocodingServiceProvider).reverse(point);
    if (!mounted || request != _request) return;
    setState(() => _place = place);
  }

  void _onMove(CameraPosition _) {
    if (_moving) return;
    setState(() {
      _moving = true;
      _place = null;
    });
  }

  Future<void> _goToMyLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    LocationResult result;
    try {
      result = await ref.read(locationServiceProvider).current();
    } on Exception {
      result = (point: null, problem: LocationProblem.serviceOff);
    }
    final point = result.point;
    if (point == null) {
      messenger.showSnackBar(SnackBar(content: Text(result.problem!.message)));
      return;
    }
    if (mounted) setState(() => _showMyLocation = true);
    await _controller?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(point.lat, point.lng), 17),
    );
  }

  void _onIdle() {
    final target = _controller?.cameraPosition?.target;
    if (target != null) _center = GeoPoint(target.latitude, target.longitude);
    setState(() => _moving = false);
    _lookUp();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pinColor = widget.forPickup ? AppColors.positive : AppColors.action;
    final outside = !inServiceArea(_center);
    final place = _place;
    final ready = place != null && !_moving && !outside;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.forPickup
              ? 'Punto de recojo en el mapa'
              : 'Destino en el mapa',
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (debugReplaceMapWithPlaceholder)
                  const ColoredBox(color: AppColors.border)
                else
                  MapLibreMap(
                    styleString: openFreeMapStyle,
                    initialCameraPosition: CameraPosition(
                      target: LatLng(widget.start.lat, widget.start.lng),
                      zoom: 16.5,
                    ),
                    trackCameraPosition: true,
                    compassEnabled: false,
                    myLocationEnabled: _showMyLocation,
                    rotateGesturesEnabled: false,
                    tiltGesturesEnabled: false,
                    attributionButtonPosition:
                        AttributionButtonPosition.topRight,
                    attributionButtonMargins: const math.Point(12, 12),
                    onMapCreated: (c) => _controller = c,
                    onCameraMove: _onMove,
                    onCameraIdle: _onIdle,
                  ),
                // The pin's tip marks the center of the map.
                IgnorePointer(
                  child: Center(
                    child: Transform.translate(
                      offset: const Offset(0, -22),
                      child: Icon(
                        Icons.location_on,
                        size: 48,
                        color: pinColor,
                        shadows: const [
                          Shadow(color: Color(0x55000000), blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: FloatingActionButton.small(
                    heroTag: null,
                    tooltip: 'Ir a mi ubicación',
                    backgroundColor: AppColors.surface,
                    foregroundColor: AppColors.positive,
                    onPressed: _goToMyLocation,
                    child: const Icon(Icons.my_location),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [
                          BoxShadow(color: Color(0x22000000), blurRadius: 6),
                        ],
                      ),
                      child: Text(
                        'Mueve el mapa para ubicar el pin',
                        style: text.bodySmall?.copyWith(color: AppColors.text),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: AppColors.surface,
            elevation: 8,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          widget.forPickup
                              ? Icons.radio_button_checked
                              : Icons.location_on,
                          color: pinColor,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: _Address(
                              outside: outside,
                              loading: !outside && !ready,
                              place: place,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: ready
                          ? () => Navigator.pop(context, place)
                          : null,
                      child: Text(
                        widget.forPickup
                            ? 'Confirmar punto de recojo'
                            : 'Confirmar destino',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Address extends StatelessWidget {
  const _Address({
    required this.outside,
    required this.loading,
    required this.place,
  });

  final bool outside;
  final bool loading;
  final Place? place;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (outside) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Este punto está fuera de la zona de MotoYa',
          style: text.bodyLarge?.copyWith(color: AppColors.sos),
        ),
      );
    }
    final place = this.place;
    if (loading || place == null) {
      return Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.action,
            ),
          ),
          const SizedBox(width: 10),
          Text('Buscando la dirección…', style: text.bodyLarge),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          place.name,
          style: text.titleMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          place.detail,
          style: text.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
