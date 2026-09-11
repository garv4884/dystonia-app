/**
 * ============================================================
 *  Breaking The Spasms – ESP32 Wheelchair BLE Controller v2.0
 * ============================================================
 *
 * Hardware:
 *   - ESP32 (DevKit or similar)
 *   - L298N H-bridge motor driver (or L9110S)
 *   - MPU-6050 IMU (I2C: SDA=GPIO21, SCL=GPIO22)
 *   - Battery voltage divider on GPIO34 (100kΩ / 27kΩ → 0–4.2V → 0–3.3V)
 *   - Passive/active buzzer on GPIO13 (active buzzer recommended)
 *
 * Libraries required (install via Arduino Library Manager):
 *   - ArduinoJson  (by Benoit Blanchon, v7.x)
 *   - ESP32 BLE Arduino (bundled with the esp32 Arduino core)
 *   - Wire (built-in)
 *
 * UUIDs MUST match bluetooth_provider.dart exactly:
 *   Service  : 4fafc201-1fb5-459e-8fcc-c5c9c331914b
 *   Command  : beb5483e-36e1-4688-b7f5-ea07361b26a8  (Write / Write No Response)
 *   Status   : d2703814-7264-469b-987d-8cd6e530263f  (Notify)
 *
 * Command protocol (Flutter → ESP32):
 *   Movement:   {"x": -1.0..1.0, "y": -1.0..1.0, "speed_pct": 1..100}
 *   Auth:       {"auth": "PASSWORD"}
 *   Emergency:  {"emergency": true}
 *   Unlock:     {"unlock": true}
 *
 * Status protocol (ESP32 → Flutter):
 *   {"battery": 0-100, "temp": °C, "motors": "Online"|"Error",
 *    "sensors": "Online"|"Error", "flip": false|true, "vibration": 0.0-1.0}
 *   Auth response: {"auth_ok": true|false}
 *
 * IMPORTANT: Change DEVICE_PASSWORD to a unique value per wheelchair before
 *            flashing. Each wheelchair should have a different password.
 * ============================================================
 */

#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Wire.h>
#include <ArduinoJson.h>

// ─── SECURITY ─────────────────────────────────────────────────
// *** CHANGE THIS TO A UNIQUE PASSWORD FOR EACH WHEELCHAIR ***
#define DEVICE_PASSWORD  "12345"

// ─── BLE UUIDs ────────────────────────────────────────────────
#define SERVICE_UUID     "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CMD_CHAR_UUID    "beb5483e-36e1-4688-b7f5-ea07361b26a8"
#define STATUS_CHAR_UUID "d2703814-7264-469b-987d-8cd6e530263f"

// ─── Motor Driver Pins (L298N) ─────────────────────────────────
#define MOTOR_L_IN1  25
#define MOTOR_L_IN2  26
#define MOTOR_L_EN   27   // PWM enable
#define MOTOR_R_IN3  32
#define MOTOR_R_IN4  33
#define MOTOR_R_EN   14   // PWM enable

// ─── PWM ──────────────────────────────────────────────────────
#define PWM_CH_LEFT   0
#define PWM_CH_RIGHT  1
#define PWM_FREQ      1000
#define PWM_RES       8       // 8-bit (0–255)

// ─── Buzzer ───────────────────────────────────────────────────
#define BUZZER_PIN    13      // Active buzzer (HIGH = on)
#define ALARM_DURATION_MS 5000

// ─── Battery ─────────────────────────────────────────────────
#define BATTERY_PIN   34
#define VREF          3.3f
#define ADC_MAX       4095.0f
#define VDIV_FACTOR   4.70f   // (100kΩ + 27kΩ) / 27kΩ
#define VBAT_MAX      4.2f
#define VBAT_MIN      3.0f

// ─── MPU-6050 ─────────────────────────────────────────────────
#define MPU_ADDR        0x68
#define ACCEL_XOUT_H    0x3B
#define FLIP_THRESHOLD  0.70f  // |sin(angle)| > 0.70 ≈ 44° tilt

