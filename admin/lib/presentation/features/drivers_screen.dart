import 'package:motoya_admin/presentation/core/format.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/domain/shared/status.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/account_actions.dart';
import 'package:motoya_admin/presentation/shared/status.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RF-S02, RF-S17: registrations to review and every driver's record.

class DriversScreen extends StatefulWidget {
  const DriversScreen({super.key});

  @override
  State<DriversScreen> createState() => _DriversScreenState();
}

class _DriversScreenState extends State<DriversScreen> {
  DriverStatus _status = DriverStatus.inReview;

  @override
  Widget build(BuildContext context) {
    // Registrations wait in arrival order; the rest, newest first.

    final waiting = _status == DriverStatus.inReview;

    final query = db
        .collection('drivers')
        .where('status', isEqualTo: _status.value)
        .orderBy('submittedAt', descending: !waiting)
        .limit(100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        const PageHeader(
          title: 'Conductores',

          subtitle: 'Registros por revisar y fichas de cada conductor',
        ),

        const _PendingChanges(),

        Tabs(
          values: DriverStatus.values,

          selected: _status,

          label: (s) => s.label,

          onChanged: (s) => setState(() => _status = s),
        ),

        const SizedBox(height: 16),

        Panel(
          padding: EdgeInsets.zero,

          child: StreamBuilder(
            stream: query.snapshots(),

            builder: (context, snap) {
              if (snap.hasError) return _Failed(snap.error);

              final docs = snap.data?.docs;

              if (docs == null) return const LoadingBox();

              return RowTable(
                columns: const ['Conductor', 'Moto', 'DNI', 'Saldo', 'Enviado'],

                flex: const [3, 3, 2, 2, 2],

                empty: waiting
                    ? 'No hay registros por revisar'
                    : 'No hay conductores en este estado',

                onTap: (i) => context.go('/conductores/${docs[i].id}'),

                rows: [
                  for (final d in docs)
                    [
                      TwoLines(
                        d.data()['name'] as String? ?? '—',

                        d.data()['phoneMasked'] as String? ?? '',
                      ),

                      TwoLines(
                        d.data()['plate'] as String? ?? '—',

                        [
                          d.data()['brand'],

                          d.data()['model'],

                          d.data()['color'],
                        ].whereType<String>().join(' · '),
                      ),

                      Text('*** ${d.data()['dniLast3'] ?? '—'}'),

                      Text(soles(d.data()['balance'] as num?)),

                      Text(ago(d.data()['submittedAt'])),
                    ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// RF-C25: approved drivers who changed their motorbike, SOAT, licence or

/// helmet, in arrival order. They keep working with the approved data

/// until support decides.

class _PendingChanges extends StatelessWidget {
  const _PendingChanges();

  @override
  Widget build(BuildContext context) {
    final query = db
        .collection('drivers')
        .where('pendingChange.status', isEqualTo: 'in_review')
        .orderBy('pendingChange.submittedAt')
        .limit(50);

    return StreamBuilder(
      stream: query.snapshots(),

      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];

        if (snap.hasError) return _Failed(snap.error);

        if (docs.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 20),

          child: Panel(
            title: 'Cambios de datos por revisar (${docs.length})',

            padding: EdgeInsets.zero,

            child: RowTable(
              columns: const ['Conductor', 'Cambio', 'Enviado'],

              flex: const [3, 3, 2],

              onTap: (i) => context.go('/conductores/${docs[i].id}'),

              rows: [
                for (final d in docs)
                  [
                    TwoLines(
                      d.data()['name'] as String? ?? '—',

                      d.data()['plate'] as String? ?? '',
                    ),

                    Text(
                      driverChangeKinds[(d.data()['pendingChange']
                              as Map?)?['kind']] ??
                          'Cambio de datos',
                    ),

                    Text(
                      ago((d.data()['pendingChange'] as Map?)?['submittedAt']),
                    ),
                  ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed(this.error);

  final Object? error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),

    child: Text('No se pudo cargar: $error'),
  );
}

/// One driver: data, documents, the review and the money.

class DriverDetailScreen extends ConsumerWidget {
  const DriverDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffProvider);

    return StreamBuilder(
      stream: db.doc('drivers/$id').snapshots(),

      builder: (context, snap) {
        if (snap.hasError) return _Failed(snap.error);

        final doc = snap.data;

        if (doc == null) return const LoadingBox();

        final d = doc.data();

        if (d == null) return const _Failed('Ese conductor no existe');

        final status = DriverStatus.parse(d['status']);

        final docs = Map<String, dynamic>.from(d['docs'] as Map? ?? {});

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            Align(
              alignment: Alignment.centerLeft,

              child: TextButton.icon(
                onPressed: () => context.go('/conductores'),

                icon: const Icon(Icons.arrow_back, size: 18),

                label: const Text('Conductores'),
              ),
            ),

            const SizedBox(height: 8),

            PageHeader(
              title: d['name'] as String? ?? 'Conductor',

              subtitle:
                  '${d['plate'] ?? 'Sin placa'} · Enviado ${dateTime(d['submittedAt'])}',

              actions: [
                status.chip(),

                if (staff.role.supports)
                  AccountStatusButton(
                    uid: id,

                    suspended: status == DriverStatus.suspended,
                  ),
              ],
            ),

            if (status == DriverStatus.inReview && staff.role.supports) ...[
              _ReviewBar(driverId: id, uploaded: docs.keys.toSet()),

              const SizedBox(height: 16),
            ],

            if (d['pendingChange'] is Map) ...[
              _ChangeReview(
                driverId: id,

                driver: d,

                change: Map<String, dynamic>.from(d['pendingChange'] as Map),

                canDecide: staff.role.supports,
              ),

              const SizedBox(height: 16),
            ],

            if (d['reviewNote'] != null && status != DriverStatus.inReview) ...[
              Container(
                padding: const EdgeInsets.all(14),

                decoration: BoxDecoration(
                  color: AppColors.notice,

                  borderRadius: BorderRadius.circular(12),
                ),

                child: Text(
                  'Nota de la revisión: ${d['reviewNote']}'
                  '${(d['observedDocs'] as List?)?.isNotEmpty == true ? '\nDebe corregir: ${(d['observedDocs'] as List).map((k) => driverDocuments[k] ?? k).join(', ')}' : ''}',
                ),
              ),

              const SizedBox(height: 16),
            ],

            LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth > 900;

                final info = _DriverInfo(data: d, id: id);

                final money = _DriverMoney(
                  driverId: id,

                  balance: d['balance'] as num?,
                );

                return wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          Expanded(flex: 3, child: info),

                          const SizedBox(width: 16),

                          Expanded(flex: 2, child: money),
                        ],
                      )
                    : Column(
                        children: [info, const SizedBox(height: 16), money],
                      );
              },
            ),

            if (staff.role == Role.owner) ...[
              const SizedBox(height: 16),

              _DataAccess(driverId: id),
            ],

            const SizedBox(height: 16),

            Panel(
              title: 'Documentos',

              trailing: Text(
                staff.role == Role.agent && status != DriverStatus.inReview
                    ? 'Solo visibles durante la revisión'
                    : 'Cada vista queda en el historial',

                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.muted),
              ),

              child: Wrap(
                spacing: 12,

                runSpacing: 12,

                children: [
                  for (final e in driverDocuments.entries)
                    _DocumentTile(
                      driverId: id,

                      doc: e.key,

                      label: e.value,

                      uploaded: docs.containsKey(e.key),

                      observed:
                          (d['observedDocs'] as List?)?.contains(e.key) ??
                          false,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DriverInfo extends StatelessWidget {
  const _DriverInfo({required this.data, required this.id});

  final Map<String, dynamic> data;

  final String id;

  @override
  Widget build(BuildContext context) {
    final d = data;

    return Panel(
      title: 'Datos',

      child: Column(
        children: [
          Fact('Nombre', d['name'] as String? ?? '—'),

          Fact('DNI', '*** ${d['dniLast3'] ?? '—'}'),

          Fact('Celular', d['phoneMasked'] as String? ?? '—'),

          Fact(
            'Moto',

            [
              d['brand'],

              d['model'],

              d['year']?.toString(),

              d['color'],
            ].whereType<String>().join(' · '),
          ),

          Fact('Placa', d['plate'] as String? ?? '—'),

          Fact('Casco para el pasajero', d['helmet'] == true ? 'Sí' : 'No'),

          Fact('SOAT vence', date(d['soatExpires'])),

          Fact('Licencia vence', date(d['licenseExpires'])),

          Fact('Rango', d['rank'] as String? ?? 'Nuevo'),

          Fact(
            'Calificación',

            d['rating'] == null ? 'Sin viajes' : '★ ${d['rating']}',
          ),

          Fact('Viajes terminados', '${d['trips'] ?? 0}'),

          Fact('Aprobado', date(d['approvedAt'])),

          RevealIdentityRow(driverId: id),
        ],
      ),
    );
  }
}

/// Approve, observe or reject (RF-S03).

class _ReviewBar extends StatelessWidget {
  const _ReviewBar({required this.driverId, required this.uploaded});

  final String driverId;

  final Set<String> uploaded;

  Future<void> _approve(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text('¿Aprobar este registro?'),

        content: const SizedBox(
          width: 440,

          child: Text(
            'Revisaste que la selfie coincide con el DNI, que la licencia es '
            'B-IIb y que el SOAT y la tarjeta de propiedad están vigentes y a '
            'nombre del conductor (RN-20, RN-21).',
          ),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),

            child: const Text('Cancelar'),
          ),

          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.positive),

            onPressed: () => Navigator.pop(context, true),

            child: const Text('Aprobar'),
          ),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    await runAction(
      context,

      () => call('reviewDriver', {'driverId': driverId, 'decision': 'approve'}),

      done: 'Conductor aprobado. Ya puede conectarse',
    );
  }

  Future<void> _observe(BuildContext context) async {
    final chosen = <String>{};

    final reason = await askReason(
      context,

      title: 'Observar el registro',

      message: 'Marca lo que debe corregir. Solo reenvía esas fotos.',

      confirm: 'Enviar observación',

      extra: StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: const EdgeInsets.only(bottom: 12),

          child: Wrap(
            spacing: 6,

            runSpacing: 6,

            children: [
              for (final e in driverDocuments.entries)
                FilterChip(
                  label: Text(e.value),

                  selected: chosen.contains(e.key),

                  onSelected: (on) => setState(
                    () => on ? chosen.add(e.key) : chosen.remove(e.key),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (reason == null || !context.mounted) return;

    await runAction(
      context,

      () => call('reviewDriver', {
        'driverId': driverId,

        'decision': 'observe',

        'observedDocs': chosen.toList(),

        'reason': reason,
      }),

      done: 'Observación enviada al conductor',
    );
  }

  Future<void> _reject(BuildContext context) async {
    final reason = await askReason(
      context,

      title: 'Rechazar el registro',

      message: 'El conductor verá el motivo.',

      confirm: 'Rechazar',

      danger: true,
    );

    if (reason == null || !context.mounted) return;

    await runAction(
      context,

      () => call('reviewDriver', {
        'driverId': driverId,

        'decision': 'reject',

        'reason': reason,
      }),

      done: 'Registro rechazado',
    );
  }

  @override
  Widget build(BuildContext context) {
    final missing = driverDocuments.keys
        .where((k) => !optionalDocuments.contains(k) && !uploaded.contains(k))
        .map((k) => driverDocuments[k])
        .toList();

    return Panel(
      child: Row(
        children: [
          const Icon(Icons.fact_check_outlined, color: AppColors.action),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              missing.isEmpty
                  ? 'Revisa los documentos y decide.'
                  : 'Falta: ${missing.join(', ')}.',
            ),
          ),

          OutlinedButton(
            onPressed: () => _reject(context),

            child: const Text('Rechazar'),
          ),

          const SizedBox(width: 8),

          OutlinedButton(
            onPressed: () => _observe(context),

            child: const Text('Observar'),
          ),

          const SizedBox(width: 8),

          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.positive),

            onPressed: missing.isEmpty ? () => _approve(context) : null,

            child: const Text('Aprobar'),
          ),
        ],
      ),
    );
  }
}

/// RF-C25: what the driver asks to change, next to what is approved now,

/// with the new photos; support approves or rejects it with the reason.

class _ChangeReview extends StatelessWidget {
  const _ChangeReview({
    required this.driverId,

    required this.driver,

    required this.change,

    required this.canDecide,
  });

  final String driverId;

  final Map<String, dynamic> driver;

  final Map<String, dynamic> change;

  final bool canDecide;

  static String _show(String field, Object? value) => switch (field) {
    'helmet' => value == true ? 'Sí' : 'No',

    'soatExpires' || 'licenseExpires' => date(value),

    _ => value?.toString() ?? '—',
  };

  Future<void> _approve(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text('¿Aprobar el cambio?'),

        content: const SizedBox(
          width: 440,

          child: Text(
            'Revisaste que las fotos nuevas se leen, que los documentos están '
            'vigentes y a nombre del conductor (RN-20, RN-21). Desde ahora '
            'los pasajeros verán los datos nuevos.',
          ),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),

            child: const Text('Cancelar'),
          ),

          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.positive),

            onPressed: () => Navigator.pop(context, true),

            child: const Text('Aprobar'),
          ),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    await runAction(
      context,

      () => call('reviewDriverChange', {
        'driverId': driverId,

        'decision': 'approve',
      }),

      done: 'Cambio aprobado',
    );
  }

  Future<void> _reject(BuildContext context) async {
    final reason = await askReason(
      context,

      title: 'Rechazar el cambio',

      message:
          'El conductor verá el motivo y sigue con sus datos aprobados. '
          'Puede enviarlo de nuevo.',

      confirm: 'Rechazar',

      danger: true,
    );

    if (reason == null || !context.mounted) return;

    await runAction(
      context,

      () => call('reviewDriverChange', {
        'driverId': driverId,

        'decision': 'reject',

        'reason': reason,
      }),

      done: 'Cambio rechazado',
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final kind = driverChangeKinds[change['kind']] ?? 'Cambio de datos';

    final status = change['status'];

    if (status != 'in_review') {
      // The last decision, for the record.

      return Container(
        padding: const EdgeInsets.all(14),

        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,

          borderRadius: BorderRadius.circular(12),
        ),

        child: Text(
          'Último cambio de datos: $kind · '
          '${status == 'approved' ? 'aprobado' : 'rechazado'} '
          '${dateTime(change['reviewedAt'])}'
          '${change['reviewNote'] == null ? '' : '. Motivo: ${change['reviewNote']}'}',

          style: text.bodySmall,
        ),
      );
    }

    final fields = Map<String, dynamic>.from(change['fields'] as Map? ?? {});

    final photos = Map<String, dynamic>.from(change['docs'] as Map? ?? {});

    return Panel(
      title: 'Cambio de datos por revisar: $kind',

      trailing: Text(
        'Enviado ${ago(change['submittedAt'])} · sigue trabajando con los '
        'datos aprobados',

        style: text.bodySmall?.copyWith(color: AppColors.muted),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          for (final e in driverChangeFields.entries)
            if (fields.containsKey(e.key))
              Fact(
                e.value,

                '${_show(e.key, driver[e.key])}  →  '
                '${_show(e.key, fields[e.key])}',
              ),

          if (photos.isNotEmpty) ...[
            const SizedBox(height: 12),

            Wrap(
              spacing: 12,

              runSpacing: 12,

              children: [
                for (final doc in photos.keys)
                  _DocumentTile(
                    driverId: driverId,

                    doc: doc,

                    label: 'Nueva: ${driverDocuments[doc] ?? doc}',

                    uploaded: true,

                    observed: false,

                    change: true,
                  ),
              ],
            ),
          ],

          if (canDecide) ...[
            const SizedBox(height: 16),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,

              children: [
                OutlinedButton(
                  onPressed: () => _reject(context),

                  child: const Text('Rechazar'),
                ),

                const SizedBox(width: 8),

                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.positive,
                  ),

                  onPressed: () => _approve(context),

                  child: const Text('Aprobar cambio'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One document: loaded only when support opens it (section 11.2).

class _DocumentTile extends StatefulWidget {
  const _DocumentTile({
    required this.driverId,

    required this.doc,

    required this.label,

    required this.uploaded,

    required this.observed,

    this.change = false,
  });

  final String driverId;

  final String doc;

  final String label;

  final bool uploaded;

  final bool observed;

  /// The new photo of a change under review (RF-C25).

  final bool change;

  @override
  State<_DocumentTile> createState() => _DocumentTileState();
}

class _DocumentTileState extends State<_DocumentTile> {
  Uint8List? _bytes;

  bool _loading = false;

  Future<void> _open() async {
    if (_bytes != null) return _zoom();

    setState(() => _loading = true);

    final result = await runAction(
      context,

      () => call('driverDocument', {
        'driverId': widget.driverId,

        'doc': widget.doc,

        if (widget.change) 'change': true,
      }),
    );

    if (!mounted) return;

    setState(() {
      _loading = false;

      if (result != null) _bytes = base64Decode(result['base64'] as String);
    });
  }

  void _zoom() => showDialog<void>(
    context: context,

    builder: (context) => Dialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,

        children: [
          ListTile(
            title: Text(widget.label),

            trailing: IconButton(
              icon: const Icon(Icons.close),

              onPressed: () => Navigator.pop(context),
            ),
          ),

          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900, maxHeight: 700),

            child: InteractiveViewer(child: Image.memory(_bytes!)),
          ),

          const SizedBox(height: 12),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return SizedBox(
      width: 200,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          InkWell(
            onTap: widget.uploaded && !_loading ? _open : null,

            borderRadius: BorderRadius.circular(12),

            child: Container(
              height: 130,

              clipBehavior: Clip.antiAlias,

              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,

                borderRadius: BorderRadius.circular(12),

                border: Border.all(
                  color: widget.observed ? AppColors.action : AppColors.border,

                  width: widget.observed ? 1.5 : 1,
                ),
              ),

              child: _loading
                  ? const LoadingBox(height: 130)
                  : _bytes != null
                  ? Image.memory(_bytes!, fit: BoxFit.cover, width: 200)
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,

                        children: [
                          Icon(
                            widget.uploaded
                                ? Icons.visibility_outlined
                                : Icons.hide_image_outlined,

                            color: AppColors.muted,
                          ),

                          const SizedBox(height: 6),

                          Text(
                            widget.uploaded ? 'Ver' : 'No enviado',

                            style: text.bodySmall?.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            widget.label,

            style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),

          if (widget.observed)
            Text(
              'Observado',

              style: text.bodySmall?.copyWith(color: AppColors.action),
            ),
        ],
      ),
    );
  }
}

/// The driver's balance and its moves (RF-C09, RF-S25).

class _DriverMoney extends ConsumerWidget {
  const _DriverMoney({required this.driverId, required this.balance});

  final String driverId;

  final num? balance;

  Future<void> _adjust(BuildContext context) async {
    final amount = TextEditingController();

    final confirmed = await askReasonAndCode(
      context,

      title: 'Ajustar saldo',

      message:
          'Positivo suma y negativo resta. Un administrador ajusta hasta '
          'S/ 50; más lo aprueba el dueño.',

      extra: Padding(
        padding: const EdgeInsets.only(bottom: 12),

        child: TextField(
          controller: amount,

          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,

            signed: true,
          ),

          decoration: const InputDecoration(
            labelText: 'Monto (S/)',

            hintText: 'Ej. 10 o -5.50',
          ),
        ),
      ),
    );

    if (confirmed == null || !context.mounted) return;

    final value = double.tryParse(amount.text.replaceAll(',', '.'));

    if (value == null) {
      showMessage(context, 'Escribe el monto con números', error: true);

      return;
    }

    await runAction(
      context,

      () => call('adjustBalance', {
        'driverId': driverId,

        'amount': value,

        'reason': confirmed.reason,

        'otp': confirmed.code,
      }),

      done: 'Saldo ajustado',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffProvider);

    final text = Theme.of(context).textTheme;

    final moves = db
        .collection('walletMoves')
        .where('driverId', isEqualTo: driverId)
        .orderBy('at', descending: true)
        .limit(12);

    return Panel(
      title: 'Saldo MotoYa',

      trailing: staff.role.manages
          ? TextButton(
              onPressed: () => _adjust(context),

              child: const Text('Ajustar'),
            )
          : null,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            soles(balance),

            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
          ),

          const SizedBox(height: 12),

          StreamBuilder(
            stream: moves.snapshots(),

            builder: (context, snap) {
              final docs = snap.data?.docs;

              if (docs == null) return const LoadingBox(height: 60);

              if (docs.isEmpty) {
                return Text(
                  'Sin movimientos',

                  style: text.bodyMedium?.copyWith(color: AppColors.muted),
                );
              }

              return Column(children: [for (final m in docs) _MoveLine(m)]);
            },
          ),
        ],
      ),
    );
  }
}

class _MoveLine extends StatelessWidget {
  const _MoveLine(this.move);

  final PanelQueryDocument<Map<String, dynamic>> move;

  @override
  Widget build(BuildContext context) {
    final m = move.data();

    final amount = (m['amount'] as num? ?? 0).toDouble();

    final label = switch (m['type']) {
      'topup' => 'Recarga',

      'commission' => 'Comisión',

      'adjustment' => 'Ajuste',

      _ => 'Movimiento',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),

      child: Row(
        children: [
          Expanded(child: TwoLines(label, dateTime(m['at']))),

          Text(
            '${amount >= 0 ? '+' : '−'} ${soles(amount.abs())}',

            style: TextStyle(
              fontWeight: FontWeight.w600,

              color: amount >= 0 ? AppColors.positive : AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// Who looked at this driver's personal data, when and why (10.2). Only

/// the owner sees the whole history.

class _DataAccess extends StatelessWidget {
  const _DataAccess({required this.driverId});

  final String driverId;

  static const _actions = {
    'reveal_identity': 'Vio DNI y celular',

    'reveal_phone': 'Vio el celular',

    'view_document': 'Vio un documento',
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Panel(
      title: 'Quién vio sus datos',

      padding: EdgeInsets.zero,

      child: StreamBuilder(
        stream: db
            .collection('audit')
            .where('targetId', isEqualTo: driverId)
            .orderBy('at', descending: true)
            .limit(50)
            .snapshots(),

        builder: (context, snap) {
          final docs = snap.data?.docs
              .where((a) => _actions.containsKey(a.data()['action']))
              .toList();

          if (docs == null) return const LoadingBox(height: 60);

          if (docs.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(20),

              child: Text(
                'Nadie vio sus datos personales todavía',

                style: text.bodyMedium?.copyWith(color: AppColors.muted),
              ),
            );
          }

          return RowTable(
            columns: const ['Fecha y hora', 'Quién', 'Qué vio', 'Motivo'],

            flex: const [2, 2, 2, 4],

            rows: [
              for (final a in docs)
                [
                  Text(dateTime(a.data()['at'])),

                  TwoLines(
                    a.data()['actorName'] as String? ?? '—',

                    Role.parse(a.data()['actorRole'])?.label ?? '',
                  ),

                  Text(_actions[a.data()['action']]!),

                  Text(a.data()['reason'] as String? ?? '—'),
                ],
            ],
          );
        },
      ),
    );
  }
}
