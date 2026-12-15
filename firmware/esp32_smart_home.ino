// SmartHome AI Guardian - ESP32 sensor publisher
// Libraries: PubSubClient, ArduinoJson, Adafruit MPU6050, Adafruit INA219,
// OneWire, DallasTemperature, Adafruit Unified Sensor.
// Use a low-voltage DC test setup only. Never connect this prototype to mains.
#include <WiFi.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <Wire.h>
#include <Adafruit_MPU6050.h>
#include <Adafruit_INA219.h>
#include <Adafruit_Sensor.h>
#include <OneWire.h>
#include <DallasTemperature.h>

const char* WIFI_SSID = "YOUR_WIFI_NAME";
const char* WIFI_PASSWORD = "YOUR_WIFI_PASSWORD";
const char* MQTT_HOST = "192.168.1.100"; // Replace with broker PC LAN IP
const int MQTT_PORT = 1883;
const char* MQTT_TOPIC = "smarthome/sensors";
const int ONE_WIRE_PIN = 4;

WiFiClient wifiClient;
PubSubClient mqtt(wifiClient);
Adafruit_MPU6050 mpu;
Adafruit_INA219 ina219;
OneWire oneWire(ONE_WIRE_PIN);
DallasTemperature ds18b20(&oneWire);
unsigned long lastPublish = 0;

void connectWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to Wi-Fi");
  while (WiFi.status() != WL_CONNECTED) { delay(500); Serial.print('.'); }
  Serial.println();
  Serial.print("ESP32 IP: "); Serial.println(WiFi.localIP());
}

void connectMqtt() {
  while (!mqtt.connected()) {
    String clientId = "SmartHomeESP32-" + String((uint32_t)ESP.getEfuseMac(), HEX);
    Serial.print("Connecting to MQTT...");
    if (mqtt.connect(clientId.c_str())) Serial.println("connected");
    else { Serial.print("failed, state="); Serial.println(mqtt.state()); delay(3000); }
  }
}

void setup() {
  Serial.begin(115200);
  Wire.begin();
  connectWiFi();
  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  if (!mpu.begin()) { Serial.println("MPU6050 not found"); while (true) delay(1000); }
  if (!ina219.begin()) { Serial.println("INA219 not found"); while (true) delay(1000); }
  ds18b20.begin();
  mpu.setAccelerometerRange(MPU6050_RANGE_4_G);
  Serial.println("Sensors initialized");
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) connectWiFi();
  if (!mqtt.connected()) connectMqtt();
  mqtt.loop();
  if (millis() - lastPublish < 3000) return;
  lastPublish = millis();

  sensors_event_t accel, gyro, temp;
  mpu.getEvent(&accel, &gyro, &temp);
  // Convert acceleration magnitude from m/s^2 to approximate dynamic g after removing gravity.
  const float magnitude = sqrt(accel.acceleration.x * accel.acceleration.x +
                               accel.acceleration.y * accel.acceleration.y +
                               accel.acceleration.z * accel.acceleration.z);
  const float vibrationG = fabs(magnitude - 9.80665f) / 9.80665f;
  ds18b20.requestTemperatures();
  const float temperatureC = ds18b20.getTempCByIndex(0);
  const float voltageV = ina219.getBusVoltage_V();
  const float currentA = ina219.getCurrent_mA() / 1000.0f;

  if (temperatureC == DEVICE_DISCONNECTED_C) { Serial.println("DS18B20 read failed"); return; }
  StaticJsonDocument<192> doc;
  doc["temperature_c"] = temperatureC;
  doc["vibration_g"] = vibrationG;
  doc["voltage_v"] = voltageV;
  doc["current_a"] = currentA;
  char payload[192];
  const size_t length = serializeJson(doc, payload, sizeof(payload));
  if (mqtt.publish(MQTT_TOPIC, payload)) Serial.println(payload);
  else Serial.println("MQTT publish failed");
}
