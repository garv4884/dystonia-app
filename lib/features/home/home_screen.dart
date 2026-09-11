import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:animations/animations.dart';
import '../connectivity/bluetooth_provider.dart';
import '../../core/emergency_service.dart';
import '../../providers/home_index_provider.dart';
import '../../providers/settings_provider.dart';
import '../control/control_page.dart';
import '../emergency/emergency_page.dart';
import '../settings/settings_page.dart';
import 'dashboard_page.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  // 4 tabs: Home (0), Control (1), SOS (2), Settings (3)
  final List<Widget> _pages = [
    const DashboardPage(),
    const ControlPage(),
    const EmergencyPage(),
    const SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(homeIndexProvider);
    final btState = ref.watch(bluetoothProvider);

    // Listen for flip detection — send BLE alarm (no phone vibration) + show dialog
    ref.listen<BluetoothState>(bluetoothProvider, (previous, next) {
      if (next.hardwareStatus['flip'] == true &&
          (previous == null || previous.hardwareStatus['flip'] != true)) {
        // Sound buzzer on the wheelchair (no phone vibration)
        EmergencyService.triggerBLEAlarm(ref);
        _showFlipDialog();

        // Auto-notify emergency contacts if flip alarm is enabled in settings
        final settings = ref.read(settingsProvider);
        if (settings.flipAlarmNotify) {
          final allSMS = [
            if (settings.primaryCallContact.isNotEmpty)
              settings.primaryCallContact,
            ...settings.smsContacts,
          ];
          if (allSMS.isNotEmpty) {
            EmergencyService.sendSMSToAll(
              allSMS,
              'ALERT: The wheelchair has tipped over! Please check immediately.',
            );
          }
        }
      }
    });

    // Determine nav bar indicator for control tab
    final isLocked = btState.isEmergencyLocked;
    final isReconnecting = btState.isReconnecting;

    return Scaffold(
      body: PageTransitionSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
          return FadeThroughTransition(
            animation: primaryAnimation,
            secondaryAnimation: secondaryAnimation,
            child: child,
          );
        },
        child: _pages[selectedIndex],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          ref.read(homeIndexProvider.notifier).setIndex(index);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: isLocked
                ? const Icon(Icons.lock, color: Colors.orange)
                : isReconnecting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.gamepad_outlined),
            selectedIcon: isLocked
                ? const Icon(Icons.lock, color: Colors.orange)
                : const Icon(Icons.gamepad),
            label: isLocked ? 'Locked' : 'Control',
          ),
          const NavigationDestination(
            icon: Icon(Icons.warning_amber_rounded),
            selectedIcon:
                Icon(Icons.warning_rounded, color: Colors.red),
            label: 'SOS',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _showFlipDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            SizedBox(width: 8),
            Text('CHAIR FLIPPED!'),
          ],
        ),
        content: const Text(
            'Emergency detected: The wheelchair has tipped over. '
            'The chair alarm has been triggered and emergency contacts have been notified.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('DISMISS'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(context);
              ref.read(homeIndexProvider.notifier).setIndex(2);
            },
            child: const Text('GO TO SOS', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
