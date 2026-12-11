import 'package:motoya_admin/domain/panel_data.dart';

PanelInstant moduleDashboardScreenTs(DateTime d) => PanelInstant.fromDate(d);

/// How many passengers there are, by status (RN-37, RN-46).

class ModuleDashboardScreenPeople {
  const ModuleDashboardScreenPeople({
    required this.total,

    required this.active,

    required this.suspended,

    required this.banned,

    required this.joined,
  });

  final int total;

  final int active;

  /// Suspended, for some days or for good.

  final int suspended;

  /// Suspended with no end date.

  final int banned;

  /// Accounts created in the period.

  final int joined;
}

/// The period in numbers: what the owner and the accountant follow.

class ModuleDashboardScreenMoney {
  const ModuleDashboardScreenMoney({
    required this.commissions,

    required this.topUps,

    required this.topUpCount,

    required this.expenses,

    required this.balances,

    required this.drivers,

    required this.byBucket,
  });

  /// Commissions charged in the period: what MotoYa earns (RN-11).

  final double commissions;

  /// Top-ups confirmed in the period: money that came in by Yape or Plin.

  final double topUps;

  final int topUpCount;

  /// Expenses recorded for the period (RF-S32).

  final double expenses;

  /// What approved drivers have prepaid and not used yet (RN-15), today.

  final double balances;

  final int drivers;

  /// Commissions of each bar of the chart.

  final List<double> byBucket;

  double get result => commissions - expenses;
}