// ─── Timing ───────────────────────────────────────────────────
#define STATUS_INTERVAL_MS    500
#define CONTROL_LOOP_MS       20    // 50 Hz
#define WATCHDOG_TIMEOUT_MS   3000  // Stop motors if no command for 3s
#define ACCEL_RATE            0.04f // Ramp 4% per 20ms tick (≈0.5s to full)

// ─── Globals ──────────────────────────────────────────────────
BLEServer*          pServer     = nullptr;
BLECharacteristic*  pCmdChar    = nullptr;
BLECharacteristic*  pStatusChar = nullptr;

volatile bool bleConnected    = false;
volatile bool bleDisconnected = false;

// Command targets (set by BLE callback, read by control loop)
volatile float cmdX       = 0.0f;
volatile float cmdY       = 0.0f;
volatile int   speedPct   = 50;   // 1–100

// Ramped current values
float currentX = 0.0f;
float currentY = 0.0f;

// Auth & lock state
bool  authenticated   = false;
bool  emergencyLocked = false;

// Alarm state
bool          alarmActive    = false;
unsigned long alarmStartTime = 0;

// Watchdog
unsigned long lastCommandTime = 0;

// Sensor state
bool  mpuOk        = false;
bool  isFlipped    = false;
float vibrationVal = 0.0f;
int   batteryPct   = 0;
int   espTempC     = 0;
float prevAccelMag = 1.0f;

unsigned long lastStatusTime    = 0;
unsigned long lastControlTime   = 0;

// ─── BLE Server Callbacks ─────────────────────────────────────
class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* s) override {
    bleConnected    = true;
    bleDisconnected = false;
    authenticated   = false;   // Must re-authenticate each connection
    emergencyLocked = false;
    cmdX = 0.0f;
    cmdY = 0.0f;
    Serial.println("[BLE] Client connected – waiting for auth");
    // Restart advertising so additional clients can see us (not connect)
    BLEDevice::startAdvertising();
  }
  void onDisconnect(BLEServer* s) override {
    bleConnected    = false;
    bleDisconnected = true;
    authenticated   = false;
    Serial.println("[BLE] Client disconnected");
  }
};

// ─── Command Characteristic Callbacks ────────────────────────
class CommandCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* pChar) override {
    std::string raw = pChar->getValue();
    if (raw.empty()) return;

    StaticJsonDocument<256> doc;
    DeserializationError err = deserializeJson(doc, raw.c_str());
    if (err) {
      Serial.printf("[CMD] Parse error: %s\n", err.c_str());
      return;
    }

    // ── Auth command ────────────────────────────────────────
    if (doc.containsKey("auth")) {
      const char* pwd = doc["auth"] | "";
      bool ok = (strcmp(pwd, DEVICE_PASSWORD) == 0);
      authenticated = ok;
      Serial.printf("[AUTH] %s\n", ok ? "SUCCESS" : "FAILED – wrong password");

      // Send auth response via status characteristic
      StaticJsonDocument<64> resp;
      resp["auth_ok"] = ok;
      char buf[64];
      serializeJson(resp, buf, sizeof(buf));
      if (pStatusChar) {
        pStatusChar->setValue((uint8_t*)buf, strlen(buf));
        pStatusChar->notify();
      }
      return;
    }

    // ── Unlock command ──────────────────────────────────────
    if (doc["unlock"] | false) {
      if (authenticated) {
        emergencyLocked = false;
        alarmActive     = false;
        digitalWrite(BUZZER_PIN, LOW);
        Serial.println("[UNLOCK] Wheelchair unlocked");
      } else {
        Serial.println("[UNLOCK] Rejected – not authenticated");
      }
      return;
    }

    // ── Emergency command ────────────────────────────────────
    if (doc["emergency"] | false) {
      cmdX = 0.0f;
      cmdY = 0.0f;
      emergencyLocked = true;
      alarmActive     = true;
      alarmStartTime  = millis();
      Serial.println("[EMERGENCY] Stop + alarm triggered");
      return;
    }

