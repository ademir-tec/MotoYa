// Up to three people who get an SMS with the driver, plate and location

// when the passenger presses SOS (RF-P19, CU-06).

const maxEmergencyContacts = 3;

class EmergencyContact {
  const EmergencyContact({required this.name, required this.phone});

  final String name;

  // Nine-digit Peruvian mobile, without +51.

  final String phone;
}
