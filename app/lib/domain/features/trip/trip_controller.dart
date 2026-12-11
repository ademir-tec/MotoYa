enum TripPhase {
  none,

  enRoute,

  waiting,

  onTrip,

  finished,

  noShow,

  driverCancelled,
}

/// Seconds the passenger has to answer "¿Todo bien?" before the SOS goes

/// off by itself (section 4.9).

const safetyCheckSeconds = 60;