    // ── Movement command (requires auth + not locked) ────────
    if (!authenticated) {
      Serial.println("[CMD] Rejected – not authenticated");
      return;
    }
    if (emergencyLocked) {
      Serial.println("[CMD] Rejected – emergency locked");
      return;
    }

    cmdX     = constrain((float)(doc["x"] | 0.0f), -1.0f, 1.0f);
    cmdY     = constrain((float)(doc["y"] | 0.0f), -1.0f, 1.0f);
    speedPct = constrain((int)(doc["speed_pct"] | 50), 1, 100);
    lastCommandTime = millis();

    Serial.printf("[CMD] x=%.2f y=%.2f speed=%d%%\n", cmdX, cmdY, speedPct);
  }
};

// ─── Motor Control ────────────────────────────────────────────
/**
 * Tank-style differential drive.
 * left  = y + x   right = y - x
 * Speed is scaled by speedPct (1–100% of 255 PWM).
 */
void driveMotors(float x, float y) {
  int maxPWM = (int)((speedPct / 100.0f) * 255.0f);
  maxPWM = constrain(maxPWM, 0, 255);

  float left  = constrain(y + x, -1.0f, 1.0f);
  float right = constrain(y - x, -1.0f, 1.0f);

  int leftPWM  = (int)(fabsf(left)  * maxPWM);
  int rightPWM = (int)(fabsf(right) * maxPWM);

  // Left motor direction
  if (left > 0.05f) {
    digitalWrite(MOTOR_L_IN1, HIGH);
    digitalWrite(MOTOR_L_IN2, LOW);
  } else if (left < -0.05f) {
    digitalWrite(MOTOR_L_IN1, LOW);
    digitalWrite(MOTOR_L_IN2, HIGH);
  } else {
    digitalWrite(MOTOR_L_IN1, LOW);
    digitalWrite(MOTOR_L_IN2, LOW);
    leftPWM = 0;
  }

  // Right motor direction
  if (right > 0.05f) {
    digitalWrite(MOTOR_R_IN3, HIGH);
    digitalWrite(MOTOR_R_IN4, LOW);
  } else if (right < -0.05f) {
    digitalWrite(MOTOR_R_IN3, LOW);
    digitalWrite(MOTOR_R_IN4, HIGH);
  } else {
    digitalWrite(MOTOR_R_IN3, LOW);
    digitalWrite(MOTOR_R_IN4, LOW);
    rightPWM = 0;
  }

  ledcWrite(PWM_CH_LEFT,  leftPWM);
  ledcWrite(PWM_CH_RIGHT, rightPWM);
}

void stopMotors() {
  currentX = 0.0f;
  currentY = 0.0f;
  driveMotors(0.0f, 0.0f);
}

// ─── Software Acceleration Ramp ───────────────────────────────
/**
 * Smoothly ramps currentX/currentY toward cmdX/cmdY.
 * Called every CONTROL_LOOP_MS (20ms).
 * This prevents sudden inertial jerks on the wheelchair.
 */
void updateRamp() {
  float targetX = (emergencyLocked || !authenticated) ? 0.0f : cmdX;
  float targetY = (emergencyLocked || !authenticated) ? 0.0f : cmdY;

  // Ramp X
  float diffX = targetX - currentX;
  if (fabsf(diffX) <= ACCEL_RATE) currentX = targetX;
  else currentX += (diffX > 0) ? ACCEL_RATE : -ACCEL_RATE;

  // Ramp Y
  float diffY = targetY - currentY;
  if (fabsf(diffY) <= ACCEL_RATE) currentY = targetY;
  else currentY += (diffY > 0) ? ACCEL_RATE : -ACCEL_RATE;

  driveMotors(currentX, currentY);
}

// ─── MPU-6050 ─────────────────────────────────────────────────
bool initMPU() {
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(0x6B);
  Wire.write(0x00);  // Wake up
  return Wire.endTransmission() == 0;
}

