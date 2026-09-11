import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  static Future<bool> requestBluetoothPermissions() async {
    if (kIsWeb) return true; // Permissions not handled via permission_handler on Web
    // Requesting core permissions for BT and Location
    // (Location is needed for scanning on many Android versions)
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();

    final scanStatus = statuses[Permission.bluetoothScan] ?? await Permission.bluetoothScan.status;
    final connectStatus = statuses[Permission.bluetoothConnect] ?? await Permission.bluetoothConnect.status;
    final locationStatus = statuses[Permission.location] ?? await Permission.location.status;
    
    // Return true if both BT permissions are granted. 
    // Location is strongly recommended for scanning.
    return scanStatus.isGranted && connectStatus.isGranted && locationStatus.isGranted;
  }

  static Future<bool> requestLocationPermissions() async {
    final status = await Permission.location.request();
    return status.isGranted;
  }
  
  static Future<bool> isBluetoothGranted() async {
    return await Permission.bluetoothScan.isGranted && 
           await Permission.bluetoothConnect.isGranted;
  }
}
