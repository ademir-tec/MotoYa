import 'package:motoya_admin/presentation/core/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/features/cases_screen.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/account_actions.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// RF-S05, RF-S20: SOS alerts live, then complaints. An SOS is attended

/// 24 hours a day (RN-23).

class CasesScreen extends StatefulWidget {
  const CasesScreen({super.key});

  @override
  State<CasesScreen> createState() => _CasesScreenState();
}

/// Takes the case and opens it: "Atender" always leads somewhere.

Future<void> attend(BuildContext context, String kind, String id) async {
  final ok = await runAction(
    context,

    () => call('updateCase', {'kind': kind, 'id': id, 'action': 'take'}),

    done: 'Ahora atiendes este caso',
  );

  if (ok != null && context.mounted) context.go('/sos/$kind/$id');
}

class _CasesScreenState extends State<CasesScreen> {
  ModuleCasesScreenKind _kind = ModuleCasesScreenKind.sos;

  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    final kind = _kind == ModuleCasesScreenKind.sos ? 'sos' : 'complaint';

    final query = db
        .collection(moduleCasesScreenCollection(kind))
        .where('status', whereIn: _closed ? ['closed'] : ['open', 'taken'])
        .orderBy('createdAt', descending: true)
        .limit(100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        const PageHeader(
          title: 'SOS y reclamos',

          subtitle: 'Un SOS se atiende de inmediato, a cualquier hora',
        ),

        Row(
          children: [
            Tabs(
              values: ModuleCasesScreenKind.values,

              selected: _kind,

              label: (k) =>
                  k == ModuleCasesScreenKind.sos ? 'Alertas SOS' : 'Reclamos',

              onChanged: (k) => setState(() => _kind = k),
            ),

            const Spacer(),

            Tabs(
              values: const [false, true],

              selected: _closed,

              label: (c) => c ? 'Cerrados' : 'Abiertos',

              onChanged: (c) => setState(() => _closed = c),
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
                      _closed
                          ? 'Nada cerrado todavía'
                          : _kind == ModuleCasesScreenKind.sos
                          ? 'Sin alertas SOS abiertas'
                          : 'Sin reclamos abiertos',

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

                    child: _CaseCard(kind: kind, doc: d),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CaseCard extends ConsumerWidget {
  const _CaseCard({required this.kind, required this.doc});

  final String kind;

  final PanelQueryDocument<Map<String, dynamic>> doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffProvider);

    final c = doc.data();

    final text = Theme.of(context).textTheme;

    final status = c['status'];

    final sos = kind == 'sos';

    return Material(
      color: AppColors.surface,

      borderRadius: BorderRadius.circular(14),

      child: InkWell(
        borderRadius: BorderRadius.circular(14),

        onTap: () => context.go('/sos/$kind/${doc.id}'),

        child: Container(
          padding: const EdgeInsets.all(20),

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),

            border: Border.all(
              color: sos && status == 'open' ? AppColors.sos : AppColors.border,
            ),
          ),

          child: Row(
            children: [
              _CaseIcon(sos: sos),

              const SizedBox(width: 16),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      moduleCasesScreenTitle(kind, c),

                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      moduleCasesScreenSummary(kind, c),

                      maxLines: 1,

                      overflow: TextOverflow.ellipsis,
                    ),

                    const SizedBox(height: 4),

                    Text(
                      switch (status) {
                        'open' => 'Sin atender · ${ago(c['createdAt'])}',

                        'taken' =>
                          c['takenBy'] == staff.uid
                              ? 'Lo atiendes tú'
                              : 'Lo atiende ${c['takenByName'] ?? 'otra persona'}',

                        _ => 'Cerrado ${dateTime(c['closedAt'])}',
                      },

                      style: text.bodySmall?.copyWith(
                        color: status == 'open'
                            ? AppColors.sos
                            : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 16),

              if (status == 'open')
                FilledButton(
                  style: sos
                      ? FilledButton.styleFrom(backgroundColor: AppColors.sos)
                      : null,

                  onPressed: () => attend(context, kind, doc.id),

                  child: const Text('Atender'),
                )
              else
                OutlinedButton(
                  onPressed: () => context.go('/sos/$kind/${doc.id}'),

                  child: const Text('Abrir'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CaseIcon extends StatelessWidget {
  const _CaseIcon({required this.sos});

  final bool sos;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,

    height: 40,

    decoration: BoxDecoration(
      color: sos ? AppColors.sosSoft : AppColors.surfaceAlt,

      borderRadius: BorderRadius.circular(10),
    ),

    child: Icon(
      sos ? Icons.sos : Icons.report_outlined,

      color: sos ? AppColors.sos : AppColors.muted,
    ),
  );
}

/// One case: what happened, who to call, the notes of whoever attends it,

/// and closing it with what was done.

class CaseDetailScreen extends ConsumerWidget {
  const CaseDetailScreen({super.key, required this.kind, required this.id});

  final String kind;

  final String id;

  Future<void> _close(BuildContext context) async {
    final note = await askReason(
      context,

      title: 'Cerrar el caso',

      message: 'Escribe cómo terminó: queda en el historial.',

      confirm: 'Cerrar caso',
    );

    if (note == null || !context.mounted) return;

    await runAction(
      context,

      () => call('updateCase', {
        'kind': kind,

        'id': id,

        'action': 'close',

        'note': note,
      }),

      done: 'Caso cerrado',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffProvider);

    final text = Theme.of(context).textTheme;

    return StreamBuilder(
      stream: db.doc('${moduleCasesScreenCollection(kind)}/$id').snapshots(),

      builder: (context, snap) {
        final c = snap.data?.data();

        if (snap.data == null) return const LoadingBox();

        if (c == null) return const Text('Ese caso no existe');

        final status = c['status'];

        final sos = kind == 'sos';

        final mine = c['takenBy'] == staff.uid;

        final location = c['location'];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            Align(
              alignment: Alignment.centerLeft,

              child: TextButton.icon(
                onPressed: () => context.go('/sos'),

                icon: const Icon(Icons.arrow_back, size: 18),

                label: const Text('SOS y reclamos'),
              ),
            ),

            const SizedBox(height: 8),

            PageHeader(
              title: moduleCasesScreenTitle(kind, c),

              subtitle:
                  'Recibido ${dateTime(c['createdAt'])} · ${ago(c['createdAt'])}',

              actions: [
                StatusChip(
                  switch (status) {
                    'open' => 'Sin atender',

                    'taken' => 'En atención',

                    _ => 'Cerrado',
                  },

                  color: switch (status) {
                    'open' => AppColors.sos,

                    'taken' => AppColors.action,

                    _ => AppColors.muted,
                  },
                ),

                if (status == 'open')
                  FilledButton(
                    style: sos
                        ? FilledButton.styleFrom(backgroundColor: AppColors.sos)
                        : null,

                    onPressed: () => attend(context, kind, id),

                    child: const Text('Atender este caso'),
                  )
                else if (status == 'taken' && (mine || staff.role.manages))
                  FilledButton(
                    onPressed: () => _close(context),

                    child: const Text('Cerrar caso'),
                  ),
              ],
            ),

            if (status == 'taken')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),

                child: Text(
                  mine
                      ? 'Lo atiendes tú desde ${dateTime(c['takenAt'])}. '
                            'Anota cada paso abajo.'
                      : 'Lo atiende ${c['takenByName']} desde '
                            '${dateTime(c['takenAt'])}.',

                  style: text.bodyMedium?.copyWith(color: AppColors.action),
                ),
              ),

            if (status == 'closed')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),

                child: Container(
                  padding: const EdgeInsets.all(14),

                  decoration: BoxDecoration(
                    color: AppColors.positiveSoft,

                    borderRadius: BorderRadius.circular(12),
                  ),

                  child: Text(
                    'Cerrado ${dateTime(c['closedAt'])}: ${c['resolution'] ?? ''}',
                  ),
                ),
              ),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Expanded(
                  flex: 3,

                  child: Column(
                    children: [
                      Panel(
                        title: 'Qué pasó',

                        child: Column(
                          children: [
                            if (sos) ...[
                              Fact(
                                'Pidió ayuda',

                                '${c['byName'] ?? '—'} '
                                    '(${c['by'] == 'driver' ? 'conductor' : 'pasajero'})',
                              ),

                              Fact('Viaje', c['tripId'] as String? ?? '—'),

                              Fact(
                                'Conductor',

                                '${c['driverName'] ?? '—'}'
                                    '${c['plate'] == null ? '' : ' · ${c['plate']}'}',
                              ),

                              if (c['passengerName'] != null)
                                Fact('Pasajero', c['passengerName'] as String),
                            ] else ...[
                              Fact(
                                'Categoría',

                                c['category'] as String? ?? '—',
                              ),

                              Fact(
                                'Escribió',

                                c['authorName'] as String? ?? '—',
                              ),

                              Fact('Reclamo', c['text'] as String? ?? '—'),
                            ],

                            Fact('Hora', dateTime(c['createdAt'])),

                            if (location is PanelCoordinates)
                              Align(
                                alignment: Alignment.centerLeft,

                                child: TextButton.icon(
                                  onPressed: () => launchUrl(
                                    Uri.parse(
                                      'https://www.google.com/maps?q=${location.latitude},${location.longitude}',
                                    ),
                                  ),

                                  icon: const Icon(
                                    Icons.place_outlined,

                                    size: 18,
                                  ),

                                  label: const Text('Ver ubicación en el mapa'),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      Panel(
                        title: 'Contactar',

                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [
                            if (c['passengerId'] != null || c['uid'] != null)
                              _Contact(
                                label: sos && c['by'] == 'driver'
                                    ? 'Pasajero'
                                    : (c['passengerName'] ??
                                              c['byName'] ??
                                              c['authorName'] ??
                                              'Pasajero')
                                          as String,

                                uid: (c['passengerId'] ?? c['uid']) as String,
                              ),

                            if (c['driverId'] != null)
                              _Contact(
                                label: 'Conductor ${c['driverName'] ?? ''}',

                                uid: c['driverId'] as String,
                              ),

                            if (sos) ...[
                              const SizedBox(height: 12),

                              Text(
                                'Emergencias',

                                style: text.bodySmall?.copyWith(
                                  color: AppColors.muted,
                                ),
                              ),

                              const SizedBox(height: 6),

                              const Wrap(
                                spacing: 8,

                                children: [
                                  _Emergency('105', 'Policía'),

                                  _Emergency('106', 'SAMU'),

                                  _Emergency('116', 'Bomberos'),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 16),

                Expanded(
                  flex: 2,

                  child: _Notes(kind: kind, id: id, open: status != 'closed'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// A person to call: the full number needs a reason and is recorded.

class _Contact extends StatelessWidget {
  const _Contact({required this.label, required this.uid});

  final String label;

  final String uid;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),

    child: Row(
      children: [
        SizedBox(
          width: 170,

          child: Text(label, style: const TextStyle(color: AppColors.muted)),
        ),

        Expanded(child: RevealPhoneRow(uid: uid)),
      ],
    ),
  );
}

class _Emergency extends StatelessWidget {
  const _Emergency(this.number, this.label);

  final String number;

  final String label;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => launchUrl(Uri.parse('tel:$number')),

    icon: const Icon(Icons.call_outlined, size: 18),

    label: Text('$number $label'),
  );
}

/// What support did, step by step, while the case is open.

class _Notes extends StatefulWidget {
  const _Notes({required this.kind, required this.id, required this.open});

  final String kind;

  final String id;

  final bool open;

  @override
  State<_Notes> createState() => _NotesState();
}

class _NotesState extends State<_Notes> {
  final _note = TextEditingController();

  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();

    super.dispose();
  }

  Future<void> _add() async {
    if (_note.text.trim().length < 5) return;

    setState(() => _busy = true);

    final ok = await runAction(
      context,

      () => call('addCaseNote', {
        'kind': widget.kind,

        'id': widget.id,

        'text': _note.text.trim(),
      }),
    );

    if (!mounted) return;

    setState(() => _busy = false);

    if (ok != null) _note.clear();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Panel(
      title: 'Notas del caso',

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          StreamBuilder(
            stream: db
                .collection(
                  '${moduleCasesScreenCollection(widget.kind)}/${widget.id}/notes',
                )
                .orderBy('at')
                .snapshots(),

            builder: (context, snap) {
              final notes = snap.data?.docs;

              if (notes == null) return const LoadingBox(height: 60);

              if (notes.isEmpty) {
                return Text(
                  'Sin notas. Anota lo que haces: "Llamé a la pasajera", '
                  '"Avisé al 105"…',

                  style: text.bodyMedium?.copyWith(color: AppColors.muted),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,

                children: [
                  for (final n in notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),

                      child: TwoLines(
                        n.data()['text'] as String? ?? '',

                        '${n.data()['byName'] ?? ''} · ${dateTime(n.data()['at'])}',
                      ),
                    ),
                ],
              );
            },
          ),

          if (widget.open) ...[
            const SizedBox(height: 12),

            TextField(
              controller: _note,

              minLines: 2,

              maxLines: 4,

              maxLength: 500,

              decoration: const InputDecoration(hintText: 'Escribe una nota'),
            ),

            Align(
              alignment: Alignment.centerRight,

              child: FilledButton(
                onPressed: _busy ? null : _add,

                child: const Text('Agregar nota'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
