import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_joystick/flutter_joystick.dart';
import '../../core/app_colors.dart';
import '../connectivity/bluetooth_provider.dart';

class ControlPage extends ConsumerStatefulWidget {
  const ControlPage({super.key});

  @override
  ConsumerState<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends ConsumerState<ControlPage> {
  // Temporarily holds slider value while the user is dragging
  double _sliderValue = 50;

  @override
  void initState() {
    super.initState();
    // Sync local slider value with provider state on open
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sliderValue = ref.read(bluetoothProvider).speedLevel.toDouble();
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final btState = ref.watch(bluetoothProvider);
    final isConnected = btState.status == ConnectionStatus.connected;
    final isAuthenticated = btState.authStatus == AuthStatus.authenticated;
    final isLocked = btState.isEmergencyLocked;
    final isReconnecting = btState.isReconnecting;

    // Show password dialog if connected but not authenticated
    if (isConnected && btState.authStatus == AuthStatus.unauthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showPasswordDialog(context);
      });
    }

    final canControl = isConnected && isAuthenticated && !isLocked;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wheelchair Control'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // ── Status banners ────────────────────────────────────────────
          if (isLocked) _buildLockedBanner(context),
          if (isReconnecting) _buildReconnectingBanner(btState),
          if (!isConnected && !isReconnecting)
            _buildDisconnectedBanner(),
          if (isConnected && btState.authStatus == AuthStatus.failed)
            _buildAuthFailedBanner(),

          const SizedBox(height: 16),

          // ── Speed slider ──────────────────────────────────────────────
          _buildSpeedSlider(btState.speedLevel),

          const Spacer(),