struct Accel { float x, y, z; };

Accel readAccel() {
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(ACCEL_XOUT_H);
  Wire.endTransmission(false);
  Wire.requestFrom((uint8_t)MPU_ADDR, (uint8_t)6, true);

  int16_t ax = (Wire.read() << 8) | Wire.read();
  int16_t ay = (Wire.read() << 8) | Wire.read();
  int16_t az = (Wire.read() << 8) | Wire.read();

  return { ax / 16384.0f, ay / 16384.0f, az / 16384.0f };
}

bool detectFlip(Accel a) {
  float mag = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);
  if (mag < 0.5f) return false;
  return (fabsf(a.x / mag) > FLIP_THRESHOLD ||
          fabsf(a.y / mag) > FLIP_THRESHOLD);
}

float computeVibration(Accel a) {
  float mag   = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);
  float delta = fabsf(mag - prevAccelMag);
  prevAccelMag = mag;
  return constrain(delta / 2.0f, 0.0f, 1.0f);
}

// ─── Battery ─────────────────────────────────────────────────
int readBatteryPercent() {
  uint32_t sum = 0;
  for (int i = 0; i < 8; i++) {
    sum += analogRead(BATTERY_PIN);
    delayMicroseconds(100);
  }
  float vadc = (sum / 8.0f) / ADC_MAX * VREF;
  float vbat = vadc * VDIV_FACTOR;
  float pct  = (vbat - VBAT_MIN) / (VBAT_MAX - VBAT_MIN) * 100.0f;
  return (int)constrain(pct, 0.0f, 100.0f);
}

// ─── Status Notification ─────────────────────────────────────
void sendStatus() {
  if (!bleConnected || pStatusChar == nullptr) return;

  StaticJsonDocument<256> doc;
  doc["battery"]   = batteryPct;
  doc["temp"]      = espTempC;
  doc["motors"]    = (emergencyLocked) ? "Locked" : "Online";
  doc["sensors"]   = mpuOk ? "Online" : "Error";
  doc["flip"]      = isFlipped;
  doc["vibration"] = vibrationVal;
  doc["locked"]    = emergencyLocked;

  char buf[256];
  serializeJson(doc, buf, sizeof(buf));
  pStatusChar->setValue((uint8_t*)buf, strlen(buf));
  pStatusChar->notify();
}

// ─── Setup ────────────────────────────────────────────────────
void setup() {
  Serial.begin(115200);
  Serial.println("\n[BOOT] Breaking The Spasms – ESP32 BLE Controller v2.0");

  // Motor GPIO
  pinMode(MOTOR_L_IN1, OUTPUT);
  pinMode(MOTOR_L_IN2, OUTPUT);
  pinMode(MOTOR_R_IN3, OUTPUT);
  pinMode(MOTOR_R_IN4, OUTPUT);

  // Buzzer
  pinMode(BUZZER_PIN, OUTPUT);
  digitalWrite(BUZZER_PIN, LOW);

  // PWM channels
  ledcSetup(PWM_CH_LEFT,  PWM_FREQ, PWM_RES);
  ledcSetup(PWM_CH_RIGHT, PWM_FREQ, PWM_RES);
  ledcAttachPin(MOTOR_L_EN, PWM_CH_LEFT);
  ledcAttachPin(MOTOR_R_EN, PWM_CH_RIGHT);
  stopMotors();

  // ADC
  analogReadResolution(12);
  analogSetAttenuation(ADC_11db);

  // MPU-6050
  Wire.begin();
  mpuOk = initMPU();
  Serial.printf("[MPU] %s\n", mpuOk ? "OK" : "NOT FOUND");

  // BLE setup
  BLEDevice::init("WheelchairBTS");
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService* pService = pServer->createService(SERVICE_UUID);

  // Command characteristic: Write + Write Without Response
  pCmdChar = pService->createCharacteristic(
      CMD_CHAR_UUID,
      BLECharacteristic::PROPERTY_WRITE |
      BLECharacteristic::PROPERTY_WRITE_NR
  );
  pCmdChar->setCallbacks(new CommandCallbacks());

  // Status characteristic: Notify
  pStatusChar = pService->createCharacteristic(
      STATUS_CHAR_UUID,
      BLECharacteristic::PROPERTY_NOTIFY
  );
  pStatusChar->addDescriptor(new BLE2902());

  pService->start();

  BLEAdvertising* pAdv = BLEDevice::getAdvertising();
  pAdv->addServiceUUID(SERVICE_UUID);
  pAdv->setScanResponse(true);
  pAdv->setMinPreferred(0x06);
  pAdv->setMinPreferred(0x12);
  BLEDevice::startAdvertising();

  Serial.println("[BLE] Advertising as 'WheelchairBTS'");
  Serial.printf("[SECURITY] Device password: %s\n", DEVICE_PASSWORD);
  Serial.println("[READY] Waiting for Flutter app connection...");
}

