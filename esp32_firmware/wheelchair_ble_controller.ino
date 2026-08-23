/**
 * ============================================================
 *  Breaking The Spasms – ESP32 Wheelchair BLE Controller
 * ============================================================
 *
 * Hardware:
 *   - ESP32 (DevKit or similar)
 *   - L298N H-bridge motor driver (or L9110S)
 *   - MPU-6050 IMU (I2C: SDA=GPIO21, SCL=GPIO22)
 *   - Battery voltage divider on GPIO34 (100kΩ / 27kΩ → 0–4.2V → 0–3.3V)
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
 * Joystick protocol (Flutter → ESP32):
 *   {"x": -1.0..1.0, "y": -1.0..1.0, "speed": "slow"|"normal"|"fast"}
 *   x > 0 → turn right, x < 0 → turn left
 *   y > 0 → forward,    y < 0 → backward
 *
 * Status protocol (ESP32 → Flutter):
 *   {"battery": 0-100, "temp": °C, "motors": "Online"|"Error",
 *    "sensors": "Online"|"Error", "flip": false|true, "vibration": 0.0-1.0}
 * ============================================================
 */

#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Wire.h>
#include <ArduinoJson.h>

// ─── BLE UUIDs ───────────────────────────────────────────────
#define SERVICE_UUID     "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CMD_CHAR_UUID    "beb5483e-36e1-4688-b7f5-ea07361b26a8"
#define STATUS_CHAR_UUID "d2703814-7264-469b-987d-8cd6e530263f"

// ─── Motor Driver Pins (L298N) ────────────────────────────────
// Left motor
#define MOTOR_L_IN1  25
#define MOTOR_L_IN2  26
#define MOTOR_L_EN   27   // PWM enable

// Right motor
#define MOTOR_R_IN3  32
#define MOTOR_R_IN4  33
#define MOTOR_R_EN   14   // PWM enable

// PWM channels
#define PWM_CH_LEFT   0
#define PWM_CH_RIGHT  1
#define PWM_FREQ      1000   // 1 kHz
#define PWM_RES       8      // 8-bit (0–255)

// ─── Battery ─────────────────────────────────────────────────
#define BATTERY_PIN   34           // ADC1 channel
#define VREF          3.3f
#define ADC_MAX       4095.0f
// Voltage divider: R1=100kΩ, R2=27kΩ  →  Vbat = Vadc * (R1+R2)/R2
#define VDIV_FACTOR   4.70f        // (100+27)/27
#define VBAT_MAX      4.2f
#define VBAT_MIN      3.0f

// ─── MPU-6050 ─────────────────────────────────────────────────
#define MPU_ADDR      0x68
#define ACCEL_XOUT_H  0x3B
#define FLIP_THRESHOLD 0.70f       // |sin(angle)| > 0.70 ≈ 44° tilt

// ─── Timing ───────────────────────────────────────────────────
#define STATUS_INTERVAL_MS 500

// ─── Globals ──────────────────────────────────────────────────
BLEServer*          pServer     = nullptr;
BLECharacteristic*  pCmdChar    = nullptr;
BLECharacteristic*  pStatusChar = nullptr;

volatile bool bleConnected    = false;
volatile bool bleDisconnected = false;

float cmdX    = 0.0f;
float cmdY    = 0.0f;
int   speedMax = 178;  // normal = 70% of 255

bool  mpuOk       = false;
bool  isFlipped   = false;
float vibrationVal = 0.0f;
int   batteryPct  = 0;
int   espTempC    = 0;

unsigned long lastStatusTime = 0;
float prevAccelMag = 1.0f;

// ─── BLE Server Callbacks ────────────────────────────────────
class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* s) override {
    bleConnected = true;
    Serial.println("[BLE] Client connected");
  }
  void onDisconnect(BLEServer* s) override {
    bleConnected    = false;
    bleDisconnected = true;
    Serial.println("[BLE] Client disconnected");
  }
};

// ─── Command Characteristic Callbacks ───────────────────────
class CommandCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* pChar) override {
    std::string raw = pChar->getValue();
    if (raw.empty()) return;

    StaticJsonDocument<128> doc;
    DeserializationError err = deserializeJson(doc, raw.c_str());
    if (err) {
      Serial.printf("[CMD] Parse error: %s\n", err.c_str());
      return;
    }

    cmdX = doc["x"] | 0.0f;
    cmdY = doc["y"] | 0.0f;

    const char* speed = doc["speed"] | "normal";
    if (strcmp(speed, "slow") == 0)       speedMax = 102;  // 40%
    else if (strcmp(speed, "fast") == 0)  speedMax = 255;  // 100%
    else                                  speedMax = 178;  // 70% normal

