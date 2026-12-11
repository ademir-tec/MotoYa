import 'package:motoya_admin/presentation/core/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/domain/features/pricing_screen.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

class PricingScreen extends ConsumerStatefulWidget {
  const PricingScreen({super.key});

  @override
  ConsumerState<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends ConsumerState<PricingScreen> {
  final _controllers = <String, TextEditingController>{};

  bool _loaded = false;

  bool _busy = false;

  /// RN-28: while it lasts, drivers pay no commission.

  DateTimeRange? _launch;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }

    super.dispose();
  }

  void _fill(Map<String, dynamic>? data) {
    for (final f in modulePricingScreenGroups.values.expand((g) => g)) {
      final value = (data?[f.key] as num?)?.toDouble() ?? f.fallback;

      _controllers
          .putIfAbsent(f.key, TextEditingController.new)
          .text = value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString();
    }

    final start = asDate(data?['launchStart']);

    final end = asDate(data?['launchEnd']);

    _launch = start != null && end != null
        ? DateTimeRange(start: start, end: end)
        : null;

    _loaded = true;
  }

  Future<void> _pickLaunch() async {
    final now = DateTime.now();

    final picked = await showDateRangePicker(
      context: context,

      firstDate: DateTime(now.year - 1),

      lastDate: DateTime(now.year + 2),

      initialDateRange:
          _launch ??
          DateTimeRange(
            start: DateTime(now.year, now.month, now.day),

            end: DateTime(now.year, now.month, now.day + 30),
          ),

      helpText: 'Mes de lanzamiento',

      saveText: 'Listo',
    );

    if (picked != null) setState(() => _launch = picked);
  }

  Future<void> _save() async {
    final pricing = <String, double>{};

    for (final e in _controllers.entries) {
      final v = double.tryParse(e.value.text.replaceAll(',', '.'));

      if (v == null) {
        showMessage(context, 'Revisa los números', error: true);

        return;
      }

      pricing[e.key] = v;
    }

    final confirmed = await askReasonAndCode(
      context,

      title: 'Guardar cambios de tarifas',

      message:
          'Se aplican a los viajes nuevos. El historial guarda los valores '
          'anteriores y los nuevos.',

      confirm: 'Guardar',
    );

    if (confirmed == null || !mounted) return;

    setState(() => _busy = true);

    await runAction(
      context,

      () => call('updatePricing', {
        'pricing': pricing,

        'launch': _launch == null
            ? null
            : {
                'start': DateFormat('yyyy-MM-dd').format(_launch!.start),

                'end': DateFormat('yyyy-MM-dd').format(_launch!.end),
              },

        'reason': confirmed.reason,

        'otp': confirmed.code,
      }),

      done: 'Tarifas guardadas',
    );

    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(staffProvider).role == Role.owner;

    final text = Theme.of(context).textTheme;

    return StreamBuilder(
      stream: db.doc('config/pricing').snapshots(),

      builder: (context, snap) {
        if (!snap.hasData && !snap.hasError) return const LoadingBox();

        final data = snap.data?.data();

        if (!_loaded) _fill(data);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            PageHeader(
              title: 'Tarifas',

              subtitle: data?['updatedAt'] == null
                  ? 'Valores de lanzamiento'
                  : 'Último cambio: ${dateTime(data!['updatedAt'])}',

              actions: [
                if (owner)
                  FilledButton(
                    onPressed: _busy ? null : _save,

                    child: const Text('Guardar cambios'),
                  ),
              ],
            ),

            if (!owner)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),

                child: Text(
                  'Solo el dueño cambia tarifas y comisión.',

                  style: text.bodyMedium?.copyWith(color: AppColors.muted),
                ),
              ),

            _LaunchPanel(
              launch: _launch,

              enabled: owner,

              onPick: _pickLaunch,

              onOff: () => setState(() => _launch = null),
            ),

            const SizedBox(height: 16),

            for (final g in modulePricingScreenGroups.entries) ...[
              Panel(
                title: g.key,

                child: Column(
                  children: [
                    for (final f in g.value)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),

                        child: Row(
                          children: [
                            Expanded(child: TwoLines(f.label, f.hint)),

                            const SizedBox(width: 16),

                            SizedBox(
                              width: 160,

                              child: TextField(
                                controller: _controllers[f.key],

                                enabled: owner,

                                textAlign: TextAlign.end,

                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),

                                decoration: InputDecoration(
                                  prefixText: f.unit == 'S/' ? 'S/ ' : null,

                                  suffixText: f.unit == 'S/' ? null : f.unit,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
            ],
          ],
        );
      },
    );
  }
}

/// RN-28, RN-29: the dates when drivers pay no commission. Drivers see

/// "Mes de lanzamiento" and a reminder to top up 7 days before the end.

class _LaunchPanel extends StatelessWidget {
  const _LaunchPanel({
    required this.launch,

    required this.enabled,

    required this.onPick,

    required this.onOff,
  });

  final DateTimeRange? launch;

  final bool enabled;

  final VoidCallback onPick;

  final VoidCallback onOff;

  @override
  Widget build(BuildContext context) {
    final l = launch;

    final now = DateTime.now();

    final active =
        l != null &&
        !now.isBefore(l.start) &&
        now.isBefore(l.end.add(const Duration(days: 1)));

    final text = Theme.of(context).textTheme;

    final f = DateFormat("d 'de' MMMM yyyy", 'es');

    return Panel(
      title: 'Mes de lanzamiento',

      trailing: l == null
          ? const StatusChip('Apagado', color: AppColors.muted)
          : active
          ? const StatusChip('Activo: sin comisión', color: AppColors.positive)
          : StatusChip(
              now.isBefore(l.start) ? 'Programado' : 'Terminado',

              color: AppColors.action,
            ),

      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  l == null
                      ? 'Los conductores pagan la comisión por km normalmente.'
                      : 'Del ${f.format(l.start)} al ${f.format(l.end)}: '
                            'los conductores no pagan comisión ni necesitan saldo.',
                ),

                const SizedBox(height: 4),

                Text(
                  'Cambia al guardar. Queda en el historial (RN-28).',

                  style: text.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),

          if (enabled) ...[
            if (l != null)
              TextButton(onPressed: onOff, child: const Text('Apagar')),

            const SizedBox(width: 8),

            OutlinedButton.icon(
              onPressed: onPick,

              icon: const Icon(Icons.event, size: 18),

              label: Text(l == null ? 'Activar' : 'Cambiar fechas'),
            ),
          ],
        ],
      ),
    );
  }
}
