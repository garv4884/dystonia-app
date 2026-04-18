# Breaking The Spasms

A premium Flutter application designed to control an ESP32-based wheelchair with safety-first features.

## Features

- **Intuitive Remote Control**: Virtual joystick and physical-style buttons for precise maneuvering.
- **ESP32 Connectivity**: Seamless Bluetooth Low Energy (BLE) integration.
- **Fail-Safe Operation**: Automatic emergency stop if connection is lost.
- **Flip/Topple Alarm**: Real-time detection of chair instability with haptic and visual alerts.
- **Vibration Logging**: Tracks and timestamps excessive wobbles for health monitoring.
- **Hardware Dashboard**: Monitor battery levels, motor status, and sensor health.

## Technology Stack

- **Frontend**: Flutter (3.x)
- **State Management**: Riverpod
- **Connectivity**: Flutter Blue Plus (BLE)
- **Styling**: Google Fonts (Outfit), Custom Dark Theme
- **Logging**: Path Provider & Intl

## Setup and Build

1. **Install Dependencies**:
   ```bash
   flutter pub get
   ```

2. **Run on Android**:
   ```bash
   flutter run
   ```

3. **Build APK**:
   ```bash
   flutter build apk --release
   ```

## ESP32 Configuration

The app expects the ESP32 to host a BLE service with the following UUIDs:
- **Service**: `4fafc201-1fb5-459e-8fcc-c5c9c331914b`
- **Command Characteristic (Write)**: `beb5483e-36e1-4688-b7f5-ea07361b26a8`
- **Status/Alarm Characteristic (Notify)**: `d2703814-7264-469b-987d-8cd6e530263f`

The status data should be sent as a JSON string:
```json
{
  "battery": 85,
  "motors": "Online",
  "sensors": "Online",
  "flip": false,
  "temp": 32
}
```
"# dystonia-app" 
