import 'package:flutter/material.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/features/reviews_screen.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// Reviews after each trip (RF-P17, RF-C21). Passengers pick ready-made

/// messages, never type them; support hides fake ones (a friend's five

/// stars, a revenge one-star) and they stop counting in the rating (RN-50).

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  ModuleReviewsScreenBox _box = ModuleReviewsScreenBox.ofDrivers;

  @override
  Widget build(BuildContext context) {
    final reviews = db.collection('reviews');

    final query = switch (_box) {
      ModuleReviewsScreenBox.ofDrivers =>
        reviews
            .where('byRole', isEqualTo: 'passenger')
            .where('hidden', isEqualTo: false),

      ModuleReviewsScreenBox.ofPassengers =>
        reviews
            .where('byRole', isEqualTo: 'driver')
            .where('hidden', isEqualTo: false),

      ModuleReviewsScreenBox.hidden => reviews.where('hidden', isEqualTo: true),
    }.orderBy('at', descending: true).limit(100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        const PageHeader(
          title: 'Reseñas',

          subtitle:
              'Lo que califican al terminar cada viaje. Oculta las falsas: '
              'dejan de contar en la calificación',
        ),

        Row(
          children: [
            Tabs(
              values: ModuleReviewsScreenBox.values,

              selected: _box,

              label: (b) => switch (b) {
                ModuleReviewsScreenBox.ofDrivers => 'A conductores',

                ModuleReviewsScreenBox.ofPassengers => 'A pasajeros',

                ModuleReviewsScreenBox.hidden => 'Ocultas',
              },

              onChanged: (b) => setState(() => _box = b),
            ),
          ],
        ),

        const SizedBox(height: 16),

        StreamBuilder(
          stream: query.snapshots(),

          builder: (context, snap) {
            if (snap.hasError) {
              return Panel(child: Text('No se pudo cargar: ${snap.error}'));
            }

            final docs = snap.data?.docs;

            if (docs == null) return const LoadingBox();

            if (docs.isEmpty) {
              return Panel(
                child: Padding(
                  padding: const EdgeInsets.all(16),

                  child: Center(
                    child: Text(
                      _box == ModuleReviewsScreenBox.hidden
                          ? 'No hay reseñas ocultas'
                          : 'Todavía no hay reseñas',

                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
              );
            }

            return Column(
              children: [
                for (final d in docs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),

                    child: _ReviewCard(doc: d),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.doc});

  final PanelQueryDocument<Map<String, dynamic>> doc;

  @override
  Widget build(BuildContext context) {
    final r = doc.data();

    final text = Theme.of(context).textTheme;

    final stars = (r['stars'] as num?)?.toInt() ?? 0;

    final hidden = r['hidden'] == true;

    final byPassenger = r['byRole'] != 'driver';

    final messages = (r['comment'] as String? ?? '')
        .split('. ')
        .where((m) => m.trim().isNotEmpty)
        .toList();

    final plate = r['plate'] as String? ?? '';

    final who = byPassenger
        ? '${r['authorName'] ?? 'Pasajero'} calificó a '
              '${r['targetName'] ?? 'su conductor'}'
              '${plate.isEmpty ? '' : ' ($plate)'}'
        : '${r['authorName'] ?? 'Conductor'} calificó a '
              '${r['targetName'] ?? 'su pasajero'}';

    return Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Row(
                  children: [
                    for (var n = 1; n <= 5; n++)
                      Icon(
                        n <= stars
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,

                        size: 20,

                        color: n <= stars ? AppColors.action : AppColors.muted,
                      ),

                    const SizedBox(width: 10),

                    Flexible(
                      child: Text(
                        who,

                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),

                if (messages.isNotEmpty) ...[
                  const SizedBox(height: 10),

                  Wrap(
                    spacing: 6,

                    runSpacing: 6,

                    children: [
                      for (final m in messages)
                        StatusChip(
                          m,

                          color: stars >= 4
                              ? AppColors.positive
                              : AppColors.sos,
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 8),

                Text(
                  hidden
                      ? '${ago(r['at'])} · oculta por '
                            '${r['hiddenByName'] ?? 'el equipo'}: '
                            '${r['hiddenReason'] ?? ''}'
                      : ago(r['at']),

                  style: text.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),

          const SizedBox(width: 16),

          OutlinedButton(
            onPressed: () => _toggle(context, hide: !hidden),

            child: Text(hidden ? 'Volver a mostrar' : 'Ocultar'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(BuildContext context, {required bool hide}) async {
    final reason = await askReason(
      context,

      title: hide ? 'Ocultar la reseña' : 'Volver a mostrar la reseña',

      message: hide
          ? 'Deja de contar en la calificación. Úsalo solo si es falsa '
                '(un amigo, una venganza, un viaje que no ocurrió).'
          : 'Vuelve a contar en la calificación.',

      confirm: hide ? 'Ocultar' : 'Mostrar',

      danger: hide,
    );

    if (reason == null || !context.mounted) return;

    await runAction(
      context,

      () => call('setReviewHidden', {
        'id': doc.id,

        'hidden': hide,

        'reason': reason,
      }),

      done: hide ? 'Reseña oculta' : 'Reseña visible otra vez',
    );
  }
}
