# 🦽 Breaking The Spasms
### Flutter Companion App — Capstone Project (Software Component)

> **"Breaking The Spasms"** is a capstone engineering project focused on designing and building an affordable, safe, and accessible motorised wheelchair system for individuals with dystonia and related neuromuscular conditions. The hardware — a custom ESP32-driven motorised wheelchair with IMU-based tilt sensing, battery monitoring, and motor control — forms the core of the project. This repository contains the **software soul of that system**: a production-grade Flutter mobile application that gives caregivers and users full wireless control, real-time diagnostics, and a comprehensive safety net — all over Bluetooth Low Energy (BLE).

---

## 📖 Project Context

Dystonia is a neurological movement disorder that causes involuntary muscle contractions, leading to abnormal postures and repetitive movements. Patients often lose motor control progressively, making powered mobility aids essential. Off-the-shelf powered wheelchairs are prohibitively expensive, and their control interfaces are rarely tailored for caregivers or for remote digital supervision.

This capstone project set out to bridge that gap. The hardware team designed and assembled a custom wheelchair chassis with dual DC motors, an MPU-6050 IMU for flip detection, a voltage-divider circuit for battery monitoring, and an ESP32 microcontroller as the brain. The **software team** (this repository) designed the companion mobile application that communicates with the ESP32 over BLE and adds an entire layer of intelligent safety logic, UX polish, and emergency response capability that the hardware alone cannot provide.

Together, the hardware and software form a complete, deployable assistive mobility system.

---

## ✨ Feature Overview

### 1. 🕹️ Precision Joystick Control

The control interface is built around a virtual floating joystick rendered on-screen. The joystick reads analog (x, y) deflection continuously and translates it into differential motor drive commands streamed over BLE.

- **Smooth Acceleration Curve**: Movement commands are not sent as raw values. The app applies a software-side acceleration ramp so that the wheelchair never lurches from standstill — preventing sudden inertial shocks for the passenger. Speed ramps up gradually when the joystick is engaged and ramps back down gracefully on release.
- **Speed Limit Slider**: A 1–100% speed limit slider (modelled after a phone volume/brightness slider) lets caregivers set a hard cap on how fast the motors can spin. This value is encoded directly into every BLE movement packet sent to the ESP32, which enforces it at the PWM level.
- **Lock-Aware Control**: The joystick is automatically disabled and visually dimmed when the wheelchair is in emergency lock state or disconnected, preventing accidental commands from reaching the hardware.

### 2. 🔐 Per-Device Password Authentication

Each ESP32 wheelchair has a unique password flashed into its firmware (`DEVICE_PASSWORD` constant). When the app connects to a wheelchair over BLE, it:

1. Detects the unauthenticated state and immediately prompts the user for the wheelchair's password via a dialog.
2. Sends the password as a JSON `auth` command over BLE.
3. The ESP32 validates the password and responds with `auth_ok: true/false`.
4. Only after successful authentication does the app unlock the control interface.

Saved passwords are stored securely using `SharedPreferences` keyed to the device's BLE MAC address, so repeat connections are seamless. The "Forget Device" option lets caregivers wipe the saved credential.

### 3. 🚨 Emergency Stop System

A dedicated **Emergency Stop** button is always visible on the control screen. When triggered:

- A confirmation dialog appears (to prevent accidental activation).
- The app sends an `{ "emergency": true }` command over BLE.
- The ESP32 immediately cuts motor PWM to zero, activates the buzzer alarm for 5 seconds, and enters a **hard lock state** — rejecting all further movement commands until an explicit unlock is sent.
- On the app side, a persistent orange lock banner is shown and all joystick input is blocked.
- **Unlock** requires a deliberate confirmation dialog — sending `{ "unlock": true }` to resume normal operation.

The lock state persists even if the app disconnects and reconnects, because the ESP32 maintains the lock flag in firmware. This is a critical safety guarantee.

### 4. 📡 Robust BLE Connectivity & Auto-Reconnect

Bluetooth links in real-world environments are unreliable. The app implements a production-grade connection lifecycle:

- **Scanning**: Scans for nearby BLE devices and filters for the wheelchair by service UUID.
- **Exponential Backoff Reconnect**: If the connection drops unexpectedly (e.g. user moved out of range), the app automatically attempts to reconnect using an exponential backoff strategy — retrying at 2s, 4s, 8s, 16s, 32s intervals (up to 5 attempts).
- **Heartbeat / Watchdog**: The ESP32 runs a 3-second watchdog timer. If no BLE command is received for 3 seconds, the motors are cut — so a crashed phone cannot leave the chair running uncontrolled.
- **Auto-Stop on Disconnect**: Configurable in Settings. When enabled, the app sends a stop command immediately before dropping the BLE link when intentionally disconnecting.
- **Reconnect Banner**: A live banner on the control screen shows reconnect attempt number so caregivers always know the link status.

