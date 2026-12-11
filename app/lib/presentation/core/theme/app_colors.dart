import 'package:flutter/material.dart';

/// MotoYa palette. Source: section 8.4 of the requirements document and
/// the Stitch design system (docs/stitch/.../DESIGN.md).
abstract final class AppColors {
  /// Every button and forward action.
  static const action = Color(0xFFD9480F);

  /// Logo and brand name only.
  static const brand = Color(0xFFD92D20);

  /// SOS button and emergency alerts only.
  static const sos = Color(0xFFDC2626);

  /// Positive states: online, approved, recommended fare.
  static const positive = Color(0xFF40AD55);
  static const positiveSoft = Color(0x1F40AD55);

  /// Notice backgrounds: waiting time, surcharges, low balance.
  static const notice = Color(0xFFFFF1C2);
  static const noticeBorder = Color(0xFFFFE082);

  static const text = Color(0xFF15171C);
  static const textMuted = Color(0xFF6B7280);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF3F5F7);
  static const border = Color(0xFFE5E7EB);
  static const actionSoft = Color(0xFFFFEDD5);
}
