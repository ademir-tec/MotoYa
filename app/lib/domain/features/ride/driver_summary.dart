/// Driver ranks from section 4.11. Better ranks get requests first and are
/// listed first when prices tie (RN-50 to RN-56).
enum DriverRank {
  gold('Oro'),
  silver('Plata'),
  bronze('Bronce'),
  newcomer('Nuevo');

  const DriverRank(this.label);
  final String label;
}

/// What a passenger sees about a driver in an offer (RN-55). The photo is
/// the verified selfie (RN-74); initials stand in until real photos load.
class DriverSummary {
  const DriverSummary({
    required this.id,
    required this.name,
    required this.rank,
    required this.rating,
    required this.trips,
    required this.motorbike,
    required this.color,
    required this.plate,
  });

  final String id;
  final String name;
  final DriverRank rank;
  final double rating;
  final int trips;
  final String motorbike;
  final String color;
  final String plate;

  /// All a passenger sees of the driver's name (the owner, 30 Sep 2026).
  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  /// The avatar's letter, from the first name only.
  String get initials => firstName.isEmpty ? '?' : firstName[0].toUpperCase();
}
