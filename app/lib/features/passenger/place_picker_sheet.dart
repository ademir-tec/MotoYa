import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../places/map_pick_screen.dart';
import '../places/place.dart';

/// Lets the passenger pick a known place of Huamanga or a point on the map
/// (RN-27). Free-text address search (Photon) comes later.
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

class _PlacePicker extends StatefulWidget {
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
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String _query = '';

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
    if (place != null && mounted) navigator.pop(place);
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
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Buscar un lugar de Huamanga',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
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
