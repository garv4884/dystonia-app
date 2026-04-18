import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_joystick/flutter_joystick.dart';
import '../../core/app_colors.dart';
import '../connectivity/bluetooth_provider.dart';

class ControlPage extends ConsumerWidget {
  const ControlPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final btState = ref.watch(bluetoothProvider);
    final isConnected = btState.status == ConnectionStatus.connected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wheelchair Control'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const SizedBox(height: 20),
          _buildSpeedSelector(ref, btState.speedMode),
          const Spacer(),
          Center(
            child: Opacity(
              opacity: isConnected ? 1.0 : 0.5,
              child: IgnorePointer(
                ignoring: !isConnected,
                child: Joystick(
                  mode: JoystickMode.all,
                  listener: (details) {
                    ref.read(bluetoothProvider.notifier).sendJoystickData(details.x, details.y);
                  },
                  base: Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      color: AppColors.joystickBackground,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primary.withOpacity(0.3), width: 4),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.1),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                  ),
                  stick: Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(
                      color: AppColors.joystickHandle,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 10,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 40),
            child: SizedBox(
              width: double.infinity,
              height: 70,
              child: ElevatedButton(
                onPressed: () {
                  ref.read(bluetoothProvider.notifier).stopChair();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.stop_circle, size: 32),
                    SizedBox(width: 12),
                    Text(
                      'EMERGENCY STOP',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!isConnected)
            Container(
              padding: const EdgeInsets.all(8),
              color: AppColors.error.withOpacity(0.2),
              width: double.infinity,
              child: const Text(
                'Bluetooth Disconnected - Remote Control Disabled',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSpeedSelector(WidgetRef ref, String currentSpeed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          const Text('Speed Limit', style: TextStyle(fontWeight: FontWeight.bold)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _speedButton(ref, 'Slow', active: currentSpeed == 'Slow'),
              _speedButton(ref, 'Normal', active: currentSpeed == 'Normal'),
              _speedButton(ref, 'Fast', active: currentSpeed == 'Fast'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _speedButton(WidgetRef ref, String label, {bool active = false}) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (val) {
          if (val) {
            ref.read(bluetoothProvider.notifier).setSpeedMode(label);
          }
        },
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(color: active ? Colors.black : Colors.white),
      ),
    );
  }
}
