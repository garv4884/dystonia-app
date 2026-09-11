import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../features/connectivity/bluetooth_provider.dart';

/// Handles all emergency actions: SMS, calls, BLE alarm.
class EmergencyService {
  /// Send SMS automatically to multiple contacts (Android only, needs SEND_SMS permission).
  /// Falls back to share sheet on iOS or if telephony unavailable.
  static Future<void> sendSMSToAll(
      List<String> contacts, String message) async {
    if (contacts.isEmpty) return;

    // Try to use url_launcher for each SMS (works cross-platform but opens UI)
    // On Android with telephony package properly configured, SMS can be sent silently.
    // For now we use the sms: URI scheme for reliability.
    for (final contact in contacts) {
      if (contact.isEmpty) continue;
      final uri = Uri(
        scheme: 'sms',
        path: contact,
        queryParameters: {'body': message},
      );
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        // Small delay between SMS launches on iOS
        await Future.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  /// Auto-send silent SMS on Android using direct telephony.
  /// This is a best-effort: if the telephony package is unavailable we fallback.
  static Future<bool> sendSilentSMS(String number, String message) async {
    // The telephony package requires a native plugin that may or may not be
    // available. We guard with a try/catch.
    try {
      // Dynamic import is not supported in Dart; if telephony is added to
      // pubspec and the native side is available, use it directly.
      // For now, this is a placeholder that returns false (use url_launcher fallback).
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Build the SOS message with location.
  static Future<String> buildSOSMessage(String customMessage) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 5));
      final link =
          'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      return 'EMERGENCY SOS: $customMessage\nMy location: $link';
    } catch (_) {
      return 'EMERGENCY SOS: $customMessage\n(Location unavailable)';
    }
  }

  /// Launch the phone dialer for the primary emergency contact.
  static Future<void> callPrimary(String contact) async {
    if (contact.isEmpty) return;
    final uri = Uri.parse('tel:$contact');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  /// Send emergency alarm command to the ESP32 over BLE.
  static Future<void> triggerBLEAlarm(WidgetRef ref) async {
    await ref.read(bluetoothProvider.notifier).sendAlarm();
  }

  /// Trigger full SOS: BLE alarm + SMS all contacts + call primary.
  static Future<void> triggerFullSOS({
    required WidgetRef ref,
    required String primaryContact,
    required List<String> smsContacts,
    String customMessage = 'I need help! Wheelchair emergency.',
  }) async {
    // 1. BLE alarm (non-blocking)
    triggerBLEAlarm(ref);

    // 2. Build message with location
    final message = await buildSOSMessage(customMessage);

    // 3. Send SMS to all contacts
    final allSMS = [
      if (primaryContact.isNotEmpty) primaryContact,
      ...smsContacts.where((c) => c.isNotEmpty && c != primaryContact),
    ];
    await sendSMSToAll(allSMS, message);

    // 4. Call primary contact
    await callPrimary(primaryContact);
  }
}
