import 'package:flutter/material.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/features/suggestions_screen.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RN-66: what passengers and drivers suggest from the app, for the

/// administrators and the owner. Nobody answers the author; reading one

/// marks it read, with who read it.

class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({super.key});

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen> {
  ModuleSuggestionsScreenBox _box = ModuleSuggestionsScreenBox.fresh;

  @override
  Widget build(BuildContext context) {
    final query = db
        .collection('suggestions')
        .where(
          'status',
          isEqualTo: _box == ModuleSuggestionsScreenBox.fresh ? 'new' : 'read',
        )
        .orderBy('createdAt', descending: true)
        .limit(100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        const PageHeader(
          title: 'Sugerencias',

          subtitle: 'Lo que proponen pasajeros y conductores desde la app',
        ),

        Row(
          children: [
            Tabs(
              values: ModuleSuggestionsScreenBox.values,

              selected: _box,

              label: (b) =>
                  b == ModuleSuggestionsScreenBox.fresh ? 'Nuevas' : 'Leídas',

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
                      _box == ModuleSuggestionsScreenBox.fresh
                          ? 'No hay sugerencias nuevas'
                          : 'Todavía no se leyó ninguna',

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

                    child: _SuggestionCard(doc: d),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.doc});

  final PanelQueryDocument<Map<String, dynamic>> doc;

  @override
  Widget build(BuildContext context) {
    final s = doc.data();

    final text = Theme.of(context).textTheme;

    final fresh = s['status'] == 'new';

    return Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const CircleAvatar(
            backgroundColor: AppColors.actionSoft,

            child: Icon(Icons.lightbulb_outline, color: AppColors.action),
          ),

          const SizedBox(width: 16),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  '${s['category'] ?? 'Sugerencia'} · ${s['authorName'] ?? ''}'
                  ' (${s['app'] == 'driver' ? 'conductor' : 'pasajero'})',

                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),

                const SizedBox(height: 6),

                SelectableText(s['text'] as String? ?? ''),

                const SizedBox(height: 6),

                Text(
                  fresh
                      ? ago(s['createdAt'])
                      : '${ago(s['createdAt'])} · leída por '
                            '${s['readByName'] ?? 'el equipo'}',

                  style: text.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),

          if (fresh) ...[
            const SizedBox(width: 16),

            OutlinedButton(
              onPressed: () => runAction(
                context,

                () => call('markSuggestionRead', {'id': doc.id}),

                done: 'Marcada como leída',
              ),

              child: const Text('Marcar como leída'),
            ),
          ],
        ],
      ),
    );
  }
}
