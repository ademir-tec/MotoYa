import 'package:motoya_admin/presentation/core/period_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/format.dart';
import 'package:motoya_admin/domain/core/period.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/domain/features/dashboard_screen.dart';
import 'package:motoya_admin/domain/shared/charts.dart';
import 'package:motoya_admin/presentation/core/period.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/charts.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RF-S15: what needs attention now, how many passengers there are and,

/// for the owner and the accountant, the money of any day, week, month or

/// year.

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Period _period = Period.current(PeriodKind.month);

  late Future<ModuleDashboardScreenMoney> _money = _loadMoney(_period);

  late Future<ModuleDashboardScreenPeople> _people = _loadPeople(_period);

  void _choose(Period period) => setState(() {
    _period = period;

    final role = ref.read(staffProvider).role;

    if (role.seesMoney) _money = _loadMoney(period);

    if (role.supports) _people = _loadPeople(period);
  });

  @override
  Widget build(BuildContext context) {
    final staff = ref.watch(staffProvider);

    final hour = DateTime.now().hour;

    final greeting = hour < 12
        ? 'Buenos días'
        : hour < 19
        ? 'Buenas tardes'
        : 'Buenas noches';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        PageHeader(
          title: '$greeting, ${staff.name.split(' ').first}',

          subtitle: Period.current(PeriodKind.day).label,

          actions: [
            OutlinedButton.icon(
              onPressed: () => _choose(_period),

              icon: const Icon(Icons.refresh, size: 18),

              label: const Text('Actualizar'),
            ),
          ],
        ),

        if (staff.role == Role.owner) const _SecurityAlerts(),

        if (staff.role.supports) ...[
          const _SectionTitle('Para atender ahora'),

          const _Queues(),

          const SizedBox(height: 28),
        ],

        const _SectionTitle('Resumen'),

        Align(
          alignment: Alignment.centerLeft,
          child: PeriodPicker(period: _period, onChanged: _choose),
        ),

        const SizedBox(height: 4),

        if (staff.role.supports)
          FutureBuilder(
            future: _people,

            builder: (context, snap) => _PeopleView(
              people: snap.data,

              error: snap.error,

              period: _period,
            ),
          ),

        if (staff.role.seesMoney) ...[
          const SizedBox(height: 16),

          FutureBuilder(
            future: _money,

            builder: (context, snap) {
              if (snap.hasError) {
                return Panel(
                  child: Text(
                    'No se pudieron cargar los números: ${snap.error}',
                  ),
                );
              }

              final money = snap.data;

              if (money == null) return const LoadingBox();

              return _MoneyView(money, _period);
            },
          ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),

    child: Text(
      text,

      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

/// Live counts of what is waiting, each one opens its list.

class _Queues extends StatelessWidget {
  const _Queues();

  @override
  Widget build(BuildContext context) {
    Widget live(
      PanelQuery<Map<String, dynamic>> query,

      Widget Function(List<PanelQueryDocument<Map<String, dynamic>>>) show,
    ) => StreamBuilder(
      stream: query.snapshots(),

      builder: (context, snap) => show(snap.data?.docs ?? const []),
    );

    return Grid(
      children: [
        live(
          db.collection('drivers').where('status', isEqualTo: 'in_review'),

          (docs) => Metric(
            label: 'Registros por revisar',

            value: '${docs.length}',

            hint: docs.isEmpty ? 'Todo al día' : 'El más antiguo primero',

            icon: Icons.how_to_reg_outlined,

            tone: docs.isEmpty ? AppColors.text : AppColors.action,

            onTap: () => context.go('/conductores'),
          ),
        ),

        live(
          db.collection('topUps').where('status', isEqualTo: 'pending'),

          (docs) => Metric(
            label: 'Recargas por confirmar',

            value: '${docs.length}',

            hint: docs.isEmpty
                ? 'Todo al día'
                : 'Total ${soles(docs.fold<num>(0, (s, d) => s + (d.data()['amount'] as num? ?? 0)))}',

            icon: Icons.account_balance_wallet_outlined,

            tone: docs.isEmpty ? AppColors.text : AppColors.action,

            onTap: () => context.go('/recargas'),
          ),
        ),

        live(
          db
              .collection('sosAlerts')
              .where('status', whereIn: ['open', 'taken']),

          (docs) => Metric(
            label: 'Alertas SOS abiertas',

            value: '${docs.length}',

            hint: docs.isEmpty ? 'Sin alertas' : 'Atender de inmediato',

            icon: Icons.sos_outlined,

            tone: docs.isEmpty ? AppColors.text : AppColors.sos,

            onTap: () => context.go('/sos'),
          ),
        ),

        live(
          db
              .collection('complaints')
              .where('status', whereIn: ['open', 'taken']),

          (docs) => Metric(
            label: 'Reclamos abiertos',

            value: '${docs.length}',

            hint: docs.isEmpty ? 'Sin reclamos' : 'Responder hoy',

            icon: Icons.report_outlined,

            onTap: () => context.go('/sos'),
          ),
        ),
      ],
    );
  }
}

Future<int> _count(PanelQuery query) async =>
    (await query.count().get()).count ?? 0;

Future<ModuleDashboardScreenPeople> _loadPeople(Period period) async {
  final users = db.collection('users');

  final counts = await Future.wait([
    _count(users),

    _count(users.where('status', isEqualTo: 'active')),

    _count(users.where('status', isEqualTo: 'suspended')),

    _count(
      users
          .where('status', isEqualTo: 'suspended')
          .where('permanent', isEqualTo: true),
    ),

    _count(
      users
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: moduleDashboardScreenTs(period.start),
          )
          .where('createdAt', isLessThan: moduleDashboardScreenTs(period.end)),
    ),
  ]);

  return ModuleDashboardScreenPeople(
    total: counts[0],

    active: counts[1],

    suspended: counts[2],

    banned: counts[3],

    joined: counts[4],
  );
}

class _PeopleView extends StatelessWidget {
  const _PeopleView({
    required this.people,

    required this.error,

    required this.period,
  });

  final ModuleDashboardScreenPeople? people;

  final Object? error;

  final Period period;

  @override
  Widget build(BuildContext context) {
    if (error != null) return Panel(child: Text('No se pudo contar: $error'));

    final p = people;

    String n(int Function(ModuleDashboardScreenPeople) of) =>
        p == null ? '…' : '${of(p)}';

    return Grid(
      perRow: 5,

      children: [
        Metric(
          label: 'Pasajeros registrados',

          value: n((p) => p.total),

          hint: 'Todas las cuentas',

          icon: Icons.people_outline,

          onTap: () => context.go('/usuarios'),
        ),

        Metric(
          label: 'Activos',

          value: n((p) => p.active),

          hint: 'Pueden pedir viajes',

          icon: Icons.check_circle_outline,

          tone: AppColors.positive,
        ),

        Metric(
          label: 'Suspendidos',

          value: n((p) => p.suspended - p.banned),

          hint: 'Por unos días',

          icon: Icons.pause_circle_outline,

          tone: const Color(0xFFB45309),
        ),

        Metric(
          label: 'Baneados',

          value: n((p) => p.banned),

          hint: 'Suspensión permanente',

          icon: Icons.block,

          tone: AppColors.sos,
        ),

        Metric(
          label: 'Nuevos',

          value: n((p) => p.joined),

          hint: switch (period.kind) {
            PeriodKind.day => 'En este día',

            PeriodKind.week => 'En esta semana',

            PeriodKind.month => 'En este mes',

            PeriodKind.year => 'En este año',
          },

          icon: Icons.person_add_alt,
        ),
      ],
    );
  }
}

/// One sum per bar, asked to the server: a whole year stays light.

Future<ModuleDashboardScreenMoney> _loadMoney(Period period) async {
  final buckets = period.buckets;

  final commissionQueries = [
    for (var i = 0; i < buckets.length; i++)
      db
          .collection('walletMoves')
          .where('type', isEqualTo: 'commission')
          .where(
            'at',
            isGreaterThanOrEqualTo: moduleDashboardScreenTs(buckets[i].$1),
          )
          .where(
            'at',

            isLessThan: moduleDashboardScreenTs(
              i + 1 < buckets.length ? buckets[i + 1].$1 : period.end,
            ),
          )
          .aggregate(sum('amount'))
          .get(),
  ];

  final topUps = db
      .collection('topUps')
      .where('status', isEqualTo: 'confirmed')
      .where(
        'reviewedAt',
        isGreaterThanOrEqualTo: moduleDashboardScreenTs(period.start),
      )
      .where('reviewedAt', isLessThan: moduleDashboardScreenTs(period.end))
      .aggregate(sum('amount'), count())
      .get();

  final expenses = db
      .collection('expenses')
      .where(
        'date',
        isGreaterThanOrEqualTo: moduleDashboardScreenTs(period.start),
      )
      .where('date', isLessThan: moduleDashboardScreenTs(period.end))
      .aggregate(sum('amount'))
      .get();

  final balances = db
      .collection('drivers')
      .where('status', isEqualTo: 'approved')
      .aggregate(sum('balance'), count())
      .get();

  final [topUpSum, expenseSum, balanceSum] = await Future.wait([
    topUps,

    expenses,

    balances,
  ]);

  final byBucket = [
    // Commissions are stored as what leaves the balance: negative.

    for (final s in await Future.wait(commissionQueries))
      -(s.getSum('amount') ?? 0).toDouble(),
  ];

  return ModuleDashboardScreenMoney(
    commissions: byBucket.fold(0, (a, b) => a + b),

    topUps: (topUpSum.getSum('amount') ?? 0).toDouble(),

    topUpCount: topUpSum.count ?? 0,

    expenses: (expenseSum.getSum('amount') ?? 0).toDouble(),

    balances: (balanceSum.getSum('balance') ?? 0).toDouble(),

    drivers: balanceSum.count ?? 0,

    byBucket: byBucket,
  );
}

class _MoneyView extends StatelessWidget {
  const _MoneyView(this.money, this.period);

  final ModuleDashboardScreenMoney money;

  final Period period;

  @override
  Widget build(BuildContext context) {
    final buckets = period.buckets;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        Grid(
          perRow: 5,

          children: [
            Metric(
              label: 'Ganancias (comisiones)',

              value: soles(money.commissions),

              hint: 'Lo que gana MotoYa',

              icon: Icons.trending_up,

              tone: AppColors.positive,
            ),

            Metric(
              label: 'Gastos',

              value: soles(money.expenses),

              hint: 'Nube, SMS, publicidad…',

              icon: Icons.receipt_long_outlined,

              onTap: () => context.go('/finanzas'),
            ),

            Metric(
              label: 'Resultado',

              value: soles(money.result),

              hint: 'Ganancias menos gastos',

              icon: Icons.balance_outlined,

              tone: money.result >= 0 ? AppColors.positive : AppColors.sos,
            ),

            Metric(
              label: 'Recargas confirmadas',

              value: soles(money.topUps),

              hint: '${money.topUpCount} por Yape o Plin',

              icon: Icons.south_west,
            ),

            Metric(
              label: 'Saldo de los conductores',

              value: soles(money.balances),

              hint: '${money.drivers} aprobados · hoy',

              icon: Icons.savings_outlined,
            ),
          ],
        ),

        const SizedBox(height: 16),

        Panel(
          title:
              'Ganancias por ${switch (period.kind) {
                PeriodKind.day => 'hora',

                PeriodKind.week || PeriodKind.month => 'día',

                PeriodKind.year => 'mes',
              }}',

          child: SizedBox(
            height: 230,

            child: BarChart(
              bars: [
                for (var i = 0; i < buckets.length; i++)
                  Bar(buckets[i].$2, money.byBucket[i]),
              ],

              format: soles,
            ),
          ),
        ),
      ],
    );
  }
}

