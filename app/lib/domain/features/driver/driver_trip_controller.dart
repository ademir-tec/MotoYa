enum DriverTripPhase {
  none,

  toPickup,

  waiting,

  onTrip,

  finished,

  noShow,

  passengerCancelled,
}

/// RN-31: "Llegué" only works this close to the pickup.

const arriveWithinKm = 0.1;

/// Farther than this from the destination, finishing asks to confirm.

const finishWithinKm = 0.2;
