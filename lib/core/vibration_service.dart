import 'package:vibration/vibration.dart';

class VibrationService {
  static Future<void> alarm() async {
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(pattern: [500, 1000, 500, 1000, 500, 1000], intensities: [255, 255, 255, 255, 255, 255]);
    }
  }

  static Future<void> feedback() async {
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(duration: 50);
    }
  }
}
