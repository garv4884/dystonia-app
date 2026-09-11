import 'package:shared_preferences/shared_preferences.dart';

/// Stores and retrieves per-wheelchair passwords keyed by BLE device ID (MAC).
/// Passwords are saved so the user only needs to enter them once per device.
class PasswordService {
  static const String _prefix = 'device_pwd_';
  static const String _knownDevicesKey = 'known_device_ids';

  /// Save the password for a given device ID.
  static Future<void> savePassword(String deviceId, String password) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}${deviceId}', password);
    // Track known device IDs
    final known = prefs.getStringList(_knownDevicesKey) ?? [];
    if (!known.contains(deviceId)) {
      known.add(deviceId);
      await prefs.setStringList(_knownDevicesKey, known);
    }
  }

  /// Retrieve the saved password for a device, or null if not stored.
  static Future<String?> getSavedPassword(String deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('${_prefix}${deviceId}');
  }

  /// Remove a stored password (e.g., "Forget Device").
  static Future<void> clearPassword(String deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${_prefix}${deviceId}');
    final known = prefs.getStringList(_knownDevicesKey) ?? [];
    known.remove(deviceId);
    await prefs.setStringList(_knownDevicesKey, known);
  }

  /// Get all known device IDs that have saved passwords.
  static Future<List<String>> getKnownDeviceIds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_knownDevicesKey) ?? [];
  }

  /// Check if a device has a saved password.
  static Future<bool> hasPassword(String deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey('${_prefix}${deviceId}');
  }
}