// ─── Main Loop ────────────────────────────────────────────────
void loop() {
  unsigned long now = millis();

  // ── Handle BLE disconnect ──────────────────────────────────
  if (bleDisconnected) {
    bleDisconnected = false;
    cmdX = 0.0f;
    cmdY = 0.0f;
    stopMotors();
    emergencyLocked = false;   // Reset lock on disconnect (new session)
    alarmActive     = false;
    digitalWrite(BUZZER_PIN, LOW);
    Serial.println("[SAFETY] BLE lost – motors stopped, restarting advertising");
    BLEDevice::startAdvertising();
  }

  // ── Watchdog: stop motors if no command received for 3s ───
  if (bleConnected && authenticated && !emergencyLocked) {
    if (now - lastCommandTime > WATCHDOG_TIMEOUT_MS) {
      if (cmdX != 0.0f || cmdY != 0.0f) {
        cmdX = 0.0f;
        cmdY = 0.0f;
        Serial.println("[WATCHDOG] No command for 3s – safety stop");
      }
    }
  }

  // ── Control loop at 50 Hz (with acceleration ramp) ────────
  if (now - lastControlTime >= CONTROL_LOOP_MS) {
    lastControlTime = now;
    updateRamp();
  }

  // ── Alarm management ──────────────────────────────────────
  if (alarmActive) {
    if (now - alarmStartTime <= ALARM_DURATION_MS) {
      // Beep pattern: 500ms on, 250ms off
      unsigned long elapsed = now - alarmStartTime;
      bool beepOn = ((elapsed / 500) % 2 == 0);
      digitalWrite(BUZZER_PIN, beepOn ? HIGH : LOW);
    } else {
      // Alarm finished — buzzer off, chair remains LOCKED
      alarmActive = false;
      digitalWrite(BUZZER_PIN, LOW);
      Serial.println("[ALARM] Buzzer off – chair remains locked");
    }
  }

  // ── Sensor + status update every 500ms ───────────────────
  if (now - lastStatusTime >= STATUS_INTERVAL_MS) {
    lastStatusTime = now;

    batteryPct = readBatteryPercent();
    espTempC   = (int)temperatureRead();

    if (mpuOk) {
      Accel a    = readAccel();
      isFlipped  = detectFlip(a);
      vibrationVal = computeVibration(a);

      // Auto-trigger alarm on flip detection (hardware-side safety)
      if (isFlipped && !alarmActive && bleConnected) {
        alarmActive    = true;
        alarmStartTime = now;
        emergencyLocked = true;
        Serial.println("[FLIP] Wheelchair tipped – auto emergency lock");
      }
    } else {
      mpuOk = initMPU();  // Retry MPU init
    }

    sendStatus();

    Serial.printf("[STATUS] bat=%d%% temp=%dC flip=%s vib=%.2f auth=%s locked=%s\n",
                  batteryPct, espTempC,
                  isFlipped ? "YES" : "no", vibrationVal,
                  authenticated ? "YES" : "no",
                  emergencyLocked ? "YES" : "no");
  }
}
