import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/account/emergency_contacts.dart';
import 'package:motoya/presentation/features/account/emergency_contacts.dart';

final emergencyContactsProvider =
    NotifierProvider<EmergencyContactsController, List<EmergencyContact>>(
      EmergencyContactsController.new,
    );
