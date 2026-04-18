import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/app_colors.dart';
import '../connectivity/bluetooth_provider.dart';
import '../../core/vibration_service.dart';
import '../../providers/settings_provider.dart';

class EmergencyPage extends ConsumerWidget {
  const EmergencyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final btState = ref.watch(bluetoothProvider);
    final settings = ref.watch(settingsProvider);
    final isFlipped = btState.hardwareStatus['flip'] ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Assistance'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 40),
            _buildSOSButton(context, ref, isFlipped, settings.emergencyContact),
            const SizedBox(height: 40),
            _buildEmergencyActions(context, ref, settings.emergencyContact),
          ],
        ),
      ),
    );
  }

  Widget _buildSOSButton(BuildContext context, WidgetRef ref, bool active, String contact) {
    return Center(
      child: Column(
        children: [
          Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.error.withOpacity(0.1),
              border: Border.all(color: AppColors.error.withOpacity(0.3), width: 2),
            ),
            child: Center(
              child: GestureDetector(
                onLongPress: () => _triggerSOS(context, contact),
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.error,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.error.withOpacity(0.4),
                        blurRadius: 30,
                        spreadRadius: 10,
                      ),
                    ],
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_active, color: Colors.white, size: 64),
                      SizedBox(height: 12),
                      Text(
                        'SOS',
                        style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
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
          if (active)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning, color: Colors.white),
                    SizedBox(width: 8),
                    Text('FLIP DETECTED!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmergencyActions(BuildContext context, WidgetRef ref, String contact) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Emergency Actions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _actionTile(
            Icons.call, 
            'Call Emergency Contact', 
            contact.isEmpty ? 'Setup in Settings' : 'Call $contact', 
            () => _callContact(contact)
          ),
          _actionTile(
            Icons.my_location, 
            'Share Live Location', 
            'Send GPS coordinates to family', 
            () => _shareLocation()
          ),
          _actionTile(
            Icons.volume_up, 
            'Trigger Loud Alarm', 
            'Sound local alarm on chair', 
            () => VibrationService.alarm()
          ),
        ],
      ),
    );
  }

  void _triggerSOS(BuildContext context, String contact) {
    VibrationService.alarm();
    _shareLocation();
    if (contact.isNotEmpty) {
      _callContact(contact);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(contact.isNotEmpty 
        ? 'SOS Triggered! Location shared and call initiated.' 
        : 'SOS Triggered! Location shared. (Setup contact in settings)')),
    );
  }

  Future<void> _callContact(String contact) async {
    if (contact.isEmpty) return;
    final Uri url = Uri.parse('tel:$contact');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  Future<void> _shareLocation() async {
    try {
      Position position = await Geolocator.getCurrentPosition();
      final String mapsLink = 'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      await Share.share('EMERGENCY: I need help! My current wheelchair location is: $mapsLink');
    } catch (e) {
      await Share.share('EMERGENCY: I need help! (Location unavailable)');
    }
  }

  Widget _actionTile(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: TextStyle(color: Colors.white.withOpacity(0.5))),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
