import 'package:flutter/material.dart';

class AppColors {
  static const Color primary = Color(0xFF00ADB5);
  static const Color accent = Color(0xFF00ADB5);
  
  // Dark mode colors
  static const Color backgroundDark = Color(0xFF222831);
  static const Color surfaceDark = Color(0xFF393E46);
  static const Color onPrimaryDark = Colors.white;
  static const Color onBackgroundDark = Color(0xFFEEEEEE);
  static const Color onSurfaceDark = Color(0xFFEEEEEE);
  static const Color secondaryDark = Color(0xFF393E46);

  // Light mode colors
  static const Color backgroundLight = Color(0xFFF5F5F5);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color onPrimaryLight = Colors.white;
  static const Color onBackgroundLight = Color(0xFF222831);
  static const Color onSurfaceLight = Color(0xFF222831);
  static const Color secondaryLight = Color(0xFFE0E0E0);
  
  static const Color error = Color(0xFFE94560);
  static const Color success = Color(0xFF4E9F3D);
  static const Color warning = Color(0xFFFFCC00);
  
  // Custom colors for the wheelchair app
  static const Color batteryFull = Color(0xFF4E9F3D);
  static const Color batteryMid = Color(0xFFFFCC00);
  static const Color batteryLow = Color(0xFFE94560);
  static const Color joystickBackground = Color(0xFF2D333B);
  static const Color joystickHandle = Color(0xFF00ADB5);

  // Helper getters to fallback to legacy code
  static const Color background = backgroundDark;
  static const Color surface = surfaceDark;
  static const Color onPrimary = onPrimaryDark;
  static const Color onBackground = onBackgroundDark;
  static const Color onSurface = onSurfaceDark;
  static const Color secondary = secondaryDark;
}