### 5. 🆘 SOS & Emergency Response

The Emergency page provides a full-featured assistive emergency response system:

- **SOS Button (Long Press)**: A large, prominent SOS button requires a deliberate long-press to activate (prevents accidental triggers). Triggering it:
  - Initiates a phone call to the configured primary emergency contact.
  - Sends an SMS with a pre-built distress message to all configured SMS contacts.
  - Transmits a BLE buzzer alarm command to the wheelchair.
- **Primary Call Contact**: One contact designated as the primary recipient of an emergency phone call.
- **Multiple SMS Contacts**: An expandable list of contacts who each receive an SMS during SOS. Managed independently from the call contact.
- **Live GPS Location Sharing**: Fetches the device's current GPS coordinates using `geolocator` and shares a Google Maps link via the OS share sheet — allowing family members to see exactly where the wheelchair is.
- **Manual BLE Alarm**: A standalone button to trigger the wheelchair's buzzer alarm independently (e.g., to attract attention in a crowd) without initiating a full SOS.

### 6. 📊 Real-Time Hardware Dashboard

The home dashboard pulls live telemetry from the ESP32 status notifications and visualises them clearly:

- **Battery Level**: Live percentage with a colour-coded progress bar (green → yellow → red) and estimated remaining hours.
- **Motor Status**: Shows `Online` or `Error` for left and right motors.
- **IMU / Sensor Health**: Shows whether the MPU-6050 is reporting correctly.
- **ESP32 Core Temperature**: Displays the onboard temperature to flag overheating.
- **Flip/Topple Detection**: If the IMU detects the chair has tipped beyond a threshold angle, a red `FLIP DETECTED!` banner appears on the Emergency page immediately.
- **Connection Status Card**: Shows whether the chair is paired, and navigates to Settings for pairing when tapped.

### 7. 📳 Vibration Event Logging

The app subscribes to vibration and impact data from the MPU-6050 via BLE notifications. Significant vibration events above a configurable threshold are:

- Logged locally with a timestamp using the custom `VibrationLogger` service.
- Viewable in a dedicated log sheet accessible from both the Dashboard and Settings.
- Clearable with one tap.

This log is useful for caregivers and clinicians to review if the user experienced rough terrain, near-tips, or impacts during a trip.

### 8. 🌗 Full Light / Dark Mode

The app ships with a complete dual-theme system:

- **Dark Mode** (default): Deep dark backgrounds with vibrant teal/cyan accents for excellent readability in all lighting conditions.
- **Light Mode**: Clean, bright surfaces with the same accent colour palette — every element has been individually reviewed for contrast compliance.
- The toggle is a simple switch in **Settings → Appearance**. The theme switches instantly across the entire app, including dialogs, banners, and all text elements.
- No element uses hardcoded colours — every colour references the Material3 `ColorScheme` so switching is seamless.
- Theme preference is persisted across app restarts via `SharedPreferences`.

---

## 🏗️ Architecture & Technical Design

### App Architecture

The app follows a feature-first architecture with a clean separation of concerns:

```
lib/
├── main.dart                        # App entry point, theme wiring
├── core/                            # Shared utilities and services
│   ├── app_colors.dart              # Dual-mode colour palette
│   ├── app_theme.dart               # Material3 ThemeData (light + dark)
│   ├── emergency_service.dart       # SOS logic: calls, SMS, BLE alarm
│   ├── permission_service.dart      # Android/iOS permission negotiation
│   ├── vibration_logger.dart        # Event logging to local storage
│   └── vibration_service.dart       # IMU vibration threshold processor
├── providers/                       # Riverpod state providers
│   ├── settings_provider.dart       # App-wide settings + persistence
│   └── home_index_provider.dart     # Bottom navigation state
└── features/
    ├── home/                        # Dashboard page
    ├── control/                     # Joystick, speed slider, banners
    ├── emergency/                   # SOS button and action tiles
    ├── settings/                    # All configuration options
    └── connectivity/                # BLE logic
        ├── bluetooth_provider.dart  # Core BLE state machine (Riverpod)
        └── password_service.dart    # Credential store per device
```

### State Management — Riverpod

The app uses **Riverpod 3.x** throughout, with no `setState` except in isolated widget-local UI (e.g., slider drag, dialog toggle). Key providers:

