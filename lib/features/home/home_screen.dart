import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:animations/animations.dart';
import '../connectivity/bluetooth_provider.dart';
import '../../core/vibration_service.dart';
import '../../providers/home_index_provider.dart';
import '../control/control_page.dart';
import '../emergency/emergency_page.dart';
import '../settings/settings_page.dart';
import 'dashboard_page.dart';
import 'location_page.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final List<Widget> _pages = [
    const DashboardPage(),
    const ControlPage(),
    const EmergencyPage(),
    const LocationPage(),
    const SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(homeIndexProvider);

    ref.listen<BluetoothState>(bluetoothProvider, (previous, next) {
      if (next.hardwareStatus['flip'] == true && (previous == null || previous.hardwareStatus['flip'] != true)) {
        VibrationService.alarm();
        _showFlipDialog();
      }
    });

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
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.gamepad_outlined),
            selectedIcon: Icon(Icons.gamepad),
            label: 'Control',
          ),
          NavigationDestination(
            icon: Icon(Icons.warning_amber_rounded),
            selectedIcon: Icon(Icons.warning_rounded, color: Colors.red),
            label: 'SOS',
          ),
          NavigationDestination(
            icon: Icon(Icons.location_on_outlined),
            selectedIcon: Icon(Icons.location_on),
            label: 'Location',
          ),
          NavigationDestination(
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
        content: const Text('Emergency detected: The wheelchair has toppled. Emergency contacts have been notified.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('DISMISS ALARM'),
          ),
        ],
      ),
    );
  }
}
