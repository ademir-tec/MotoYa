import 'package:motoya_admin/composition/reports.dart';
import 'package:motoya_admin/presentation/core/format.dart';
import 'package:motoya_admin/presentation/core/period_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/core/period.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/domain/features/finance_screen.dart';
import 'package:motoya_admin/presentation/core/period.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/features/dashboard_screen.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RF-S31, RF-S32, RF-S34: money in and out for any day, week, month or

/// year; the owner records expenses; everything exports to Excel.

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  Period _period = Period.current(PeriodKind.month);

  bool _exporting = false;

  PanelInstant _ts(DateTime d) => PanelInstant.fromDate(d);

  PanelQuery<Map<String, dynamic>> _inPeriod(String collection, String field) =>
      db
          .collection(collection)
          .where(field, isGreaterThanOrEqualTo: _ts(_period.start))
          .where(field, isLessThan: _ts(_period.end))
          .orderBy(field, descending: true);

  Future<void> _addExpense() async {
    final added = await showDialog<bool>(
      context: context,

      builder: (_) => const _ExpenseDialog(),
    );

    if (added == true && mounted) showMessage(context, 'Gasto registrado');
  }

  Future<void> _deleteExpense(String id, String concept) async {
    final reason = await askReason(
      context,

      title: 'Eliminar "$concept"',

      message: 'El historial guarda el gasto eliminado.',

      confirm: 'Eliminar',

      danger: true,
    );

    if (reason == null || !mounted) return;

    await runAction(
      context,

      () => call('deleteExpense', {'id': id, 'reason': reason}),

      done: 'Gasto eliminado',
    );
  }

  /// Every sheet a contador asks for, read fresh from the server.

  Future<void> _export() async {
    // RF-S34: exporting asks the authenticator code and stays recorded.

    final code = await askCode(
      context,

      title: 'Exportar a Excel',

      message: 'Queda en el historial.',

      confirm: 'Exportar',
    );

    if (code == null || !mounted) return;

    setState(() => _exporting = true);

    try {
      await call('logExport', {'period': _period.label, 'otp': code});

      final results = await Future.wait([
        _inPeriod('walletMoves', 'at').get(),

        _inPeriod('topUps', 'createdAt').get(),

        _inPeriod('expenses', 'date').get(),
      ]);

      final moves = results[0].docs.map((d) => d.data()).toList();

      final topUps = results[1].docs.map((d) => d.data()).toList();

      final expenses = results[2].docs.map((d) => d.data()).toList();

      double total(Iterable<Map<String, dynamic>> rows) =>
          rows.fold(0, (s, r) => s + (r['amount'] as num? ?? 0));

      final commissions = -total(moves.where((m) => m['type'] == 'commission'));

      final received = total(topUps.where((t) => t['status'] == 'confirmed'));

      final adjustments = total(moves.where((m) => m['type'] == 'adjustment'));

      final spent = total(expenses);

      final report = ref
          .read(reportWriterFactoryProvider)
          .create(title: 'MotoYa · Reporte financiero', period: _period.label);

      report.sheet(
        'Resumen',

        ['Concepto', 'Monto (S/)', 'Detalle'],

        [
          [
            'Ganancias (comisiones)',

            commissions,

            '${moves.where((m) => m['type'] == 'commission').length} viajes',
          ],

          ['Gastos', -spent, '${expenses.length} gastos registrados'],

          ['Resultado', commissions - spent, 'Ganancias menos gastos'],

          [
            'Recargas confirmadas',

            received,

            '${topUps.where((t) => t['status'] == 'confirmed').length} recargas por Yape o Plin',
          ],

          [
            'Ajustes manuales de saldo',

            adjustments,

            'Con motivo en el historial',
          ],
        ],

        widths: [30, 18, 40],
      );

      report.sheet(
        'Movimientos',

        [
          'Fecha',

          'Tipo',

          'Conductor',

          'Monto (S/)',

          'Saldo después (S/)',

          'Viaje o recarga',

          'Motivo',
        ],

        [
          for (final m in moves)
            [
              asDate(m['at']),

              moduleFinanceScreenMoveTypes[m['type']] ?? m['type'],

              m['driverName'] ?? m['driverId'],

              (m['amount'] as num?)?.toDouble() ?? 0,

              (m['balanceAfter'] as num?)?.toDouble(),

              m['tripId'] ?? m['topUpId'],

              m['reason'],
            ],
        ],

        widths: [18, 12, 22, 14, 18, 18, 40],

        totals: [null, 'Total', null, total(moves), null, null, null],
      );

      report.sheet(
        'Recargas',

        [
          'Fecha',

          'Conductor',

          'Placa',

          'Medio',

          'N.º de operación',

          'Estado',

          'Monto (S/)',

          'Motivo del rechazo',
        ],

        [
          for (final t in topUps)
            [
              asDate(t['createdAt']),

              t['driverName'],

              t['plate'],

              t['method'] == 'plin' ? 'Plin' : 'Yape',

              t['operationCode'],

              switch (t['status']) {
                'confirmed' => 'Confirmada',

                'rejected' => 'Rechazada',

                _ => 'Pendiente',
              },

              (t['amount'] as num?)?.toDouble() ?? 0,

              t['reason'],
            ],
        ],

        widths: [18, 22, 11, 9, 17, 13, 14, 40],

        totals: [
          null,

          'Total confirmado',

          null,

          null,

          null,

          null,

          received,

          null,
        ],
      );

      report.sheet(
        'Gastos',

        ['Fecha', 'Categoría', 'Concepto', 'Monto (S/)', 'Registrado por'],

        [
          for (final e in expenses)
            [
              asDate(e['date']),

              expenseCategories[e['category']] ?? e['category'],

              e['concept'],

              (e['amount'] as num?)?.toDouble() ?? 0,

              e['byName'],
            ],
        ],

        widths: [18, 22, 40, 14, 20],

        totals: [null, 'Total', null, spent, null],
      );

      final stamp = switch (_period.kind) {
        PeriodKind.day => DateFormat('yyyy-MM-dd').format(_period.start),

        PeriodKind.week =>
          'semana-${DateFormat('yyyy-MM-dd').format(_period.start)}',

        PeriodKind.month => DateFormat('yyyy-MM').format(_period.start),

        PeriodKind.year => '${_period.start.year}',
      };

      report.download('MotoYa-finanzas-$stamp.xlsx');
    } on ActionFailure catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } on Object catch (e) {
      if (mounted) showMessage(context, 'No se pudo exportar: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(staffProvider).role == Role.owner;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        PageHeader(
          title: 'Finanzas',

          subtitle: 'Ganancias, gastos y movimientos de saldo',

          actions: [
            OutlinedButton.icon(
              onPressed: _exporting ? null : _export,

              icon: _exporting
                  ? const SizedBox(
                      width: 16,

                      height: 16,

                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download, size: 18),

              label: const Text('Exportar a Excel'),
            ),
          ],
        ),

        PeriodPicker(
          period: _period,

          onChanged: (p) => setState(() => _period = p),
        ),

        const SizedBox(height: 16),

        StreamBuilder(
          stream: _inPeriod('walletMoves', 'at').snapshots(),

          builder: (context, moveSnap) => StreamBuilder(
            stream: _inPeriod('expenses', 'date').snapshots(),

            builder: (context, expenseSnap) {
              final error = moveSnap.error ?? expenseSnap.error;

              if (error != null) {
                return Panel(child: Text('No se pudo cargar: $error'));
              }

              final moves = moveSnap.data?.docs;

              final expenses = expenseSnap.data?.docs;

              if (moves == null || expenses == null) return const LoadingBox();

              double total(
                Iterable<PanelQueryDocument<Map<String, dynamic>>> d,
              ) => d.fold(0, (s, m) => s + (m.data()['amount'] as num? ?? 0));

              final commissions = -total(
                moves.where((m) => m.data()['type'] == 'commission'),
              );

              final topUps = total(
                moves.where((m) => m.data()['type'] == 'topup'),
              );

              final spent = total(expenses);

              final result = commissions - spent;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,

                children: [
                  Grid(
                    children: [
                      Metric(
                        label: 'Ganancias (comisiones)',

                        value: soles(commissions),

                        hint: 'Ingreso de MotoYa',

                        tone: AppColors.positive,
                      ),

                      Metric(
                        label: 'Gastos',

                        value: soles(spent),

                        hint: '${expenses.length} registrados',
                      ),

                      Metric(
                        label: 'Resultado',

                        value: soles(result),

                        hint: 'Ganancias menos gastos',

                        tone: result >= 0 ? AppColors.positive : AppColors.sos,
                      ),

                      Metric(
                        label: 'Recargas recibidas',

                        value: soles(topUps),

                        hint: 'Por Yape y Plin',
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  Panel(
                    title: 'Gastos',

                    trailing: owner
                        ? TextButton.icon(
                            onPressed: _addExpense,

                            icon: const Icon(Icons.add, size: 18),

                            label: const Text('Agregar gasto'),
                          )
                        : null,

                    padding: EdgeInsets.zero,

                    child: RowTable(
                      columns: const [
                        'Fecha',

                        'Categoría',

                        'Concepto',

                        'Monto',

                        '',
                      ],

                      flex: const [2, 2, 4, 2, 1],

                      empty: 'Sin gastos en este periodo',

                      rows: [
                        for (final e in expenses)
                          [
                            Text(date(e.data()['date'])),

                            Text(
                              expenseCategories[e.data()['category']] ??
                                  '${e.data()['category']}',
                            ),

                            TwoLines(
                              e.data()['concept'] as String? ?? '',

                              'Por ${e.data()['byName'] ?? '—'}',
                            ),

                            Text(soles(e.data()['amount'] as num?)),

                            Align(
                              alignment: Alignment.centerRight,

                              child: owner
                                  ? IconButton(
                                      tooltip: 'Eliminar',

                                      icon: const Icon(
                                        Icons.delete_outline,

                                        size: 20,
                                      ),

                                      onPressed: () => _deleteExpense(
                                        e.id,

                                        e.data()['concept'] as String? ?? '',
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  Panel(
                    title: 'Movimientos de saldo',

                    trailing: Text(
                      moves.length > 200
                          ? 'Los últimos 200 de ${moves.length}; todo va en el Excel'
                          : '${moves.length} movimientos',

                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),

                    padding: EdgeInsets.zero,

                    child: RowTable(
                      columns: const ['Fecha', 'Tipo', 'Conductor', 'Monto'],

                      flex: const [2, 2, 3, 2],

                      empty: 'Sin movimientos en este periodo',

                      rows: [
                        for (final d in moves.take(200))
                          [
                            Text(dateTime(d.data()['at'])),

                            Text(
                              moduleFinanceScreenMoveTypes[d.data()['type']] ??
                                  '—',
                            ),

                            Text(
                              d.data()['driverName'] as String? ??
                                  d.data()['driverId'] as String? ??
                                  '—',
                            ),

                            Text(soles(d.data()['amount'] as num?)),
                          ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// RF-S32: a new expense, with its category, concept, amount and date.

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog();

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _concept = TextEditingController();

  final _amount = TextEditingController();

  String _category = 'cloud';

  DateTime _date = DateTime.now();

  bool _busy = false;

  @override
  void dispose() {
    _concept.dispose();

    _amount.dispose();

    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,

      initialDate: _date,

      firstDate: DateTime(2025),

      lastDate: DateTime.now(),
    );

    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.replaceAll(',', '.'));

    if (amount == null) {
      showMessage(context, 'Escribe el monto con números', error: true);

      return;
    }

    setState(() => _busy = true);

    final ok = await runAction(
      context,

      () => call('addExpense', {
        'category': _category,

        'concept': _concept.text.trim(),

        'amount': amount,

        'date': DateFormat('yyyy-MM-dd').format(_date),
      }),
    );

    if (!mounted) return;

    if (ok != null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar gasto'),

      content: SizedBox(
        width: 420,

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: [
            DropdownButtonFormField<String>(
              initialValue: _category,

              decoration: const InputDecoration(labelText: 'Categoría'),

              items: [
                for (final e in expenseCategories.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],

              onChanged: (v) => setState(() => _category = v ?? _category),
            ),

            const SizedBox(height: 12),

            TextField(
              controller: _concept,

              maxLength: 120,

              decoration: const InputDecoration(
                labelText: 'Concepto',

                hintText: 'Ej. Firebase de septiembre',
              ),
            ),

            const SizedBox(height: 4),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amount,

                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),

                    decoration: const InputDecoration(
                      labelText: 'Monto',

                      prefixText: 'S/ ',
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,

                    icon: const Icon(Icons.event, size: 18),

                    label: Text(DateFormat('d MMM yyyy', 'es').format(_date)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),

      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),

          child: const Text('Cancelar'),
        ),

        FilledButton(
          onPressed: _busy ? null : _save,

          child: const Text('Guardar gasto'),
        ),
      ],
    );
  }
}
