import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/vibration_logger.dart';
import '../../providers/settings_provider.dart';
import '../connectivity/bluetooth_provider.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final btState = ref.watch(bluetoothProvider);
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
      ),
      body: ListView(
        children: [
          _buildSectionHeader('Device'),
          _buildConnectivityTile(context, btState),
          _buildSectionHeader('Safety'),
          SwitchListTile(
            title: const Text('Auto-Stop on Disconnect'),
            subtitle: const Text('Chair stops immediately if Bluetooth range is exceeded'),
            value: settings.autoStop,
            onChanged: (val) => ref.read(settingsProvider.notifier).toggleAutoStop(val),
            activeColor: AppColors.primary,
          ),
          SwitchListTile(
            title: const Text('Flip Alarm Notification'),
            subtitle: const Text('Receive push notification if chair topples'),
            value: settings.flipAlarmNotify,
            onChanged: (val) => ref.read(settingsProvider.notifier).toggleFlipAlarmNotify(val),
            activeColor: AppColors.primary,
          ),
          _buildSectionHeader('Emergency Assistance'),
          ListTile(
            title: const Text('Emergency Contact'),
            subtitle: Text(settings.emergencyContact.isEmpty ? 'Not set' : settings.emergencyContact),
            leading: const Icon(Icons.contact_phone),
            trailing: const Icon(Icons.edit),
            onTap: () => _showEmergencyContactDialog(context, ref, settings.emergencyContact),
          ),
          _buildSectionHeader('Monitoring'),
          ListTile(
            title: const Text('Vibration Logs'),
            subtitle: const Text('View history of wobbles and impacts'),
            leading: const Icon(Icons.history_edu),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showVibrationLogs(context),
          ),
          _buildSectionHeader('App Info'),
          const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'Breaking The Spasms',
            applicationVersion: '1.0.0',
            applicationLegalese: '© 2026 Medical Devices Inc.',
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, top: 20, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: AppColors.primary,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildConnectivityTile(BuildContext context, BluetoothState state) {
    return ListTile(
      leading: Icon(
        state.status == ConnectionStatus.connected ? Icons.bluetooth_connected : Icons.bluetooth,
        color: state.status == ConnectionStatus.connected ? AppColors.primary : Colors.grey,
      ),
      title: const Text('Device Pairing'),
      subtitle: Text(
        state.status == ConnectionStatus.connected 
          ? 'Connected to ${state.device?.name}' 
          : 'Disconnected',
      ),
      trailing: ElevatedButton(
        onPressed: () => _showPairingDialog(context, state),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(60, 32),
        ),
        child: Text(state.status == ConnectionStatus.connected ? 'Change' : 'Pair'),
      ),
    );
  }

  void _showPairingDialog(BuildContext context, BluetoothState state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final currentState = ref.watch(bluetoothProvider);
            return Container(
              height: MediaQuery.of(context).size.height * 0.7,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Connect Wheelchair', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Select your ESP32 device from the list below:'),
                  const SizedBox(height: 20),
                  Expanded(
                    child: currentState.scanResults.isEmpty
                        ? const Center(child: Text('No devices found nearby.\nEnsure ESP32 Bluetooth is on.'))
                        : ListView.builder(
                            itemCount: currentState.scanResults.length,
                            itemBuilder: (context, index) {
                              final result = currentState.scanResults[index];
                              return ListTile(
                                leading: const Icon(Icons.bluetooth),
                                title: Text(result.device.name.isEmpty ? 'Unknown Device' : result.device.name),
                                subtitle: Text(result.device.id.toString()),
                                trailing: ElevatedButton(
                                  onPressed: () {
                                    ref.read(bluetoothProvider.notifier).connect(result.device);
                                    Navigator.pop(context);
                                  },
                                  child: const Text('Connect'),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () => ref.read(bluetoothProvider.notifier).startScan(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Refresh List'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showVibrationLogs(BuildContext context) async {
    final logs = await VibrationLogger.getLogs();
    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.8,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Vibration History',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold)),
                      TextButton.icon(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red),
                        label: const Text('Clear',
                            style: TextStyle(color: Colors.red)),
                        onPressed: () async {
                          await VibrationLogger.clearLogs();
                          setModalState(() => logs.clear());
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: logs.isEmpty
                        ? const Center(
                            child: Text('No vibration events logged.'))
                        : ListView.separated(
                            itemCount: logs.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (context, index) {
                              return ListTile(
                                leading: const Icon(Icons.vibration,
                                    color: Colors.orange),
                                title: Text(logs[index]),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showEmergencyContactDialog(BuildContext context, WidgetRef ref, String currentNumber) {
    final controller = TextEditingController(text: currentNumber);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update Emergency Contact'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Phone Number',
            hintText: '+1234567890',
            border: OutlineInputBorder(),
          ),
          keyboardType: TextInputType.phone,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              ref.read(settingsProvider.notifier).updateEmergencyContact(controller.text);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
