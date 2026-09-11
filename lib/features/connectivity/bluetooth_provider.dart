import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/permission_service.dart';
import '../../core/vibration_logger.dart';
import '../../providers/settings_provider.dart';
import 'password_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
enum ConnectionStatus { disconnected, connecting, connected, reconnecting, error }

enum AuthStatus { unauthenticated, authenticating, authenticated, failed }
// ─────────────────────────────────────────────────────────────────────────────

class BluetoothState {
  final ConnectionStatus status;
  final BluetoothDevice? device;
  final List<ScanResult> scanResults;
  final Map<String, dynamic> hardwareStatus;

  /// Speed level 1–100 (maps to % of full motor speed on ESP32).
  final int speedLevel;

  final String? error;

  /// Authentication status for the current session.
  final AuthStatus authStatus;

  /// True when the chair is locked after emergency stop. No movement allowed.
  final bool isEmergencyLocked;

  /// How many auto-reconnect attempts have been made.
  final int reconnectAttempts;

  /// True while auto-reconnect is in progress.
  final bool isReconnecting;

  BluetoothState({
    this.status = ConnectionStatus.disconnected,
    this.device,
    this.scanResults = const [],
    this.speedLevel = 50,
    this.hardwareStatus = const {
      'battery': 0,
      'temp': 0,
      'motors': 'Unknown',
      'sensors': 'Unknown',
      'flip': false,
    },
    this.error,
    this.authStatus = AuthStatus.unauthenticated,
    this.isEmergencyLocked = false,
    this.reconnectAttempts = 0,
    this.isReconnecting = false,
  });

