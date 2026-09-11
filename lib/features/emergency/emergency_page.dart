import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/app_colors.dart';
import '../../core/emergency_service.dart';
import '../connectivity/bluetooth_provider.dart';
import '../../providers/settings_provider.dart';

class EmergencyPage extends ConsumerWidget {
  const EmergencyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final btState = ref.watch(bluetoothProvider);
    final settings = ref.watch(settingsProvider);
    final isFlipped = btState.hardwareStatus['flip'] ?? false;
    final isConnected = btState.status == ConnectionStatus.connected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Assistance'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 40),
            _buildSOSButton(context, ref, isFlipped, settings),
            const SizedBox(height: 40),
            _buildEmergencyActions(context, ref, settings, isConnected),
          ],
        ),
      ),
    );
  }

  // ── SOS Button ────────────────────────────────────────────────────────────
  Widget _buildSOSButton(BuildContext context, WidgetRef ref, bool active,
      SettingsState settings) {
    return Center(
      child: Column(
        children: [
          Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.error.withOpacity(0.1),
              border:
                  Border.all(color: AppColors.error.withOpacity(0.3), width: 2),
            ),
            child: Center(
              child: GestureDetector(
                onLongPress: () => _triggerFullSOS(context, ref, settings),
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.error,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.error.withOpacity(0.5),
                        blurRadius: 40,
                        spreadRadius: 12,
                      ),
                    ],
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_active,
                          color: Colors.white, size: 64),
                      SizedBox(height: 10),
                      Text(
                        'SOS',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 4),
                      ),
                      Text(
                        'Hold to send alert',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            settings.primaryCallContact.isNotEmpty
                ? 'Will call ${settings.primaryCallContact}'
                : 'Set emergency contact in Settings',
            style: TextStyle(
                color: Colors.white54, fontSize: 13, fontStyle: FontStyle.italic),
          ),
          if (settings.smsContacts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'SMS to ${settings.smsContacts.length} contact(s)',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(top: 16.0),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning, color: Colors.white),
                    SizedBox(width: 8),
                    Text('FLIP DETECTED!',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Emergency Action Tiles ────────────────────────────────────────────────
  Widget _buildEmergencyActions(BuildContext context, WidgetRef ref,
      SettingsState settings, bool isConnected) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Emergency Actions',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),

          // Call primary contact
          _actionTile(
            context,
            Icons.call,
            'Call Emergency Contact',
            settings.primaryCallContact.isEmpty
                ? 'Setup in Settings'
                : 'Call ${settings.primaryCallContact}',
            () => EmergencyService.callPrimary(settings.primaryCallContact),
          ),

          // SMS all contacts
          _actionTile(
            context,
            Icons.sms,
            'Send SOS Text Messages',
            settings.smsContacts.isEmpty
                ? 'Add SMS contacts in Settings'
                : 'SMS ${settings.smsContacts.length} contact(s)',
            () async {
              final msg = await EmergencyService.buildSOSMessage(
                  'I need help! Wheelchair emergency.');
              final all = [
                if (settings.primaryCallContact.isNotEmpty)
                  settings.primaryCallContact,
                ...settings.smsContacts
                    .where((c) => c != settings.primaryCallContact),
              ];
              await EmergencyService.sendSMSToAll(all, msg);
            },
          ),

          // Share live location
          _actionTile(
            context,
            Icons.my_location,
            'Share Live Location',
            'Send GPS coordinates to family',
            () => _shareLocation(),
          ),

          // Trigger loud alarm on ESP32 chair — NO phone vibration
          _actionTile(
            context,
            Icons.volume_up,
            'Trigger Loud Alarm on Chair',
            isConnected
                ? 'Sounds buzzer on wheelchair for 5s'
                : 'Connect wheelchair first',
            isConnected
                ? () => EmergencyService.triggerBLEAlarm(ref)
                : null,
          ),
        ],
      ),
    );
  }

  // ── Full SOS Trigger ─────────────────────────────────────────────────────
  void _triggerFullSOS(
      BuildContext context, WidgetRef ref, SettingsState settings) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🚨 SOS Triggered! Sending alerts...'),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 4),
      ),
    );

    await EmergencyService.triggerFullSOS(
      ref: ref,
      primaryContact: settings.primaryCallContact,
      smsContacts: settings.smsContacts,
      customMessage: 'I need help! Wheelchair emergency.',
    );
  }

  // ── Share location (fallback) ─────────────────────────────────────────────
  Future<void> _shareLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition();
      final link =
          'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      await Share.share(
          'EMERGENCY: I need help! My wheelchair location: $link');
    } catch (_) {
      await Share.share('EMERGENCY: I need help! (Location unavailable)');
    }
  }

  // ── Action tile widget ───────────────────────────────────────────────────
  Widget _actionTile(
      BuildContext context, IconData icon, String title, String subtitle, VoidCallback? onTap) {
    final enabled = onTap != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        onTap: onTap,
        enabled: enabled,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.onSurface.withOpacity(enabled ? 0.08 : 0.03),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon,
              color: enabled ? AppColors.primary : Theme.of(context).colorScheme.onSurface.withOpacity(0.3)),
        ),
        title: Text(title,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: enabled ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onSurface.withOpacity(0.38))),
        subtitle: Text(subtitle,
            style: TextStyle(
                color: enabled
                    ? Theme.of(context).colorScheme.onSurface.withOpacity(0.5)
                    : Theme.of(context).colorScheme.onSurface.withOpacity(0.24))),
        trailing: Icon(Icons.chevron_right,
            color: enabled ? null : Theme.of(context).colorScheme.onSurface.withOpacity(0.24)),
      ),
    );
  }
}
