import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/vibration_logger.dart';
import '../../providers/home_index_provider.dart';
import '../connectivity/bluetooth_provider.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final btState = ref.watch(bluetoothProvider);
    final battery = btState.hardwareStatus['battery'] ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Breaking The Spasms',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: Icon(
              btState.status == ConnectionStatus.connected
                  ? Icons.bluetooth_connected
                  : Icons.bluetooth_disabled,
              color: btState.status == ConnectionStatus.connected
                  ? AppColors.primary
                  : Colors.grey,
            ),
            // Bluetooth icon → go to Settings tab (index 3)
            onPressed: () =>
                ref.read(homeIndexProvider.notifier).setIndex(3),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatusCard(context, ref, btState),
            const SizedBox(height: 20),
            _buildBatteryCard(context, battery),
            const SizedBox(height: 20),
            const Text(
              'Quick Actions',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildQuickActionGrid(context, ref),
            const SizedBox(height: 20),
            _buildHardwareMonitor(context, btState),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
      BuildContext context, WidgetRef ref, BluetoothState state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: state.status == ConnectionStatus.connected
                    ? AppColors.primary.withOpacity(0.1)
                    : AppColors.error.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                state.status == ConnectionStatus.connected
                    ? Icons.link
                    : Icons.link_off,
                color: state.status == ConnectionStatus.connected
                    ? AppColors.primary
                    : AppColors.error,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.status == ConnectionStatus.connected
                        ? 'Chair Connected'
                        : 'Chair Disconnected',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    state.status == ConnectionStatus.connected
                        ? state.device?.name ?? 'Unknown Device'
                        : 'Pair your device in settings',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6)),
                  ),
                ],
              ),
            ),
            if (state.status == ConnectionStatus.disconnected)
              ElevatedButton(
                // Connect button → Settings tab (index 3)
                onPressed: () =>
                    ref.read(homeIndexProvider.notifier).setIndex(3),
                child: const Text('Connect'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatteryCard(BuildContext context, int level) {
    Color batteryColor = AppColors.batteryFull;
    if (level < 20) {
      batteryColor = AppColors.batteryLow;
    } else if (level < 50) {
      batteryColor = AppColors.batteryMid;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Battery Status',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
                Text('$level%',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: batteryColor)),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: level / 100,
                minHeight: 12,
                backgroundColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.1),
                valueColor: AlwaysStoppedAnimation<Color>(batteryColor),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '~${(level * 0.1).toStringAsFixed(1)} hours remaining',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionGrid(BuildContext context, WidgetRef ref) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.5,
      children: [
        _buildActionTile(Icons.gamepad, 'Control Chair', AppColors.primary, () {
          ref.read(homeIndexProvider.notifier).setIndex(1);
        }),
        _buildActionTile(
            Icons.medical_services, 'Emergency', AppColors.error, () {
          ref.read(homeIndexProvider.notifier).setIndex(2);
        }),
        // "View Location" replaced with "Vibration Logs" (opens inline sheet)
        _buildActionTile(Icons.history, 'Vibration Logs', Colors.orange, () {
          _showVibrationLogs(context);
        }),
        // Settings quick action now correctly at index 3
        _buildActionTile(
            Icons.settings, 'Settings', Colors.blueGrey, () {
          ref.read(homeIndexProvider.notifier).setIndex(3);
        }),
      ],
    );
  }

  Widget _buildActionTile(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(label,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildHardwareMonitor(BuildContext context, BluetoothState btState) {
    final status = btState.hardwareStatus;
    final isConnected = btState.status == ConnectionStatus.connected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Hardware Health',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Card(
          child: ListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildMonitorItem(
                  context,
                  'Motors',
                  isConnected
                      ? (status['motors'] ?? 'Online')
                      : 'Disconnected',
                  Icons.settings_input_component,
                  isConnected ? AppColors.success : Colors.grey),
              const Divider(height: 1),
              _buildMonitorItem(
                  context,
                  'Sensors',
                  isConnected
                      ? (status['sensors'] ?? 'Online')
                      : 'Disconnected',
                  Icons.sensors,
                  isConnected ? AppColors.success : Colors.grey),
              const Divider(height: 1),
              _buildMonitorItem(
                  context,
                  'ESP32 Temp',
                  isConnected ? '${status['temp'] ?? 0}°C' : 'N/A',
                  Icons.thermostat,
                  isConnected ? Colors.orange : Colors.grey),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonitorItem(
      BuildContext context, String label, String value, IconData icon, Color statusColor) {
    return ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6)),
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration:
                BoxDecoration(color: statusColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(value,
              style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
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
                            separatorBuilder: (_, __) =>
                                const Divider(),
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
}
