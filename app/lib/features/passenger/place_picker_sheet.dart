import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../places/current_place.dart';
import '../places/geocoding_service.dart';
import '../places/location_service.dart';
import '../places/map_pick_screen.dart';
import '../places/place.dart';
import 'passenger_home_controller.dart';

/// Lets the passenger pick their GPS position (pickup only), a point on
/// the map or a known place of Huamanga (RN-27). Free-text address search
/// (Photon) comes later.
Future<Place?> showPlacePicker(
  BuildContext context, {
  required String title,
  required GeoPoint mapStart,
  required bool forPickup,
  String? excludeId,
}) {
  return showModalBottomSheet<Place>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _PlacePicker(
      title: title,
      mapStart: mapStart,
      forPickup: forPickup,
      excludeId: excludeId,
    ),
  );
}

class _PlacePicker extends ConsumerStatefulWidget {
  const _PlacePicker({
    required this.title,
    required this.mapStart,
    required this.forPickup,
    this.excludeId,
  });

  final String title;
  final GeoPoint mapStart;
  final bool forPickup;
  final String? excludeId;

  @override
  ConsumerState<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends ConsumerState<_PlacePicker> {
  String _query = '';
  bool _locating = false;
  String? _gpsError;
  LocationProblem? _gpsProblem;

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _gpsError = null;
      _gpsProblem = null;
    });
    final location = ref.read(locationServiceProvider);
    CurrentPlace found;
    try {
      found = await locateCurrentPlace(
        location,
        ref.read(geocodingServiceProvider),
      );
    } on Exception {
      found = (
        place: null,
        point: null,
        error: 'No pudimos obtener tu ubicación',
        problem: null,
      );
    }
    if (!mounted) return;
    if (found.point != null) {
      ref.read(passengerHomeProvider.notifier).locationGranted();
    }
    final place = found.place;
    if (place != null) {
      Navigator.of(context).pop(place);
      return;
    }
    setState(() {
      _locating = false;
      _gpsError = found.error;
      _gpsProblem = found.problem;
    });
  }

  String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áä]'), 'a')
      .replaceAll(RegExp('[éë]'), 'e')
      .replaceAll(RegExp('[íï]'), 'i')
      .replaceAll(RegExp('[óö]'), 'o')
      .replaceAll(RegExp('[úü]'), 'u');

  Future<void> _pickOnMap() async {
    final navigator = Navigator.of(context);
    final place = await navigator.push<Place>(
      MaterialPageRoute(
        builder: (_) =>
            MapPickScreen(start: widget.mapStart, forPickup: widget.forPickup),
      ),
    );
    // With a place, it becomes the pickup or destination; without one (the
    // back arrow), the passenger goes straight back to the home screen.
    if (mounted) navigator.pop(place);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final q = _normalize(_query.trim());
    final places = huamangaPlaces
        .where((p) => p.id != widget.excludeId)
        .where(
          (p) => q.isEmpty || _normalize('${p.name} ${p.detail}').contains(q),
        )
        .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      builder: (context, scroll) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: text.headlineSmall),
                const SizedBox(height: 12),
                // No autofocus: the keyboard would cover "Usar mi ubicación"
                // and "Elegir en el mapa".
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Buscar un lugar de Huamanga',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                if (widget.forPickup)
                  _MyLocationTile(
                    locating: _locating,
                    error: _gpsError,
                    onTap: _locating ? null : _useMyLocation,
                    onOpenSettings:
                        _gpsProblem == null ||
                            _gpsProblem == LocationProblem.denied
                        ? null
                        : () => ref
                              .read(locationServiceProvider)
                              .openSettings(_gpsProblem!),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: 12,
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.actionSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.map_outlined,
                      color: AppColors.action,
                    ),
                  ),
                  title: Text(
                    'Elegir en el mapa',
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.action,
                    ),
                  ),
                  subtitle: Text(
                    'Mueve el pin hasta la puerta exacta',
                    style: text.bodySmall,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _pickOnMap,
                ),
                const Divider(height: 8),
              ],
            ),
          ),
          Expanded(
            child: places.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No encontramos ese lugar. Usa "Elegir en el mapa" para marcar cualquier dirección.',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: scroll,
                    itemCount: places.length,
                    separatorBuilder: (_, _) => const Divider(indent: 72),
                    itemBuilder: (context, i) {
                      final p = places[i];
                      return ListTile(
                        minVerticalPadding: 12,
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceAlt,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.place_outlined,
                            color: AppColors.action,
                          ),
                        ),
                        title: Text(
                          p.name,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(p.detail, style: text.bodySmall),
                        onTap: () => Navigator.of(context).pop(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _MyLocationTile extends StatelessWidget {
  const _MyLocationTile({
    required this.locating,
    required this.error,
    required this.onTap,
    required this.onOpenSettings,
  });

  final bool locating;
  final String? error;
  final VoidCallback? onTap;

  /// Only when the fix is in the phone's settings, not in a new request.
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final error = this.error;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 12,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFFD7F0E8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: locating
            ? const Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.positive,
                ),
              )
            : const Icon(Icons.my_location, color: AppColors.positive),
      ),
      title: Text(
        'Usar mi ubicación',
        style: text.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.positive,
        ),
      ),
      subtitle: error == null
          ? Text(
              locating ? 'Buscando tu ubicación…' : 'Con el GPS de tu celular',
              style: text.bodySmall,
            )
          : Text(error, style: text.bodySmall?.copyWith(color: AppColors.sos)),
      trailing: onOpenSettings == null
          ? null
          : TextButton(onPressed: onOpenSettings, child: const Text('Ajustes')),
      onTap: onTap,
    );
  }
}
