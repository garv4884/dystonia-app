import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/vibration_logger.dart';
import '../../providers/settings_provider.dart';
import '../connectivity/bluetooth_provider.dart';
import '../connectivity/password_service.dart';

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
          // ── Device ──────────────────────────────────────────────────────
          _buildSectionHeader('Device'),
          _buildConnectivityTile(context, ref, btState),

          // ── Safety ──────────────────────────────────────────────────────
          _buildSectionHeader('Safety'),
          SwitchListTile(
            title: const Text('Auto-Stop on Disconnect'),
            subtitle: const Text(
                'Chair stops immediately if Bluetooth range is exceeded'),
            value: settings.autoStop,
            onChanged: (val) =>
                ref.read(settingsProvider.notifier).toggleAutoStop(val),
            activeColor: AppColors.primary,
          ),
          SwitchListTile(
            title: const Text('Flip Alarm Notification'),
            subtitle:
                const Text('Receive push notification if chair topples'),
            value: settings.flipAlarmNotify,
            onChanged: (val) =>
                ref.read(settingsProvider.notifier).toggleFlipAlarmNotify(val),
            activeColor: AppColors.primary,
          ),

          // ── Emergency Contacts ───────────────────────────────────────────
          _buildSectionHeader('Emergency Contacts'),
          ListTile(
            leading: const Icon(Icons.phone_in_talk),
            title: const Text('Primary Call Contact'),
            subtitle: Text(settings.primaryCallContact.isEmpty
                ? 'Not set — tap to add'
                : settings.primaryCallContact),
            trailing: const Icon(Icons.edit),
            onTap: () => _showContactDialog(
              context,
              ref,
              title: 'Primary Call Contact',
              hint: 'e.g. +911234567890',
              current: settings.primaryCallContact,
              onSave: (val) =>
                  ref.read(settingsProvider.notifier).updatePrimaryContact(val),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, bottom: 4),
            child: Text(
              'Primary contact will receive a CALL during SOS. All SMS contacts below receive text messages.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onBackground.withOpacity(0.54)),
            ),
          ),
          _buildSmsContactList(context, ref, settings),

          // ── Monitoring ───────────────────────────────────────────────────
          _buildSectionHeader('Monitoring'),
          ListTile(
            title: const Text('Vibration Logs'),
            subtitle: const Text('View history of wobbles and impacts'),
            leading: const Icon(Icons.history_edu),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showVibrationLogs(context),
          ),

          // ── Appearance ───────────────────────────────────────────────────
          _buildSectionHeader('Appearance'),
          SwitchListTile(
            title: const Text('Dark Mode'),
            subtitle: const Text('Toggle between light and dark themes'),
            value: settings.isDarkMode,
            onChanged: (val) =>
                ref.read(settingsProvider.notifier).toggleDarkMode(val),
            activeColor: AppColors.primary,
          ),

          // ── App Info ─────────────────────────────────────────────────────
          _buildSectionHeader('App Info'),
          const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'Breaking The Spasms',
            applicationVersion: '1.1.0',
            applicationLegalese: '© 2026 Medical Devices Inc.',
          ),
        ],
      ),
    );
  }

  // ── Section header ──────────────────────────────────────────────────────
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

  // ── Connectivity tile ───────────────────────────────────────────────────
  Widget _buildConnectivityTile(
      BuildContext context, WidgetRef ref, BluetoothState state) {
    String statusText;
    Color statusColor;
    switch (state.status) {
      case ConnectionStatus.connected:
        statusText = 'Connected to ${state.device?.platformName ?? "Device"}';
        statusColor = AppColors.primary;
        break;
      case ConnectionStatus.connecting:
        statusText = 'Connecting...';
        statusColor = Colors.orange;
        break;
      case ConnectionStatus.reconnecting:
        statusText =
            'Reconnecting (attempt ${state.reconnectAttempts}/5)...';
        statusColor = Colors.blue;
        break;
      case ConnectionStatus.error:
        statusText = 'Error: ${state.error ?? "Unknown"}';
        statusColor = AppColors.error;
        break;
      default:
        statusText = 'Disconnected';
        statusColor = Colors.grey;
    }

    return Column(
      children: [
        ListTile(
          leading: Icon(
            state.status == ConnectionStatus.connected
                ? Icons.bluetooth_connected
                : Icons.bluetooth,
            color: statusColor,
          ),
          title: const Text('Device Pairing'),
          subtitle: Text(statusText,
              style: TextStyle(color: statusColor, fontSize: 12)),
          trailing: ElevatedButton(
            onPressed: () => _showPairingDialog(context, ref, state),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(60, 32),
            ),
            child: Text(
                state.status == ConnectionStatus.connected ? 'Change' : 'Pair'),
          ),
        ),
        // Auth status row
        if (state.status == ConnectionStatus.connected)
          Padding(
            padding: const EdgeInsets.only(left: 72, bottom: 8, right: 16),
            child: Row(
              children: [
                Icon(
                  state.authStatus == AuthStatus.authenticated
                      ? Icons.verified_user
                      : Icons.lock_clock,
                  size: 16,
                  color: state.authStatus == AuthStatus.authenticated
                      ? AppColors.primary
                      : Colors.orange,
                ),
                const SizedBox(width: 6),
                Text(
                  state.authStatus == AuthStatus.authenticated
                      ? 'Authenticated'
                      : state.authStatus == AuthStatus.failed
                          ? 'Wrong password'
                          : 'Waiting for password',
                  style: TextStyle(
                    fontSize: 12,
                    color: state.authStatus == AuthStatus.authenticated
                        ? AppColors.primary
                        : Colors.orange,
                  ),
                ),
                const Spacer(),
                if (state.authStatus == AuthStatus.authenticated)
                  TextButton.icon(
                    icon: const Icon(Icons.link_off, size: 14),
                    label: const Text('Forget Device', style: TextStyle(fontSize: 12)),
                    style:
                        TextButton.styleFrom(foregroundColor: AppColors.error),
                    onPressed: () => _confirmForgetDevice(context, ref),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ── SMS Contacts List ───────────────────────────────────────────────────
  Widget _buildSmsContactList(
      BuildContext context, WidgetRef ref, SettingsState settings) {
    return Column(
      children: [
        ...settings.smsContacts.asMap().entries.map((entry) {
          final contact = entry.value;
          return ListTile(
            leading: const Icon(Icons.sms_outlined, color: Colors.green),
            title: Text(contact),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () =>
                  ref.read(settingsProvider.notifier).removeSmsContact(contact),
            ),
          );
        }),
        ListTile(
          leading: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.add, color: AppColors.primary, size: 20),
          ),
          title: Text(
            'Add SMS Contact',
            style: TextStyle(color: AppColors.primary),
          ),
          onTap: () => _showContactDialog(
            context,
            ref,
            title: 'Add SMS Contact',
            hint: 'e.g. +911234567890',
            current: '',
            onSave: (val) {
              if (val.isNotEmpty) {
                ref.read(settingsProvider.notifier).addSmsContact(val);
              }
            },
          ),
        ),
      ],
    );
  }

  // ── Pairing dialog ──────────────────────────────────────────────────────
  void _showPairingDialog(
      BuildContext context, WidgetRef ref, BluetoothState state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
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
                      const Text('Connect Wheelchair',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold)),
                      IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                      'Select your ESP32 wheelchair from the list below.'),
                  const SizedBox(height: 16),
                  Expanded(
                    child: currentState.scanResults.isEmpty
                        ? const Center(
                            child: Text(
                                'No devices found nearby.\nEnsure wheelchair is powered on and Bluetooth is enabled.',
                                textAlign: TextAlign.center))
                        : ListView.builder(
                            itemCount: currentState.scanResults.length,
                            itemBuilder: (context, index) {
                              final result = currentState.scanResults[index];
                              final name = result.device.platformName.isEmpty
                                  ? 'Unknown Device'
                                  : result.device.platformName;
                              final deviceId =
                                  result.device.remoteId.toString();
                              return FutureBuilder<String?>(
                                future:
                                    PasswordService.getSavedPassword(deviceId),
                                builder: (context, snap) {
                                  final hasSaved = snap.data != null;
                                  return ListTile(
                                    leading: const Icon(Icons.wheelchair_pickup),
                                    title: Text(name),
                                    subtitle: Text(
                                      hasSaved
                                          ? '$deviceId  🔓 Password saved'
                                          : deviceId,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: ElevatedButton(
                                      onPressed: () {
                                        ref
                                            .read(bluetoothProvider.notifier)
                                            .connect(result.device);
                                        Navigator.pop(context);
                                      },
                                      child: const Text('Connect'),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () =>
                          ref.read(bluetoothProvider.notifier).startScan(),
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

  // ── Contact dialog ──────────────────────────────────────────────────────
  void _showContactDialog(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String hint,
    required String current,
    required void Function(String) onSave,
  }) {
    final controller = TextEditingController(text: current);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: 'Phone Number',
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
          keyboardType: TextInputType.phone,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              onSave(controller.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  // ── Forget device dialog ────────────────────────────────────────────────
  void _confirmForgetDevice(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forget Device?'),
        content: const Text(
            'This will remove the saved password for this wheelchair. You will need to enter it again on the next connection.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(bluetoothProvider.notifier).forgetCurrentDevice();
            },
            child: const Text('Forget', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ── Vibration logs ──────────────────────────────────────────────────────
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
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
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
}
