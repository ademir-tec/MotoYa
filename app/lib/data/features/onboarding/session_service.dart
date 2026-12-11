import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/domain/features/onboarding/session_service.dart';

/// Firebase keeps the sign-in on the phone; this reads the profile that
/// goes with it, so the passenger asks for a ride without signing in again.
/// Null when nobody is signed in.
Future<SavedSession?> restoreSession() async {
  final user = FirebaseAuth.instance.currentUser;
  final phone = user?.phoneNumber;
  if (user == null || phone == null || !phone.startsWith('+51')) return null;
  final digits = phone.substring(3);
  try {
    // Firestore answers from the phone's cache when there is no signal.
    final doc = await FirebaseFirestore.instance
        .doc('users/${user.uid}')
        .get()
        .timeout(const Duration(seconds: 6));
    final data = doc.data();
    if (data == null) {
      // A cache miss cannot prove that an account has no saved profile.
      return SavedSession(
        phoneDigits: digits,
        profileLoaded: !doc.metadata.isFromCache,
      );
    }
    return SavedSession(
      phoneDigits: digits,
      name: data['name'] as String? ?? '',
      username: data['username'] as String? ?? '',
      avatarId: data['avatarId'] as String?,
    );
  } on Object catch (e) {
    // Signed in but the profile did not arrive: go on with the phone and
    // let the screens show the defaults rather than ask to sign in again.
    debugPrint('Profile did not load: $e');
    return SavedSession(phoneDigits: digits, profileLoaded: false);
  }
}