| Provider | Type | Responsibility |
|---|---|---|
| `bluetoothProvider` | `StateNotifier` | Full BLE connection lifecycle, scan, auth, commands, telemetry |
| `settingsProvider` | `StateNotifier` | All user settings, persisted to SharedPreferences |
| `homeIndexProvider` | `StateNotifier` | Active tab index for bottom navigation |

Every UI widget observes only the slice of state it needs via `ref.watch()`, ensuring minimal rebuilds.

### BLE Communication Protocol

All communication between the Flutter app and the ESP32 uses JSON payloads transmitted over BLE Write (app → ESP32) and BLE Notify (ESP32 → app) characteristics.

**App → ESP32 (Write Characteristic)**

| Command | Payload | Description |
|---|---|---|
| Movement | `{"x": float, "y": float, "speed_pct": int}` | Joystick deflection + speed cap |
| Authenticate | `{"auth": "PASSWORD"}` | Send device password for validation |
| Emergency Stop | `{"emergency": true}` | Cut motors, buzz, lock chair |
| Unlock | `{"unlock": true}` | Exit emergency lock state |

**ESP32 → App (Notify Characteristic)**

```json
{
  "battery": 85,
  "temp": 34,
  "motors": "Online",
  "sensors": "Online",
  "flip": false,
  "vibration": 0.12,
  "auth_ok": true
}
```

### Motor Control & Acceleration (Firmware Side)

The firmware (`esp32_firmware/wheelchair_ble_controller.ino`) runs at 50Hz and implements:

- **Hardware PWM** via ESP32 LEDC channels on the L298N H-bridge enable pins, giving smooth 8-bit (0–255) motor speed control.
- **Software acceleration ramping** — the target PWM is never jumped to directly. Instead, the current PWM creeps toward the target by a fixed step per cycle, capping the rate of change. This limits the jerk experienced by the seated user.
- **Watchdog timer** — if no BLE packet arrives within 3 seconds, a safety timer fires and zeros all motor outputs.
- **Emergency lock flag** — a boolean in firmware that, once set by an `emergency` command, prevents any movement command from being applied until an explicit `unlock` command clears it.

### Flip Detection (IMU)

The MPU-6050 IMU is read over I2C in the firmware loop. Raw accelerometer data is used to compute the tilt angle. If the roll or pitch angle exceeds the defined `FLIP_THRESHOLD_DEG`, the firmware:

1. Sets `flip: true` in the next status notification payload.
2. Triggers the buzzer.
3. Engages the emergency motor cut.

The Flutter app receives this flag in the BLE notification and immediately surfaces the `FLIP DETECTED!` banner on the Emergency page.

---

## 📦 Technology Stack

| Layer | Technology | Version |
|---|---|---|
| UI Framework | Flutter | 3.x (Dart SDK ^3.9.2) |
| State Management | Riverpod | ^3.3.1 |
| BLE Communication | flutter_blue_plus | ^2.2.1 |
| Virtual Joystick | flutter_joystick | ^0.2.2 |
| Typography | google_fonts (Outfit) | ^8.0.2 |
| Animations | animations | ^2.1.2 |
| Location / GPS | geolocator | ^13.0.2 |
| SMS / Share | share_plus | ^12.0.2 |
| Deep Links / Calls | url_launcher | ^6.3.2 |
| Local Storage | shared_preferences | ^2.5.2 |
| File I/O (Logs) | path_provider | ^2.1.5 |
| Permissions | permission_handler | ^12.0.1 |
| Vibration | vibration | ^3.1.8 |
| Styling | flutter_svg, Material3 | ^2.2.4 |
| Firmware Language | Arduino C++ on ESP32 | ArduinoJson v7 |

---

## ⚡ Hardware Components (Context)

While this repository focuses on the software, here is the hardware the app is designed to interface with:

| Component | Role |
|---|---|
| **ESP32 DevKit** | BLE server, motor controller, sensor hub |
| **L298N H-Bridge** | Dual DC motor driver (left + right wheel) |
| **MPU-6050 IMU** | 6-axis accelerometer/gyroscope for flip detection |
| **Active Buzzer (GPIO13)** | Audible alarm for emergency events |
| **Voltage Divider (GPIO34)** | Battery level sensing (100kΩ / 27kΩ resistors) |
| **DC Motors (x2)** | Wheelchair drive wheels |
| **LiPo / SLA Battery** | Power supply |

### ESP32 Pin Mapping

| Function | GPIO |
|---|---|
| Motor Left IN1 / IN2 | 25, 26 |
| Motor Left EN (PWM) | 27 |
| Motor Right IN3 / IN4 | 32, 33 |
| Motor Right EN (PWM) | 14 |
| Buzzer | 13 |
| Battery ADC | 34 |
| IMU SDA / SCL | 21, 22 |

