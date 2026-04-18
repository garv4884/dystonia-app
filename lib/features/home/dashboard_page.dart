import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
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
        title: const Text('Breaking The Spasms', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: Icon(
              btState.status == ConnectionStatus.connected 
                ? Icons.bluetooth_connected 
                : Icons.bluetooth_disabled,
              color: btState.status == ConnectionStatus.connected ? AppColors.primary : Colors.grey,
            ),
            onPressed: () => ref.read(homeIndexProvider.notifier).setIndex(4),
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
            _buildBatteryCard(battery),
            const SizedBox(height: 20),
            const Text(
              'Quick Actions',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildQuickActionGrid(context, ref),
            const SizedBox(height: 20),
            _buildHardwareMonitor(btState),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(BuildContext context, WidgetRef ref, BluetoothState state) {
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
                state.status == ConnectionStatus.connected ? Icons.link : Icons.link_off,
                color: state.status == ConnectionStatus.connected ? AppColors.primary : AppColors.error,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.status == ConnectionStatus.connected ? 'Chair Connected' : 'Chair Disconnected',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    state.status == ConnectionStatus.connected 
                      ? state.device?.name ?? 'Unknown Device' 
                      : 'Pair your device in settings',
                    style: TextStyle(color: Colors.white.withOpacity(0.6)),
                  ),
                ],
              ),
            ),
            if (state.status == ConnectionStatus.disconnected)
              ElevatedButton(
                onPressed: () => ref.read(homeIndexProvider.notifier).setIndex(4),
                child: const Text('Connect'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatteryCard(int level) {
    Color batteryColor = AppColors.batteryFull;
    if (level < 20) batteryColor = AppColors.batteryLow;
    else if (level < 50) batteryColor = AppColors.batteryMid;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Battery Status', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text('$level%', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: batteryColor)),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: level / 100,
                minHeight: 12,
                backgroundColor: Colors.white.withOpacity(0.1),
                valueColor: AlwaysStoppedAnimation<Color>(batteryColor),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '~${(level * 0.1).toStringAsFixed(1)} hours remaining',
              style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12),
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
        _buildActionTile(Icons.medical_services, 'Emergency', AppColors.error, () {
          ref.read(homeIndexProvider.notifier).setIndex(2);
        }),
        _buildActionTile(Icons.location_on, 'View Location', Colors.blue, () {
          ref.read(homeIndexProvider.notifier).setIndex(3);
        }),
        _buildActionTile(Icons.history, 'Vibration Logs', Colors.orange, () {
          ref.read(homeIndexProvider.notifier).setIndex(4);
        }),
      ],
    );
  }

  Widget _buildActionTile(IconData icon, String label, Color color, VoidCallback onTap) {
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
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildHardwareMonitor(BluetoothState btState) {
    final status = btState.hardwareStatus;
    final isConnected = btState.status == ConnectionStatus.connected;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Hardware Health', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Card(
          child: ListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildMonitorItem('Motors', isConnected ? (status['motors'] ?? 'Online') : 'Disconnected', Icons.settings_input_component, isConnected ? AppColors.success : Colors.grey),
              const Divider(height: 1),
              _buildMonitorItem('Sensors', isConnected ? (status['sensors'] ?? 'Online') : 'Disconnected', Icons.sensors, isConnected ? AppColors.success : Colors.grey),
              const Divider(height: 1),
              _buildMonitorItem('ESP32 Temp', isConnected ? '${status['temp'] ?? 0}°C' : 'N/A', Icons.thermostat, isConnected ? Colors.orange : Colors.grey),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonitorItem(String label, String value, IconData icon, Color statusColor) {
    return ListTile(
      leading: Icon(icon, color: Colors.white.withOpacity(0.6)),
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
