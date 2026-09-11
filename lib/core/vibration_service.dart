import 'package:vibration/vibration.dart';

class VibrationService {
  /// Phone vibration feedback — only used for flip detection alert to notify
  /// the person holding the phone that something critical happened.
  /// NOTE: This is intentionally NOT used for the "Trigger Alarm" button
  ///       (which only fires the ESP32 buzzer, not the phone).
  static Future<void> flipAlert() async {
    if (await Vibration.hasVibrator()) {
      // Short double-buzz to notify the caregiver/phone holder
      Vibration.vibrate(pattern: [0, 300, 200, 300]);
    }
  }

  /// Light haptic feedback for button taps (e.g., when controls are acknowledged).
  static Future<void> feedback() async {
    if (await Vibration.hasVibrator()) {
      Vibration.vibrate(duration: 50);
    }
  }
}
