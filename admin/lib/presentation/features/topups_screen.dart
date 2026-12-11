import 'package:motoya_admin/presentation/core/format.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/features/topups_screen.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/status.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RF-S04: top-ups by Yape or Plin waiting for support. Confirm only

/// after seeing the money in the account statement (RN-17).

class TopUpsScreen extends StatefulWidget {
  const TopUpsScreen({super.key});

  @override
  State<TopUpsScreen> createState() => _TopUpsScreenState();
}

class _TopUpsScreenState extends State<TopUpsScreen> {
  TopUpStatus _status = TopUpStatus.pending;

  @override
  Widget build(BuildContext context) {
    final waiting = _status == TopUpStatus.pending;

    final query = db
        .collection('topUps')
        .where('status', isEqualTo: _status.value)
        .orderBy('createdAt', descending: !waiting)
        .limit(100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        const PageHeader(
          title: 'Recargas',

          subtitle:
              'Confirma solo cuando el abono aparezca en el estado de cuenta '
              'del 965 479 649',
        ),

        Tabs(
          values: TopUpStatus.values,

          selected: _status,

          label: (s) => s.label == 'Pendiente'
              ? 'Pendientes'
              : s.label == 'Confirmada'
              ? 'Confirmadas'
              : 'Rechazadas',

          onChanged: (s) => setState(() => _status = s),
        ),

        const SizedBox(height: 16),

        Panel(
          padding: EdgeInsets.zero,

          child: StreamBuilder(
            stream: query.snapshots(),

            builder: (context, snap) {
              if (snap.hasError) {
                return Padding(
                  padding: const EdgeInsets.all(24),

                  child: Text('No se pudo cargar: ${snap.error}'),
                );
              }

              final docs = snap.data?.docs;

              if (docs == null) return const LoadingBox();

              return RowTable(
                columns: const [
                  'Conductor',

                  'Monto',

                  'Medio',

                  'N.º de operación',

                  'Enviada',
                ],

                flex: const [3, 2, 2, 2, 2],

                empty: waiting
                    ? 'No hay recargas por confirmar'
                    : 'No hay recargas aquí',

                onTap: (i) => _open(context, docs[i]),

                rows: [
                  for (final t in docs)
                    [
                      TwoLines(
                        t.data()['driverName'] as String? ?? '—',

                        t.data()['plate'] as String? ?? '',
                      ),

                      Text(
                        soles(t.data()['amount'] as num?),

                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),

                      Text(topUpMedium(t.data())),

                      SelectableText(
                        t.data()['operationCode'] as String? ?? '—',

                        style: const TextStyle(fontFamily: 'monospace'),
                      ),

                      Text(ago(t.data()['createdAt'])),
                    ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  void _open(
    BuildContext context,

    PanelQueryDocument<Map<String, dynamic>> topUp,
  ) => showDialog<void>(context: context, builder: (_) => _TopUpDialog(topUp));
}

class _TopUpDialog extends StatefulWidget {
  const _TopUpDialog(this.topUp);

  final PanelQueryDocument<Map<String, dynamic>> topUp;

  @override
  State<_TopUpDialog> createState() => _TopUpDialogState();
}

class _TopUpDialogState extends State<_TopUpDialog> {
  Uint8List? _screenshot;

  String? _problem;

  bool _busy = false;

  Map<String, dynamic> get _t => widget.topUp.data();

  @override
  void initState() {
    super.initState();

    _loadScreenshot();
  }

  Future<void> _loadScreenshot() async {
    // Paid inside the app: Mercado Pago itself confirmed it, no screenshot.

    if (_t['via'] == 'mercadopago') {
      setState(
        () => _problem =
            'Pagada con Yape dentro de la app. Mercado Pago la aprobó y se '
            'acreditó sola.',
      );

      return;
    }

    try {
      final result = await call('topUpScreenshot', {
        'topUpId': widget.topUp.id,
      });

      if (mounted) {
        setState(() => _screenshot = base64Decode(result['base64'] as String));
      }
    } on ActionFailure catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);

    final ok = await runAction(
      context,

      () => call('reviewTopUp', {
        'topUpId': widget.topUp.id,

        'decision': 'confirm',
      }),

      done: '${soles(_t['amount'] as num?)} acreditados al conductor',
    );

    if (!mounted) return;

    if (ok != null) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final reason = await askReason(
      context,

      title: 'Rechazar la recarga',

      message: 'El conductor verá el motivo.',

      confirm: 'Rechazar',

      danger: true,
    );

    if (reason == null || !mounted) return;

    final ok = await runAction(
      context,

      () => call('reviewTopUp', {
        'topUpId': widget.topUp.id,

        'decision': 'reject',

        'reason': reason,
      }),

      done: 'Recarga rechazada',
    );

    if (ok != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final status = TopUpStatus.parse(_t['status']);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),

        child: Padding(
          padding: const EdgeInsets.all(24),

          child: Column(
            mainAxisSize: MainAxisSize.min,

            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recarga de ${soles(_t['amount'] as num?)}',

                      style: text.titleLarge,
                    ),
                  ),

                  status.chip(),
                ],
              ),

              const SizedBox(height: 20),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Container(
                    width: 280,

                    height: 420,

                    clipBehavior: Clip.antiAlias,

                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,

                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: _screenshot != null
                        ? InteractiveViewer(
                            child: Image.memory(
                              _screenshot!,

                              fit: BoxFit.contain,
                            ),
                          )
                        : _problem != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),

                              child: Text(
                                _problem!,

                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : const LoadingBox(height: 420),
                  ),

                  const SizedBox(width: 24),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        Fact('Conductor', _t['driverName'] as String? ?? '—'),

                        Fact('Monto', soles(_t['amount'] as num?)),

                        Fact('Medio', topUpMedium(_t)),

                        Fact(
                          _t['via'] == 'mercadopago'
                              ? 'N.º de pago en Mercado Pago'
                              : 'N.º de operación',

                          _t['operationCode'] as String? ?? '—',
                        ),

                        Fact('Enviada', dateTime(_t['createdAt'])),

                        if (_t['reason'] != null)
                          Fact('Motivo', _t['reason'] as String),

                        const SizedBox(height: 12),

                        if (status == TopUpStatus.pending)
                          Container(
                            padding: const EdgeInsets.all(12),

                            decoration: BoxDecoration(
                              color: AppColors.notice,

                              borderRadius: BorderRadius.circular(10),
                            ),

                            child: Text(
                              'Busca el N.º de operación en el estado de '
                              'cuenta. Un mismo número no puede usarse dos '
                              'veces (RN-18).',

                              style: text.bodySmall,
                            ),
                          ),

                        const SizedBox(height: 12),

                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);

                            context.go('/conductores/${_t['driverId']}');
                          },

                          child: const Text('Ver ficha del conductor'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,

                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),

                    child: const Text('Cerrar'),
                  ),

                  if (status == TopUpStatus.pending) ...[
                    const SizedBox(width: 8),

                    OutlinedButton(
                      onPressed: _busy ? null : _reject,

                      child: const Text('Rechazar'),
                    ),

                    const SizedBox(width: 8),

                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.positive,
                      ),

                      onPressed: _busy ? null : _confirm,

                      child: const Text('Confirmar recarga'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
