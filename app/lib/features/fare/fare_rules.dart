/// Fare rules from section 4.1 of the requirements document.
///
/// The app uses them only to show a preview. The server recomputes the fare
/// and rejects any offer outside the bounds (section 11.2), so a modified app
/// cannot change what a trip costs.
abstract final class FareRules {
  /// RN-01.
  static const pricePerKm = 2.40;

  /// RN-04.
  static const minimumFare = 3.00;

  /// RN-60: from 11:00 p. m. to 4:30 a. m.
  static const nightSurcharge = 2.00;

  /// RN-02.
  static const step = 0.50;

  /// RN-03: the offer must stay between 70% and 200% of the recommendation.
  static const minFactor = 0.7;
  static const maxFactor = 2.0;

  static bool isNight(DateTime time) {
    final minutes = time.hour * 60 + time.minute;
    return minutes >= 23 * 60 || minutes < 4 * 60 + 30;
  }

  static double recommended(double km, DateTime at) {
    var fare = _roundToTenth(km * pricePerKm);
    if (isNight(at)) fare += nightSurcharge;
    return _roundToTenth(fare < minimumFare ? minimumFare : fare);
  }

  static ({double min, double max}) bounds(double recommended) {
    final low = _roundToTenth(recommended * minFactor);
    return (
      min: low < minimumFare ? minimumFare : low,
      max: _roundToTenth(recommended * maxFactor),
    );
  }

  static double _roundToTenth(double value) => (value * 10).round() / 10;
}

/// Formats soles the way Peruvian apps show them: S/ 7.80.
String formatSoles(double amount) => 'S/ ${amount.toStringAsFixed(2)}';