          // ── Joystick ──────────────────────────────────────────────────
          Center(
            child: Opacity(
              opacity: canControl ? 1.0 : 0.35,
              child: IgnorePointer(
                ignoring: !canControl,
                child: Joystick(
                  mode: JoystickMode.all,
                  listener: (details) {
                    ref
                        .read(bluetoothProvider.notifier)
                        .sendJoystickData(details.x, details.y);
                  },
                  base: Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      color: AppColors.joystickBackground,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: AppColors.primary.withOpacity(0.3), width: 4),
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

          // ── Emergency Stop / Unlock button ────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 40),
            child: SizedBox(
              width: double.infinity,
              height: 70,
              child: isLocked
                  ? _buildUnlockButton(context)
                  : _buildEmergencyStopButton(isConnected),
            ),
          ),
        ],
      ),
    );
  }

  // ── Speed Slider Widget ─────────────────────────────────────────────────
  Widget _buildSpeedSlider(int currentLevel) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Speed Limit',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.primary.withOpacity(0.4)),
                ),
                child: Text(
                  '${currentLevel}%',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('1', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onBackground.withOpacity(0.54))),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: AppColors.primary,
                    inactiveTrackColor: AppColors.primary.withOpacity(0.2),
                    thumbColor: AppColors.primary,
                    overlayColor: AppColors.primary.withOpacity(0.15),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 14),
                    trackHeight: 8,
                    valueIndicatorColor: AppColors.primary,
                    valueIndicatorTextStyle:
                        const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                    showValueIndicator: ShowValueIndicator.always,
                  ),
                  child: Slider(
                    value: _sliderValue,
                    min: 1,
                    max: 100,
                    divisions: 99,
                    label: '${_sliderValue.round()}%',
                    onChanged: (val) {
                      setState(() => _sliderValue = val);
                    },
                    onChangeEnd: (val) {
                      ref
                          .read(bluetoothProvider.notifier)
                          .setSpeedLevel(val.round());
                    },
                  ),
                ),
              ),
              Text('100', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onBackground.withOpacity(0.54))),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Slow', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onBackground.withOpacity(0.38))),
                Text('Normal', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onBackground.withOpacity(0.38))),
                Text('Fast', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onBackground.withOpacity(0.38))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Emergency Stop Button ───────────────────────────────────────────────
  Widget _buildEmergencyStopButton(bool isConnected) {
    return ElevatedButton(
      onPressed: isConnected
          ? () => _confirmEmergencyStop()
          : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.error,
        foregroundColor: AppColors.onPrimary,
        disabledBackgroundColor: AppColors.error.withOpacity(0.4),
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
    );
  }

  // ── Unlock Button ───────────────────────────────────────────────────────
  Widget _buildUnlockButton(BuildContext context) {
    return ElevatedButton(
      onPressed: () => _confirmUnlock(context),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.orange.shade700,
        foregroundColor: AppColors.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_open, size: 28),
          SizedBox(width: 12),
          Text(
            'UNLOCK WHEELCHAIR',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // ── Banners ─────────────────────────────────────────────────────────────
  Widget _buildLockedBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      color: Colors.orange.shade800,
      child: const Row(
        children: [
          Icon(Icons.lock, color: Colors.white, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'WHEELCHAIR LOCKED — Emergency stop active. Tap UNLOCK to resume.',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReconnectingBanner(BluetoothState btState) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      color: Colors.blue.shade800,
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
                color: Colors.white, strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Reconnecting... (Attempt ${btState.reconnectAttempts}/$_maxAttempts)',
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: () =>
                ref.read(bluetoothProvider.notifier).cancelReconnect(),
            child: const Text('Cancel',
                style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
  }

  static const int _maxAttempts = 5;

  Widget _buildDisconnectedBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      color: AppColors.error.withOpacity(0.25),
      child: const Text(
        'Bluetooth Disconnected — Remote Control Disabled',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildAuthFailedBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      color: Colors.orange.withOpacity(0.25),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Wrong Password — ',
            style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
          ),
          GestureDetector(
            onTap: () => _showPasswordDialog(context),
            child: const Text(
              'Try Again',
              style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                  decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
    );
  }

  // ── Dialogs ─────────────────────────────────────────────────────────────
  void _confirmEmergencyStop() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Row(
          children: [
            const Icon(Icons.warning, color: Colors.red),
            const SizedBox(width: 8),
            Text('Emergency Stop', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          ],
        ),
        content: Text(
          'This will immediately stop the wheelchair, trigger the buzzer alarm, and lock movement until you manually unlock.\n\nProceed?',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(bluetoothProvider.notifier).emergencyStop();
            },
            child: const Text('STOP & LOCK',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmUnlock(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Row(
          children: [
            const Icon(Icons.lock_open, color: Colors.orange),
            const SizedBox(width: 8),
            Text('Unlock Wheelchair', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          ],
        ),
        content: Text(
          'The wheelchair will be unlocked and movement control will be restored. Make sure the area is clear.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(bluetoothProvider.notifier).unlockChair();
            },
            child: const Text('UNLOCK', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showPasswordDialog(BuildContext context) {
    final controller = TextEditingController();
    bool obscure = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Row(
            children: [
              const Icon(Icons.lock, color: Colors.blue),
              const SizedBox(width: 8),
              Text('Wheelchair Password',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the password for this wheelchair to enable control.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7), fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                obscureText: obscure,
                autofocus: true,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                decoration: InputDecoration(
                  labelText: 'Password',
                  labelStyle: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.54)),
                  border: const OutlineInputBorder(),
                  enabledBorder: OutlineInputBorder(
                    borderSide:
                        BorderSide(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.24)),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderSide:
                        BorderSide(color: AppColors.primary),
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscure ? Icons.visibility : Icons.visibility_off,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.54),
                    ),
                    onPressed: () =>
                        setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  Text('Cancel', style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.54))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary),
              onPressed: () async {
                Navigator.pop(ctx);
                await ref
                    .read(bluetoothProvider.notifier)
                    .submitPassword(controller.text);
              },
              child: const Text('Connect',
                  style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
      ),
    );
  }
}
