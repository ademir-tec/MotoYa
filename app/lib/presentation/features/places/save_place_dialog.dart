import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/places/saved_places.dart';
import 'package:motoya/domain/features/places/saved_places.dart';

/// The icon of a saved place, from its name.
IconData savedPlaceIcon(String name) => switch (name.toLowerCase()) {
  'casa' => Icons.home_outlined,
  'trabajo' => Icons.work_outline,
  'universidad' => Icons.school_outlined,
  'familia' => Icons.family_restroom,
  _ => Icons.bookmark_border,
};

/// Asks the name of a new saved place, with the usual ones a tap away.
/// Null when cancelled.
Future<String?> askSavedPlaceName(BuildContext context, WidgetRef ref) {
  final controller = TextEditingController();
  final places = ref.read(savedPlacesProvider.notifier);
  final taken = ref.read(savedPlacesProvider).map((p) => p.name).toSet();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void submit() {
          final problem = places.problemWith(controller.text);
          if (problem != null) return setState(() => error = problem);
          Navigator.pop(context, controller.text.trim());
        }

        return AlertDialog(
          title: const Text('Guardar este lugar'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in savedPlaceNames)
                    if (!taken.contains(name))
                      ActionChip(
                        avatar: Icon(savedPlaceIcon(name), size: 18),
                        label: Text(name),
                        onPressed: () => setState(() {
                          controller.text = name;
                          error = null;
                        }),
                      ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLength: 20,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Nombre',
                  hintText: 'Por ejemplo: Mamá',
                  errorText: error,
                ),
                onChanged: (_) => setState(() => error = null),
                onSubmitted: (_) => submit(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(onPressed: submit, child: const Text('Guardar')),
          ],
        );
      },
    ),
  );
}