/// Cards in rows, fewer per row on narrow windows.

class Grid extends StatelessWidget {
  const Grid({super.key, required this.children, this.perRow = 4});

  final List<Widget> children;

  final int perRow;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth > 1000
            ? perRow
            : box.maxWidth > 640
            ? 3
            : 2;

        const gap = 12.0;

        final width = (box.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,

          runSpacing: gap,

          children: [
            for (final c in children) SizedBox(width: width, child: c),
          ],
        );
      },
    );
  }
}

/// Section 10.4: what the owner should know about the team's accounts.

class _SecurityAlerts extends StatelessWidget {
  const _SecurityAlerts();

  static const _icons = {
    'new_device': Icons.devices_other,

    'off_hours': Icons.nightlight_outlined,

    'mfa_locked': Icons.lock_outline,

    'export': Icons.download,

    'pricing_change': Icons.tune,

    'many_reveals': Icons.visibility_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return StreamBuilder(
      stream: db
          .collection('alerts')
          .where('seen', isEqualTo: false)
          .orderBy('at', descending: true)
          .limit(20)
          .snapshots(),

      builder: (context, snap) {
        final alerts = snap.data?.docs ?? const [];

        if (alerts.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 28),

          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,

              borderRadius: BorderRadius.circular(14),

              border: Border.all(color: AppColors.sos.withValues(alpha: 0.4)),
            ),

            padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                Row(
                  children: [
                    const Icon(Icons.shield_outlined, color: AppColors.sos),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Text(
                        'Alertas de seguridad (${alerts.length})',

                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                    TextButton(
                      onPressed: () => runAction(
                        context,

                        () => call('markAlertsSeen'),

                        done: 'Alertas marcadas como vistas',
                      ),

                      child: const Text('Marcar como vistas'),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                for (final a in alerts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),

                    child: Row(
                      children: [
                        Icon(
                          _icons[a.data()['kind']] ?? Icons.info_outline,

                          size: 18,

                          color: AppColors.muted,
                        ),

                        const SizedBox(width: 12),

                        Expanded(
                          child: TwoLines(
                            '${a.data()['staffName'] ?? '—'}: '
                            '${a.data()['detail'] ?? ''}',

                            ago(a.data()['at']),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
