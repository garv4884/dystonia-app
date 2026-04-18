import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

class VibrationLogger {
  static Future<void> logVibration(double intensity) async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/vibration_logs.txt');
    final timestamp = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
    final logEntry = '[$timestamp] Wobble detected - Intensity: ${intensity.toStringAsFixed(2)}\n';
    
    await file.writeAsString(logEntry, mode: FileMode.append);
  }

  static Future<List<String>> getLogs() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/vibration_logs.txt');
      if (await file.exists()) {
        return await file.readAsLines();
      }
    } catch (e) {
      print("Error reading logs: $e");
    }
    return [];
  }

  static Future<void> clearLogs() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/vibration_logs.txt');
    if (await file.exists()) {
      await file.delete();
    }
  }
}