  BluetoothState copyWith({
    ConnectionStatus? status,
    BluetoothDevice? device,
    List<ScanResult>? scanResults,
    int? speedLevel,
    Map<String, dynamic>? hardwareStatus,
    String? error,
    AuthStatus? authStatus,
    bool? isEmergencyLocked,
    int? reconnectAttempts,
    bool? isReconnecting,
  }) {
    return BluetoothState(
      status: status ?? this.status,
      device: device ?? this.device,
      scanResults: scanResults ?? this.scanResults,
      speedLevel: speedLevel ?? this.speedLevel,
      hardwareStatus: hardwareStatus ?? this.hardwareStatus,
      error: error ?? this.error,
      authStatus: authStatus ?? this.authStatus,
      isEmergencyLocked: isEmergencyLocked ?? this.isEmergencyLocked,
      reconnectAttempts: reconnectAttempts ?? this.reconnectAttempts,
      isReconnecting: isReconnecting ?? this.isReconnecting,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class BluetoothNotifier extends Notifier<BluetoothState> {
  @override
  BluetoothState build() {
    _init();
    ref.onDispose(() {
      _scanSubscription?.cancel();
      _statusSubscription?.cancel();
      _controlTimer?.cancel();
      _heartbeatTimer?.cancel();
      _reconnectTimer?.cancel();
    });
    return BluetoothState();
  }

  // ── BLE UUIDs (must match ESP32 firmware exactly) ──────────────────────
  static const String serviceUuid = "4fafc201-1fb5-459e-8fcc-c5c9c331914b";
  static const String commandUuid = "beb5483e-36e1-4688-b7f5-ea07361b26a8";
  static const String statusUuid = "d2703814-7264-469b-987d-8cd6e530263f";

  // ── Subscriptions ──────────────────────────────────────────────────────
  StreamSubscription? _scanSubscription;
  StreamSubscription? _statusSubscription;
  BluetoothCharacteristic? _commandCharacteristic;
  BluetoothCharacteristic? _statusCharacteristic;

  // ── Acceleration state ─────────────────────────────────────────────────
  double _currentX = 0.0;
  double _currentY = 0.0;
  double _targetX  = 0.0;
  double _targetY  = 0.0;

  /// Rate of change per 20ms tick (0.04 = ~0.5 s to full speed).
  static const double _accelRate = 0.04;

  Timer? _controlTimer;

  // ── Heartbeat ──────────────────────────────────────────────────────────
  Timer? _heartbeatTimer;
  DateTime _lastStatusReceived = DateTime.now();
  static const Duration _heartbeatTimeout = Duration(seconds: 4);

  // ── Auto-reconnect ─────────────────────────────────────────────────────
  Timer? _reconnectTimer;
  static const int _maxReconnectAttempts = 5;
  // Delays in seconds: 2, 4, 8, 16, 30
  static const List<int> _reconnectDelays = [2, 4, 8, 16, 30];

  // ── Init ───────────────────────────────────────────────────────────────
  void _init() {
    FlutterBluePlus.adapterState.listen((adapterState) {
      if (adapterState == BluetoothAdapterState.on) {
        startScan();
      } else {
        // BT turned off — clear scan results
        state = state.copyWith(scanResults: [], status: ConnectionStatus.disconnected);
      }
    });
  }

  // ── Scan ───────────────────────────────────────────────────────────────
  Future<void> startScan() async {
    bool granted = await PermissionService.requestBluetoothPermissions();
    if (!granted) {
      state = state.copyWith(
          status: ConnectionStatus.error,
          error: "Bluetooth permissions not granted");
      return;
    }

    state = state.copyWith(scanResults: []);
    _scanSubscription?.cancel();

    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      state = state.copyWith(scanResults: results);
    });

    await FlutterBluePlus.startScan(
      withServices: [Guid(serviceUuid)],
      timeout: const Duration(seconds: 15),
    );
  }

  // ── Connect ────────────────────────────────────────────────────────────
  Future<void> connect(BluetoothDevice device) async {
    _reconnectTimer?.cancel();
    state = state.copyWith(
      status: ConnectionStatus.connecting,
      device: device,
      authStatus: AuthStatus.unauthenticated,
      isEmergencyLocked: false,
    );

    try {
      await device.connect(license: License.free);

      _statusSubscription?.cancel();
      _statusSubscription = device.connectionState.listen((connState) {
        if (connState == BluetoothConnectionState.disconnected) {
          _onDisconnected();
        } else if (connState == BluetoothConnectionState.connected) {
          state = state.copyWith(status: ConnectionStatus.connected);
          _discoverServices(device);
        }
      });
    } catch (e) {
      state = state.copyWith(status: ConnectionStatus.error, error: e.toString());
      _scheduleReconnect(device);
    }
  }

  // ── Discover Services ──────────────────────────────────────────────────
  Future<void> _discoverServices(BluetoothDevice device) async {
    try {
      final services = await device.discoverServices();
      for (final service in services) {
        if (service.uuid.toString() == serviceUuid) {
          for (final char in service.characteristics) {
            if (char.uuid.toString() == commandUuid) {
              _commandCharacteristic = char;
            } else if (char.uuid.toString() == statusUuid) {
              _statusCharacteristic = char;
              await _statusCharacteristic!.setNotifyValue(true);
              _statusCharacteristic!.onValueReceived.listen(_handleStatusUpdate);
            }
          }
        }
      }

      // Start control loop + heartbeat
      _startControlLoop();
      _startHeartbeat();

      // Attempt auth with saved password
      final deviceId = device.remoteId.toString();
      final savedPwd = await PasswordService.getSavedPassword(deviceId);
      if (savedPwd != null) {
        await _authenticate(savedPwd);
      } else {
        // Signal to UI that auth is needed (UI will show password dialog)
        state = state.copyWith(authStatus: AuthStatus.unauthenticated);
      }
    } catch (e) {
      print("[BLE] Service discovery error: $e");
    }
  }

  // ── Auth ───────────────────────────────────────────────────────────────
  Future<bool> _authenticate(String password) async {
    if (_commandCharacteristic == null) return false;
    state = state.copyWith(authStatus: AuthStatus.authenticating);
    final data = json.encode({'auth': password});
    try {
      await _commandCharacteristic!.write(utf8.encode(data), withoutResponse: false);
      // ESP32 will respond via status notification with {"auth_ok": true/false}
      // We optimistically assume success; the status handler will correct if needed.
      // Give ESP32 500ms to respond
      await Future.delayed(const Duration(milliseconds: 500));
      // If status handler hasn't set authenticated already, we wait for it via
      // the notification. Return true so UI can proceed.
      return true;
    } catch (e) {
      state = state.copyWith(authStatus: AuthStatus.failed, error: 'Auth error: $e');
      return false;
    }
  }

  /// Called by UI when user submits password from dialog.
  Future<bool> submitPassword(String password) async {
    final success = await _authenticate(password);
    if (success) {
      // Save password for this device
      final deviceId = state.device?.remoteId.toString();
      if (deviceId != null) {
        await PasswordService.savePassword(deviceId, password);
      }
    }
    return success;
  }

  /// Forget saved password for current device.
  Future<void> forgetCurrentDevice() async {
    final deviceId = state.device?.remoteId.toString();
    if (deviceId != null) {
      await PasswordService.clearPassword(deviceId);
    }
    state = state.copyWith(authStatus: AuthStatus.unauthenticated);
  }

  // ── Handle Status Notification from ESP32 ─────────────────────────────
  void _handleStatusUpdate(List<int> value) {
    _lastStatusReceived = DateTime.now();
    try {
      final jsonStr = utf8.decode(value);
      final Map<String, dynamic> data = json.decode(jsonStr);

      // Handle auth response
      if (data.containsKey('auth_ok')) {
        final authOk = data['auth_ok'] == true;
        state = state.copyWith(
          authStatus: authOk ? AuthStatus.authenticated : AuthStatus.failed,
        );
        if (!authOk) {
          // Wrong password — clear saved password so user is prompted again
          final deviceId = state.device?.remoteId.toString();
          if (deviceId != null) {
            PasswordService.clearPassword(deviceId);
          }
        }
        return;
      }

      if (data['vibration'] != null && (data['vibration'] as num) > 0.5) {
        VibrationLogger.logVibration((data['vibration'] as num).toDouble());
      }

      state = state.copyWith(hardwareStatus: {
        ...state.hardwareStatus,
        ...data,
      });
    } catch (e) {
      print("[BLE] Status decode error: $e");
    }
  }

  // ── Control Loop (acceleration ramp) ──────────────────────────────────
  void _startControlLoop() {
    _controlTimer?.cancel();
    _currentX = 0.0;
    _currentY = 0.0;
    _controlTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (state.status != ConnectionStatus.connected) return;
      if (state.isEmergencyLocked) {
        // Force target to zero while locked
        _targetX = 0.0;
        _targetY = 0.0;
      }
      _rampAndSend();
    });
  }

  void _rampAndSend() {
    // Ramp current toward target
    _currentX = _rampValue(_currentX, _targetX);
    _currentY = _rampValue(_currentY, _targetY);

    _writeMotorCommand(_currentX, _currentY);
  }

  double _rampValue(double current, double target) {
    final diff = target - current;
    if (diff.abs() <= _accelRate) return target;
    return current + (diff > 0 ? _accelRate : -_accelRate);
  }

  Future<void> _writeMotorCommand(double x, double y) async {
    if (_commandCharacteristic == null) return;
    if (state.authStatus != AuthStatus.authenticated) return;
    try {
      final data = json.encode({
        'x': double.parse(x.toStringAsFixed(3)),
        'y': double.parse(y.toStringAsFixed(3)),
        'speed_pct': state.speedLevel,
      });
      await _commandCharacteristic!.write(utf8.encode(data), withoutResponse: true);
    } catch (_) {
      // Silently ignore BLE write failures in control loop
    }
  }

  // ── Heartbeat ──────────────────────────────────────────────────────────
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _lastStatusReceived = DateTime.now();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (state.status != ConnectionStatus.connected) return;
      final elapsed = DateTime.now().difference(_lastStatusReceived);
      if (elapsed > _heartbeatTimeout) {
        print("[HEARTBEAT] No status for ${elapsed.inSeconds}s — reconnecting");
        _onDisconnected();
      }
    });
  }

  // ── Disconnect handler ─────────────────────────────────────────────────
  void _onDisconnected() {
    _controlTimer?.cancel();
    _heartbeatTimer?.cancel();
    _commandCharacteristic = null;
    _statusCharacteristic = null;
    _currentX = 0.0;
    _currentY = 0.0;
    _targetX = 0.0;
    _targetY = 0.0;

    final lastDevice = state.device;
    state = state.copyWith(
      status: ConnectionStatus.disconnected,
      authStatus: AuthStatus.unauthenticated,
    );

    // Auto-reconnect to last device
    if (lastDevice != null && state.reconnectAttempts < _maxReconnectAttempts) {
      _scheduleReconnect(lastDevice);
    } else {
      // Give up after max attempts — restart scan so user can reconnect manually
      startScan();
    }
  }

  // ── Auto-reconnect ─────────────────────────────────────────────────────
  void _scheduleReconnect(BluetoothDevice device) {
    final attempt = state.reconnectAttempts;
    if (attempt >= _maxReconnectAttempts) {
      state = state.copyWith(
        isReconnecting: false,
        error: 'Could not reconnect after $_maxReconnectAttempts attempts.',
      );
      startScan();
      return;
    }

    final delaySec = _reconnectDelays[attempt.clamp(0, _reconnectDelays.length - 1)];
    state = state.copyWith(
      status: ConnectionStatus.reconnecting,
      isReconnecting: true,
      reconnectAttempts: attempt + 1,
    );

    print("[BLE] Auto-reconnect attempt ${attempt + 1} in ${delaySec}s...");

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySec), () async {
      try {
        await device.connect(license: License.free);
        state = state.copyWith(reconnectAttempts: 0, isReconnecting: false);
      } catch (_) {
        _scheduleReconnect(device);
      }
    });
  }

  /// Cancel reconnect and go back to disconnected (user-initiated).
  void cancelReconnect() {
    _reconnectTimer?.cancel();
    state = state.copyWith(
      status: ConnectionStatus.disconnected,
      isReconnecting: false,
      reconnectAttempts: 0,
    );
  }

  // ── Public API ─────────────────────────────────────────────────────────

  void setSpeedLevel(int level) {
    state = state.copyWith(speedLevel: level.clamp(1, 100));
  }

  /// Called by joystick — just sets the target; the ramp loop handles sending.
  void sendJoystickData(double x, double y) {
    if (state.isEmergencyLocked) return;
    if (state.authStatus != AuthStatus.authenticated) return;
    _targetX = x;
    _targetY = y;
  }

  /// Normal soft stop (joystick centered).
  void stopChair() {
    _targetX = 0.0;
    _targetY = 0.0;
  }

  /// Emergency stop: immediate ramp-down to 0, lock chair, sound ESP alarm.
  Future<void> emergencyStop() async {
    _targetX = 0.0;
    _targetY = 0.0;
    state = state.copyWith(isEmergencyLocked: true);
    // Send emergency command to ESP32 (buzzer + hardware lock)
    await sendAlarm();
  }

  /// Unlock the chair after emergency stop (requires explicit user action).
  Future<void> unlockChair() async {
    state = state.copyWith(isEmergencyLocked: false);
    if (_commandCharacteristic != null &&
        state.status == ConnectionStatus.connected &&
        state.authStatus == AuthStatus.authenticated) {
      try {
        final data = json.encode({'unlock': true});
        await _commandCharacteristic!.write(utf8.encode(data), withoutResponse: true);
      } catch (_) {}
    }
  }

  /// Send alarm command to ESP32 (buzzer for 5 seconds).
  Future<void> sendAlarm() async {
    if (_commandCharacteristic == null) return;
    try {
      final data = json.encode({'emergency': true});
      await _commandCharacteristic!.write(utf8.encode(data), withoutResponse: true);
    } catch (_) {}
  }

  Future<void> disconnect() async {
    _controlTimer?.cancel();
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    await state.device?.disconnect();
    state = BluetoothState();
  }
}

final bluetoothProvider =
    NotifierProvider<BluetoothNotifier, BluetoothState>(() {
  return BluetoothNotifier();
});