    Serial.printf("[CMD] x=%.2f y=%.2f speed=%s\n", cmdX, cmdY, speed);
  }
};

// ─── Motor Control ────────────────────────────────────────────
/**
 * Tank-style differential drive.
 * left  = y + x
 * right = y - x
 */
void driveMotors(float x, float y) {
  float left  = constrain(y + x, -1.0f, 1.0f);
  float right = constrain(y - x, -1.0f, 1.0f);

  int leftPWM  = (int)(fabsf(left)  * speedMax);
  int rightPWM = (int)(fabsf(right) * speedMax);

  // Left motor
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

  // Right motor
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
  driveMotors(0.0f, 0.0f);
}

// ─── MPU-6050 ─────────────────────────────────────────────────
bool initMPU() {
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(0x6B);  // PWR_MGMT_1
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

  // ±2g range: 1g = 16384 LSB
  return { ax / 16384.0f, ay / 16384.0f, az / 16384.0f };
}

bool detectFlip(Accel a) {
  float mag = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);
  if (mag < 0.5f) return false;  // free-fall, ignore

  // sin(roll) ≈ ax/mag,  sin(pitch) ≈ ay/mag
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
  doc["motors"]    = "Online";
  doc["sensors"]   = mpuOk ? "Online" : "Error";
  doc["flip"]      = isFlipped;
  doc["vibration"] = vibrationVal;

  char buf[256];
  serializeJson(doc, buf, sizeof(buf));
  pStatusChar->setValue((uint8_t*)buf, strlen(buf));
  pStatusChar->notify();
}

// ─── Setup ────────────────────────────────────────────────────
void setup() {
  Serial.begin(115200);
  Serial.println("\n[BOOT] Breaking The Spasms – ESP32 BLE Controller v1.0");

  // Motor GPIO
  pinMode(MOTOR_L_IN1, OUTPUT);
  pinMode(MOTOR_L_IN2, OUTPUT);
  pinMode(MOTOR_R_IN3, OUTPUT);
  pinMode(MOTOR_R_IN4, OUTPUT);

  // PWM
  ledcSetup(PWM_CH_LEFT,  PWM_FREQ, PWM_RES);
  ledcSetup(PWM_CH_RIGHT, PWM_FREQ, PWM_RES);
  ledcAttachPin(MOTOR_L_EN, PWM_CH_LEFT);
  ledcAttachPin(MOTOR_R_EN, PWM_CH_RIGHT);
  stopMotors();

  // ADC config
  analogReadResolution(12);
  analogSetAttenuation(ADC_11db);  // 0–3.6V range

  // MPU-6050
  Wire.begin();
  mpuOk = initMPU();
  Serial.printf("[MPU] %s\n", mpuOk ? "OK" : "NOT FOUND – check SDA/SCL wiring");

  // BLE setup
  BLEDevice::init("WheelchairBTS");
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService* pService = pServer->createService(SERVICE_UUID);

  // Command: Write + Write Without Response (matches Flutter withoutResponse: true)
  pCmdChar = pService->createCharacteristic(
      CMD_CHAR_UUID,
      BLECharacteristic::PROPERTY_WRITE |
      BLECharacteristic::PROPERTY_WRITE_NR
  );
  pCmdChar->setCallbacks(new CommandCallbacks());

  // Status: Notify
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

  Serial.println("[BLE] Advertising as 'WheelchairBTS' – waiting for Flutter app...");
}

// ─── Main Loop ────────────────────────────────────────────────
void loop() {
  // Safety: stop motors on BLE disconnect, restart advertising
  if (bleDisconnected) {
    bleDisconnected = false;
    cmdX = 0.0f;
    cmdY = 0.0f;
    stopMotors();
    Serial.println("[SAFETY] BLE lost – emergency stop engaged");
    BLEDevice::startAdvertising();
  }

  // Drive motors at ~50 Hz
  driveMotors(cmdX, cmdY);

  // Sensor polling + status notification every STATUS_INTERVAL_MS
  unsigned long now = millis();
  if (now - lastStatusTime >= STATUS_INTERVAL_MS) {
    lastStatusTime = now;

    batteryPct = readBatteryPercent();
    espTempC   = (int)temperatureRead();  // ESP32 built-in sensor

    if (mpuOk) {
      Accel a    = readAccel();
      isFlipped  = detectFlip(a);
      vibrationVal = computeVibration(a);
    } else {
      mpuOk = initMPU();  // retry on each cycle until MPU comes online
    }

    sendStatus();

    Serial.printf("[STATUS] bat=%d%% temp=%dC flip=%s vib=%.2f\n",
                  batteryPct, espTempC,
                  isFlipped ? "YES" : "no", vibrationVal);
  }

  delay(20);  // 50 Hz control loop
}
