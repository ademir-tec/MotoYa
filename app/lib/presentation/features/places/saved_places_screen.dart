import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/places/saved_places.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/saved_places.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/places/map_pick_screen.dart';
import 'package:motoya/presentation/features/places/save_place_dialog.dart';

/// "Mis lugares": up to five places the passenger picks as a destination
/// with one tap. They live only on this phone.
class SavedPlacesScreen extends ConsumerWidget {
  const SavedPlacesScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final place = await Navigator.of(context).push<Place>(
      MaterialPageRoute(
        builder: (_) =>
            MapPickScreen(start: huamangaPlaces.first.point, forPickup: false),
      ),
    );
    if (place == null || !context.mounted) return;
    final name = await askSavedPlaceName(context, ref);
    if (name == null) return;
    ref.read(savedPlacesProvider.notifier).save(name, place);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(savedPlacesProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis lugares')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Aparecen primero en "¿A dónde vas?". Se guardan solo en este '
            'celular.',
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 12),
          for (final p in places)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                minVerticalPadding: 12,
                leading: Icon(savedPlaceIcon(p.name), color: AppColors.action),
                title: Text(p.name),
                subtitle: Text(
                  p.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Quitar ${p.name}',
                  onPressed: () =>
                      ref.read(savedPlacesProvider.notifier).remove(p.id),
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (places.length < maxSavedPlaces)
            OutlinedButton.icon(
              onPressed: () => _add(context, ref),
              icon: const Icon(Icons.bookmark_add_outlined),
              label: Text(
                places.isEmpty
                    ? 'Guardar un lugar'
                    : 'Guardar otro lugar (${places.length} de $maxSavedPlaces)',
              ),
            )
          else
            Text(
              'Ya tienes $maxSavedPlaces lugares. Quita uno para guardar otro.',
              style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
        ],
      ),
    );
  }
}
