import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'geocoding_service.dart';
import 'location_service.dart';
import '../passenger/map_markers.dart';
import 'pick_map.dart';
import 'place.dart';

/// The map must rest this long before the address is looked up, so moving
/// it around stays smooth and costs no requests.
const addressDelay = Duration(seconds: 2);

/// RN-27: the passenger moves an almost full-screen map under a fixed pin;
/// when it stops, the address of that point loads and "Listo" turns on.
/// Pops with the chosen [Place], or null to go back to the home screen.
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
  late GeoPoint _center = widget.start;
  Place? _place;
  bool _moving = false;
  bool _showMyLocation = false;
  Future<void> Function(GeoPoint)? _moveTo;

  /// Only the answer for the latest pin position counts.
  int _request = 0;
  Timer? _addressTimer;

  @override
  void initState() {
    super.initState();
    _lookUp();
  }

  @override
  void dispose() {
    _addressTimer?.cancel();
    super.dispose();
  }

  Future<void> _lookUp() async {
    final request = ++_request;
    final point = _center;
    if (!inServiceArea(point)) return;
    final place = await ref.read(geocodingServiceProvider).reverse(point);
    if (!mounted || request != _request) return;
    setState(() => _place = place);
  }

  void _onMoveStart() {
    _addressTimer?.cancel();
    // An answer still on its way is for a place the passenger left.
    _request++;
    if (_moving) return;
    setState(() {
      _moving = true;
      _place = null;
    });
  }

  void _onIdle(GeoPoint center) {
    // The map also reports idle when it first appears, at the start point.
    final same = center.distanceKmTo(_center) < 0.002 && _place != null;
    _center = center;
    setState(() => _moving = false);
    _addressTimer?.cancel();
    if (same || !inServiceArea(center)) return;
    _addressTimer = Timer(addressDelay, _lookUp);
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
    await _moveTo?.call(point);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final marker = widget.forPickup ? MapMarker.pickup : MapMarker.destination;
    final outside = !inServiceArea(_center);
    final place = _place;
    final ready = place != null && !_moving && !outside;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          PickMap(
            start: widget.start,
            showMyLocation: _showMyLocation,
            onMoveStart: _onMoveStart,
            onIdle: _onIdle,
            onReady: (moveTo) => _moveTo = moveTo,
          ),
          // The tip of the marker is the center of its image, which sits
          // on the center of the map. It lifts a little while moving.
          IgnorePointer(
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(0, _moving ? -10 : 0, 0),
                child: Image.asset(
                  marker.asset,
                  width: marker.size,
                  semanticLabel: widget.forPickup
                      ? 'Punto de recojo'
                      : 'Destino',
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Center(
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [
                          BoxShadow(color: Color(0x22000000), blurRadius: 8),
                        ],
                      ),
                      child: Text(
                        widget.forPickup
                            ? 'Mueve el mapa hasta tu punto de recojo'
                            : 'Mueve el mapa hasta tu destino',
                        style: text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FloatingActionButton(
                      heroTag: null,
                      tooltip: 'Ir a mi ubicación',
                      backgroundColor: AppColors.surface,
                      foregroundColor: AppColors.positive,
                      onPressed: _goToMyLocation,
                      child: const Icon(Icons.my_location),
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: AppColors.surface,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Image.asset(
                                  widget.forPickup
                                      ? pickupIconAsset
                                      : destinationIconAsset,
                                  width: 30,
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
                            Row(
                              children: [
                                IconButton.filledTonal(
                                  tooltip: 'Volver al inicio',
                                  style: IconButton.styleFrom(
                                    fixedSize: const Size(56, 56),
                                    backgroundColor: AppColors.surfaceAlt,
                                    foregroundColor: AppColors.text,
                                  ),
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(Icons.arrow_back),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 56),
                                    ),
                                    onPressed: ready
                                        ? () => Navigator.pop(context, place)
                                        : null,
                                    child: const Text('Listo'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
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