### BLE Service UUIDs

These UUIDs are shared between the firmware and the Flutter app and must match exactly:

| Role | UUID |
|---|---|
| BLE Service | `4fafc201-1fb5-459e-8fcc-c5c9c331914b` |
| Command Characteristic (Write) | `beb5483e-36e1-4688-b7f5-ea07361b26a8` |
| Status Characteristic (Notify) | `d2703814-7264-469b-987d-8cd6e530263f` |

---

## 🚀 Installation & Setup

### Prerequisites

- Flutter SDK (stable channel, 3.x)
- Android Studio with Android SDK (API 23+)
- A physical Android device (BLE is not supported in Android emulators)
- Arduino IDE with ESP32 board support installed

### 1. Clone the Repository

```bash
git clone https://github.com/your-org/breaking-the-spasms.git
cd breaking-the-spasms
```

### 2. Install Flutter Dependencies

```bash
flutter pub get
```

### 3. Run the App

```bash
# On a connected physical Android device
flutter run

# Release build APK
flutter build apk --release
```

> **Note:** `flutter run -d chrome` will launch on Web for UI development purposes. BLE features are gracefully disabled (the app detects `kIsWeb` and bypasses native permission/BLE calls).

---

## 🔧 Flashing the ESP32 Firmware

1. Open `esp32_firmware/wheelchair_ble_controller.ino` in the Arduino IDE.
2. Install required libraries via the Library Manager:
   - **ArduinoJson** by Benoit Blanchon (v7.x)
   - **ESP32 BLE Arduino** (bundled with the `esp32` Arduino core)
3. **Set a unique password** for each physical wheelchair unit:
   ```cpp
   #define DEVICE_PASSWORD  "YOUR_UNIQUE_PASSWORD_HERE"
   ```
4. Select board: `ESP32 Dev Module` (or your specific variant).
5. Upload the sketch. The ESP32 will begin advertising as `WheelchairBLE` on boot.

> ⚠️ **Security Note:** Every wheelchair unit **must** have a different password embedded at compile time. Document each unit's password securely and distribute it only to the intended caregiver.

---

## 🔒 Security & Safety Design

### Password-Per-Device Authentication
The BLE GATT server is open for connection (no BLE pairing PIN), but the command characteristic ignores all movement commands until a valid password has been received and verified. This means a nearby phone cannot accidentally control an unrelated wheelchair just by connecting to its BLE advertisement.

### Emergency Lock (Fail-Safe by Design)
The emergency lock is enforced in **firmware**, not just the app. Even if the app crashes, the phone is switched, or a different phone connects — the ESP32 will refuse movement commands until the explicit `unlock` JSON command is sent by an authenticated client. This is a safety-critical design decision ensuring the hardware remains safe under software failure conditions.

### Auto-Stop Watchdog
The firmware watchdog runs independently of BLE. If the ESP32 stops receiving any BLE packet for 3 seconds, all motors are cut to zero. This guards against app crashes, phone battery death, and BLE link congestion.

### Location Data Privacy
GPS coordinates are fetched on-demand only when the user explicitly triggers "Share Live Location" or a full SOS. Location data is **never** stored on any server, logged to disk, or transmitted automatically. It is used solely to construct a one-time share link sent via the device's native OS share sheet.

---

## 📁 Repository Structure

```
breaking-the-spasms/
├── lib/                     # Flutter application source
│   ├── main.dart
│   ├── core/                # Services, theme, colours
│   ├── providers/           # Riverpod state management
│   └── features/
│       ├── home/            # Dashboard
│       ├── control/         # Joystick control interface
│       ├── emergency/       # SOS and emergency tools
│       ├── settings/        # Configuration
│       └── connectivity/    # BLE provider + password service
├── esp32_firmware/
│   └── wheelchair_ble_controller.ino   # ESP32 Arduino firmware (v2.0)
├── android/                 # Android platform files
├── ios/                     # iOS platform files
├── pubspec.yaml             # Dart package manifest
└── README.md                # This file
```

---

## 👥 Team & Acknowledgements

This project was developed as a **final-year capstone project**. The hardware design, PCB layout, chassis fabrication, and motor driver integration were handled by the hardware engineering team. The Flutter application and ESP32 firmware communication layer were designed and built by the software team.

Special thanks to the patients and caregivers who provided feedback on the control interface ergonomics, which directly shaped design decisions around joystick sensitivity, emergency button sizing, and the lock/unlock flow.

---

## 📄 License

This project is developed for academic and research purposes as part of a capstone programme. All rights reserved by the project team and their institution. Contact the team before reuse or redistribution.

---

*Breaking The Spasms — Giving mobility back, one connection at a time.*
