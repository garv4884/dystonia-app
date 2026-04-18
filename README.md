# Breaking The Spasms

A premium Flutter application designed to control an ESP32-based wheelchair with safety-first features.

## Features

- **Intuitive Remote Control**: Virtual joystick and physical-style buttons for precise maneuvering.
- **ESP32 Connectivity**: Seamless Bluetooth Low Energy (BLE) integration.
- **Fail-Safe Operation**: Automatic emergency stop if connection is lost (configurable).
- **Flip/Topple Alarm**: Real-time detection of chair instability with haptic and visual updates.
- **SOS Assistance**: One-tap emergency contact dialing and live location sharing via GPS.
- **Hardware Dashboard**: Monitor battery levels, motor status, and sensor health in real-time.

## Technology Stack

- **Frontend**: Flutter (3.x)
- **State Management**: Riverpod (3.x)
- **Connectivity**: Flutter Blue Plus (BLE)
- **Location**: Geolocator & Google Maps
- **Persistence**: Shared Preferences

## Installation & Setup

### 1. Prerequisites
- Flutter SDK (latest stable)
- Android Studio / Xcode
- A Google Maps API Key

### 2. Configure Google Maps API Key
To protect your API key, it is not stored in the repository.
1. Create a file named `android/local.properties` (if it doesn't exist).
2. Add your API key:
   ```properties
   MAPS_API_KEY=YOUR_API_KEY_HERE
   ```
3. The app will automatically inject this key into the Android Manifest during build.

### 3. Build & Run
```bash
flutter pub get
flutter run
```

## ESP32 Configuration

The app expects the ESP32 to host a BLE service with the following default UUIDs:
- **Service**: `4fafc201-1fb5-459e-8fcc-c5c9c331914b`
- **Command Characteristic (Write)**: `beb5483e-36e1-4688-b7f5-ea07361b26a8`
- **Status/Alarm Characteristic (Notify)**: `d2703814-7264-469b-987d-8cd6e530263f`

The status data should be sent from ESP32 as a JSON string:
```json
{
  "battery": 85,
  "motors": "Online",
  "sensors": "Online",
  "flip": false,
  "temp": 32,
  "vibration": 0.1
}
```

## Security & Privacy
- **API Keys**: Secured via `local.properties` and Gradle injection.
- **Git LFS**: Used for tracking binary assets to maintain repository health.
- **Location Data**: Used only for local display and SOS sharing; never stored on external servers by the app logic.

---
Developed as part of the **Dystonia App** project.

