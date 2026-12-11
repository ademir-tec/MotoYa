/// Fare rules from section 4.1 of the requirements document.
///
/// The app uses them only to show a preview. The server recomputes the fare
/// and rejects any offer outside the bounds (section 11.2), so a modified app
/// cannot change what a trip costs.
abstract final class FareRules {
  /// RN-01: set by the owner on 26 Sep 2026.
  static const pricePerKm = 2.14;

  /// RN-04.
  static const minimumFare = 3.00;

  /// RN-60: from 11:00 p. m. to 4:30 a. m.
  static const nightSurcharge = 2.00;

  /// RN-02.
  static const step = 0.50;

  /// RN-03: the offer must stay between 70% and 200% of the recommendation.
  static const minFactor = 0.7;
  static const maxFactor = 2.0;

  /// In Lima time (UTC-5 all year) whatever the phone's time zone, like
  /// the server: a phone set to another zone must not see another price.
  static bool isNight(DateTime time) {
    final lima = time.toUtc().subtract(const Duration(hours: 5));
    final minutes = lima.hour * 60 + lima.minute;
    return minutes >= 23 * 60 || minutes < 4 * 60 + 30;
  }

  /// Rounded to the nearest S/ 0.50 (the owner, 30 Sep 2026): S/ 7.00 or
  /// S/ 7.50, never S/ 6.85, so the change is easy to give in coins.
  static double recommended(double km, DateTime at) {
    var fare = km * pricePerKm;
    if (isNight(at)) fare += nightSurcharge;
    return _roundToHalf(fare < minimumFare ? minimumFare : fare);
  }

  /// Also on S/ 0.50 steps: the lowest is 70% or a little more.
  static ({double min, double max}) bounds(double recommended) {
    final low = (recommended * minFactor * 2 - 1e-9).ceil() / 2;
    return (
      min: low < minimumFare ? minimumFare : low,
      max: _roundToHalf(recommended * maxFactor),
    );
  }

  /// Reads a price the passenger typed ("8", "8.5", "8,50", "S/ 8.50")
  /// rounded to the tenth of a sol. Null when it is not a price.
  static double? parseTyped(String raw) {
    final clean = raw
        .replaceAll(RegExp(r'[sS]/'), '')
        .replaceAll(',', '.')
        .trim();
    if (!RegExp(r'^\d{1,3}(\.\d{0,2})?$').hasMatch(clean)) return null;
    return _roundToTenth(double.parse(clean));
  }

  /// Why [offer] cannot be sent, or null when it can (RN-03, RN-04). Typed
  /// prices need not follow the S/ 0.50 steps of the buttons (RN-02).
  static String? offerError(double offer, double recommended) {
    final b = bounds(recommended);
    if (offer < b.min - 1e-9 || offer > b.max + 1e-9) {
      return 'Elige entre ${formatSoles(b.min)} y ${formatSoles(b.max)}';
    }
    return null;
  }

  static double _roundToTenth(double value) => (value * 10).round() / 10;

  static double _roundToHalf(double value) => (value * 2).round() / 2;
}

/// What MotoYa charges the driver and how drivers answer (sections 4.2 and
/// 4.3). The server charges it; the app only shows it.
abstract final class DriverRules {
  /// RN-06: a counter-offer adds up to S/ 3.00 in steps of S/ 0.50.
  static const maxCounterExtra = 3.00;
  static const counterStep = 0.50;

  /// RN-13: below this balance the driver sees a low-balance notice.
  static const lowBalance = 5.00;

  /// RN-11: S/ 0.333 per km of the planned route, set by the owner on
  /// 26 Sep 2026.
  static const commissionPerKm = 0.333;

  /// What MotoYa deducts for a trip of [km], to the cent: 3.2 km pays
  /// S/ 1.07.
  static double commission(double km) =>
      (km * commissionPerKm * 100).round() / 100;
}

/// Waiting and cancelling at the pickup point (section 4.4). The server
/// charges these; the app only shows what is coming.
abstract final class WaitRules {
  /// The driver waits this long for free after tapping "Llegué".
  static const freeWait = Duration(minutes: 5);

  /// Charged for each full minute after the free wait.
  static const ratePerMinute = 0.50;

  /// From this moment the driver may cancel with "No se presentó" and
  /// leave, because drivers cannot stay parked long in the centre; only
  /// while still within [noShowWithinMeters] of the agreed point. The
  /// passenger owes no money: it counts as a warning (RN-35). Set by the
  /// owner on 26 Sep 2026 (was 10 min).
  static const noShowAfter = Duration(minutes: 3);
  static const noShowWithinMeters = 30.0;

  static double surcharge(Duration waited) {
    final extra = waited - freeWait;
    return extra.isNegative ? 0 : extra.inMinutes * ratePerMinute;
  }
}

/// Formats soles the way Peruvian apps show them: S/ 7.80.
String formatSoles(double amount) => 'S/ ${amount.toStringAsFixed(2)}';
