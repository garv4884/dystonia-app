import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/permission_service.dart';
import '../../core/vibration_logger.dart';
import '../../providers/settings_provider.dart';

enum ConnectionStatus { disconnected, connecting, connected, error }

class BluetoothState {
  final ConnectionStatus status;
  final BluetoothDevice? device;
  final List<ScanResult> scanResults;
  final Map<String, dynamic> hardwareStatus;
  final String speedMode; // 'slow', 'normal', 'fast'
  final String? error;

  BluetoothState({
    this.status = ConnectionStatus.disconnected,
    this.device,
    this.scanResults = const [],
    this.speedMode = 'normal',
    this.hardwareStatus = const {
      'battery': 0,
      'temp': 0,
      'motors': 'Unknown',
      'sensors': 'Unknown',
      'flip': false,
    },
    this.error,
  });

  BluetoothState copyWith({
    ConnectionStatus? status,
    BluetoothDevice? device,
    List<ScanResult>? scanResults,
    String? speedMode,
    Map<String, dynamic>? hardwareStatus,
    String? error,
  }) {
    return BluetoothState(
      status: status ?? this.status,
      device: device ?? this.device,
      scanResults: scanResults ?? this.scanResults,
      speedMode: speedMode ?? this.speedMode,
      hardwareStatus: hardwareStatus ?? this.hardwareStatus,
      error: error ?? this.error,
    );
  }
}

class BluetoothNotifier extends Notifier<BluetoothState> {
  @override
  BluetoothState build() {
    // Initialize state
    _init();

    ref.onDispose(() {
      _scanSubscription?.cancel();
      _statusSubscription?.cancel();
    });

    return BluetoothState();
  }

  StreamSubscription? _scanSubscription;
  StreamSubscription? _statusSubscription;
  BluetoothCharacteristic? _commandCharacteristic;
  BluetoothCharacteristic? _statusCharacteristic;

  // UUIDs (these should match ESP32 config)
  static const String serviceUuid = "4fafc201-1fb5-459e-8fcc-c5c9c331914b";
  static const String commandUuid = "beb5483e-36e1-4688-b7f5-ea07361b26a8";
  static const String statusUuid = "d2703814-7264-469b-987d-8cd6e530263f";

  void _init() {
    FlutterBluePlus.adapterState.listen((state) {
      if (state == BluetoothAdapterState.on) {
        startScan();
      }
    });
  }

  Future<void> startScan() async {
    bool granted = await PermissionService.requestBluetoothPermissions();
    if (!granted) {
      state = state.copyWith(status: ConnectionStatus.error, error: "Permissions not granted");
      return;
    }

    state = state.copyWith(scanResults: []);
    _scanSubscription?.cancel();
    
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      state = state.copyWith(scanResults: results);
    });

    await FlutterBluePlus.startScan(
      withServices: [Guid(serviceUuid)], // Only find devices with the Wheelchair service
      timeout: const Duration(seconds: 15),
    );
  }

  Future<void> connect(BluetoothDevice device) async {
    state = state.copyWith(status: ConnectionStatus.connecting, device: device);
    try {
      // Added license parameter as requested by the compiler error in Chrome
      // Use License.free for personal/non-profit use in version 2.2.1+
      await device.connect(license: License.free); 
      
      _statusSubscription = device.connectionState.listen((connectionState) {
        if (connectionState == BluetoothConnectionState.disconnected) {
          state = state.copyWith(status: ConnectionStatus.disconnected);
          _onDisconnected();
        } else if (connectionState == BluetoothConnectionState.connected) {
          state = state.copyWith(status: ConnectionStatus.connected);
          _discoverServices(device);
        }
      });
    } catch (e) {
      state = state.copyWith(status: ConnectionStatus.error, error: e.toString());
    }
  }

  void _onDisconnected() {
    // Fail-safe: Update local state to show chair is stopped
    state = state.copyWith(status: ConnectionStatus.disconnected);
    
    final settings = ref.read(settingsProvider);
    if (settings.autoStop) {
      stopChair();
      print("WARNING: Bluetooth Disconnected - Emergency Stop Triggered");
    } else {
      print("WARNING: Bluetooth Disconnected - Manual control required");
    }
  }

  Future<void> _discoverServices(BluetoothDevice device) async {
    List<BluetoothService> services = await device.discoverServices();
    for (var service in services) {
      if (service.uuid.toString() == serviceUuid) {
        for (var char in service.characteristics) {
          if (char.uuid.toString() == commandUuid) {
            _commandCharacteristic = char;
          } else if (char.uuid.toString() == statusUuid) {
            _statusCharacteristic = char;
            await _statusCharacteristic!.setNotifyValue(true);
            _statusCharacteristic!.onValueReceived.listen((value) {
              _handleStatusUpdate(value);
            });
          }
        }
      }
    }
  }

  void _handleStatusUpdate(List<int> value) {
    try {
      String jsonStr = utf8.decode(value);
      Map<String, dynamic> data = json.decode(jsonStr);
      if (data['vibration'] != null && (data['vibration'] as num) > 0.5) {
        VibrationLogger.logVibration((data['vibration'] as num).toDouble());
      }
      
      // Update state with incoming data
      state = state.copyWith(hardwareStatus: {
        ...state.hardwareStatus,
        ...data,
      });
    } catch (e) {
      print("Error decoding status: $e");
    }
  }

  void setSpeedMode(String mode) {
    state = state.copyWith(speedMode: mode);
  }

  Future<void> sendJoystickData(double x, double y) async {
    if (_commandCharacteristic != null && state.status == ConnectionStatus.connected) {
      // Normalize speed mode to lowercase so ESP32 firmware receives 'slow'/'normal'/'fast'
      String data = json.encode({
        'x': x,
        'y': y,
        'speed': state.speedMode.toLowerCase(),
      });
      await _commandCharacteristic!.write(utf8.encode(data), withoutResponse: true);
    }
  }

  Future<void> stopChair() async {
    await sendJoystickData(0, 0);
  }

  Future<void> disconnect() async {
    await state.device?.disconnect();
    state = state.copyWith(status: ConnectionStatus.disconnected, device: null);
  }

}

final bluetoothProvider = NotifierProvider<BluetoothNotifier, BluetoothState>(() {
  return BluetoothNotifier();
});
